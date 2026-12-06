-- One cleric owns this group's cure queue. Chat requests never cast directly;
-- normal healing gets the first decision on every pass.
local mq = require('mq')
local tlo = require('automacros.tlo')
local TLO, num, yes = tlo.TLO, tlo.number, tlo.yes
local Cast = require('automacros.cast')
local Tank = require('automacros.tank')
local M = {}
local counters = { Diseased = 35, Poisoned = 36, Cursed = 116, Corrupted = 369 }
local function state(r)
    local zone = num(TLO.Zone.ID())
    if not r.clericCures or r.clericCures.zone ~= zone then
        r.clericCures = { zone = zone, pending = {}, serial = 0 }
    end
    return r.clericCures
end
local function groupIds()
    local ids = { [num(TLO.Me.ID())] = true }
    for i = 1, math.min(5, num(TLO.Group.Members())) do
        local id = num(TLO.Group.Member(i).ID())
        if id > 0 then
            ids[id] = true
        end
    end
    return ids
end
local function valid(id)
    if id == num(TLO.Me.ID()) then
        return num(TLO.Me.PctHPs()) > 0 and not yes(TLO.Me.Hovering())
    end
    local e = TLO.Spawn('id ' .. id)
    return num(e.ID()) == id and e.Type() == 'PC' and not yes(e.Dead()) and not yes(e.Hovering())
end
local function enqueue(s, id, needs, explicit)
    local q = s.pending[id]
    if not q then
        local count = 0
        for _ in pairs(s.pending) do
            count = count + 1
        end
        if count >= 16 then
            return false
        end
        s.serial = s.serial + 1
        q = { id = id, order = s.serial }
        s.pending[id] = q
    end
    q.needs = needs or q.needs or {}
    q.explicit = explicit or q.explicit
    q.expires = mq.gettime() + 15000
    return true
end
function M.request(r, id)
    id = tonumber(id)
    if r:get({}, 'NoCures') == 1 or not id or id <= 0 or id % 1 ~= 0 or not valid(id) then
        return false
    end
    return enqueue(state(r), id, nil, true)
end
local function observe(s, id, target)
    local needs = {}
    for member, spa in pairs(counters) do
        local effect = target and TLO.Target[member] or TLO.Me[member]
        local spellId = target and num(effect.SpellID()) or num(effect.ID())
        if spellId > 0 then
            needs[spa] = true
        end
    end
    if target and num(TLO.Target.Buff('Gift of Living Death').ID()) > 0 then
        needs.renewal = true
    end
    if next(needs) then
        enqueue(s, id, needs)
    elseif s.pending[id] and not s.pending[id].explicit then
        s.pending[id] = nil
    end
end
-- Choose actions that remove at least one of the observed counter families.
-- Unknown spell effects never justify spending a cure cooldown automatically.
local function supports(spell, needs)
    if needs.renewal then
        return false
    end
    local any = next(needs) == nil
    for i = 1, math.min(40, num(TLO.Spell(spell).NumEffects())) do
        local spa = num(TLO.Spell(spell).Attrib(i)())
        if
            (spa == 35 or spa == 36 or spa == 116 or spa == 369)
            and num(TLO.Spell(spell).Base(i)()) < 0
            and (any or needs[spa])
        then
            return true
        end
    end
    return false
end
local function shape(spell)
    local kind = tlo.str(TLO.Spell(spell).TargetType())
    return kind == 'Self', kind:find('Group', 1, true) ~= nil or kind == 'PB AE'
end
local function inRange(spell, id, group)
    if id == num(TLO.Me.ID()) then
        return true
    end
    local range = group and num(TLO.Spell(spell).AERange()) or num(TLO.Spell(spell).MyRange())
    if range <= 0 and not group then
        range = num(TLO.Spell(spell).Range())
    end
    local distance = tonumber(TLO.Spawn('id ' .. id).Distance3D())
    return range > 0 and distance ~= nil and distance <= range
end
local function choose(r, q, party)
    for _, aa in ipairs({ 153, 1062, 41 }) do
        if yes(TLO.Me.AltAbilityReady(aa)()) then
            local spell = tlo.str(TLO.Me.AltAbility(aa).Spell.Name())
            local self, group = shape(spell)
            if
                supports(spell, q.needs)
                and (not self or q.id == num(TLO.Me.ID()))
                and (not group or party[q.id])
                and inRange(spell, q.id, group)
            then
                return {
                    aa = aa,
                    spell = spell,
                    group = group,
                    target = (self or group) and num(TLO.Me.ID()) or q.id,
                }
            end
        end
    end
    for _, key in ipairs({ 'bigheal1', 'bigheal2' }) do
        local spell = r:get({}, key)
        if
            spell
            and spell ~= 'NULL'
            and num(TLO.Me.Gem(spell)()) > 0
            and yes(TLO.Me.SpellReady(spell)())
            and num(TLO.Me.CurrentMana()) >= num(TLO.Spell(spell).Mana())
            and (q.needs.renewal or supports(spell, q.needs))
            and inRange(spell, q.id, false)
        then
            return { spell = spell, target = q.id }
        end
    end
end
local function covered(s, q, action)
    if q.needs.renewal and not action.aa then
        s.pending[q.id] = nil
        return
    end
    for spa in pairs(q.needs) do
        if supports(action.spell, { [spa] = true }) then
            q.needs[spa] = nil
        end
    end
    if next(q.needs) == nil then
        s.pending[q.id] = nil
    end
end
function M.tick(r)
    local s, now = state(r), mq.gettime()
    if r:get({}, 'NoCures') == 1 then
        s.pending = {}
        return false
    end
    if Cast.busy() or yes(TLO.Me.Invis()) or yes(TLO.Me.Moving()) or Tank.healingLock(r) then
        return false
    end
    if now < (s.nextTry or 0) or num(r:get({}, 'CureTimer')) > 0 then
        return false
    end
    local party = groupIds()
    local self = num(TLO.Me.ID())
    if self > 0 then
        observe(s, self, false)
    end
    local target = num(TLO.Target.ID())
    if party[target] and target ~= self and valid(target) and yes(TLO.Target.BuffsPopulated()) then
        observe(s, target, true)
    end
    local pending = {}
    for id, q in pairs(s.pending) do
        if now >= q.expires or not valid(id) then
            s.pending[id] = nil
        else
            pending[#pending + 1] = q
        end
    end
    table.sort(pending, function(a, b)
        if (a.id == self) ~= (b.id == self) then
            return a.id == self
        end
        return a.order < b.order
    end)
    for _, q in ipairs(pending) do
        local action = choose(r, q, party)
        if action then
            if num(TLO.Target.ID()) ~= action.target then
                -- Acquire on a later pass, so a slow target change never blocks healing.
                local acquiring = s.acquiring
                if not acquiring or acquiring.id ~= action.target then
                    s.acquiring = { id = action.target, deadline = now + 500 }
                    r:command({}, '/target id ' .. action.target)
                elseif now >= acquiring.deadline then
                    s.acquiring = nil
                    s.nextTry = now + 1000
                end
                return true
            end
            s.acquiring = nil
            s.nextTry = now + 3000
            local result
            if action.aa then
                result = Cast.aa(r, action.aa)
            else
                result = r:call('spellqueue', action.spell, action.target)
            end
            now = mq.gettime()
            s.nextTry = now + 3000
            if result == 'CAST_SUCCESS' then
                covered(s, q, action)
                r:set({}, 'CureTimer', '10s')
                if action.group then
                    party = groupIds()
                    for id, queued in pairs(s.pending) do
                        if
                            party[id]
                            and supports(action.spell, queued.needs)
                            and inRange(action.spell, id, true)
                        then
                            covered(s, queued, action)
                        end
                    end
                end
            end
            r:log(
                'Cure result='
                    .. tostring(result)
                    .. ' spell='
                    .. action.spell
                    .. ' recipient='
                    .. q.id
            )
            return true
        end
    end
    s.nextTry = now + 500
    return false
end
return M

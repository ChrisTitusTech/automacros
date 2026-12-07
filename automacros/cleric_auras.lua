-- Aura summoning spells can report Stacks=true with both aura slots occupied.
-- Their persistent state lives in Me.Aura, not the caster's ordinary buff list.
local mq = require('mq')
local tlo = require('automacros.tlo')
local TLO, num = tlo.TLO, tlo.num
local M = {}
local families, aliases = {}, {}
for _, key in ipairs({ 'aurabuff1', 'aurabuff2' }) do
    local rows = require('automacros.ability_catalog_data').clr[key]
    for i, row in ipairs(rows) do
        families[row[1]:lower()] = { family = key, tier = #rows - i + 1 }
    end
end
for alias, spell in pairs({
    ['persistent aura'] = 'Aura of the Persistent',
    ['persistent'] = 'Aura of the Persistent',
    ['reverent aura'] = 'Aura of the Reverent',
    ['pious aura'] = 'Aura of the Pious',
    ['zealot aura'] = 'Aura of the Zealot',
}) do
    aliases[alias] = families[spell:lower()]
end
local function identify(name)
    name = tlo.str(name):lower()
    local rank = name:match(' rk%. (i+)$')
    name = name:gsub(' rk%. i+$', '')
    -- Some aura display aliases omit rank entirely; do not repeatedly replace
    -- an active same-tier aura whose rank cannot be read from its name.
    return families[name] or aliases[name], rank and #rank or (aliases[name] and math.huge or 1)
end
local function snapshot(spell)
    local wanted, rank = identify(spell)
    if not wanted then
        return
    end
    local count, older, present = 0
    for i = 1, 2 do
        local name = tlo.str(TLO.Me.Aura(i).Name())
        if name ~= '' and name ~= 'NULL' then
            count = count + 1
            local active, activeRank = identify(name)
            if active and active.family == wanted.family then
                if
                    active.tier > wanted.tier or (active.tier == wanted.tier and activeRank >= rank)
                then
                    present = true
                else
                    older = name
                end
            end
        end
    end
    local capacity = num(TLO.Me.AltAbility('Spirit Mastery').ID()) > 0 and 2 or 1
    return { present = present, older = older, full = count >= capacity }
end
-- nil means this is not a cleric aura. Also used after buff memorization.
function M.needed(spell, id)
    local state = snapshot(spell)
    if not state then
        return
    end
    if id ~= num(TLO.Me.ID()) then
        return false, 'aura requires self'
    end
    if state.present then
        return false, 'aura family already active'
    end
    if state.older then
        return false, 'older aura must be removed first'
    end
    return not state.full, state.full and 'aura slots full' or nil
end
function M.maintain(r)
    for _, key in ipairs({ 'aurabuff1', 'aurabuff2' }) do
        local spell = r:get({}, key)
        local state = snapshot(spell)
        r.clericAuraNext = r.clericAuraNext or {}
        if
            state
            and not state.present
            and mq.gettime() >= (r.clericAuraNext[spell] or 0)
            and num(TLO.Me.Book(spell)()) > 0
            and num(TLO.Me.CurrentMana()) >= num(TLO.Spell(spell).Mana())
        then
            -- Only remove a recognized older aura in this spell's own family.
            -- Reinspect on the next pass; do not cast until the slot is free.
            if state.older then
                r.clericAuraRemoveNext = r.clericAuraRemoveNext or {}
                if mq.gettime() >= (r.clericAuraRemoveNext[spell] or 0) then
                    r.clericAuraRemoveNext[spell] = mq.gettime() + 60000
                    r.clericAuraNext[spell] = mq.gettime() + 3000
                    r:log('Aura upgrade spell=' .. spell .. ' removing=' .. state.older)
                    r:command({}, '/removeaura ' .. state.older)
                    return
                end
            elseif not state.full then
                -- Even CAST_SUCCESS does not prove an aura was created. Pace
                -- every attempt and let the next pass verify Me.Aura again.
                r.clericAuraNext[spell] = mq.gettime() + 60000
                local result = r:call('buffqueue', spell, num(TLO.Me.ID()))
                r:log('Aura upkeep spell=' .. spell .. ' result=' .. tostring(result))
                return
            end
        end
    end
end
return M

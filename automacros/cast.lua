-- Spell casting through the game's own /cast, without the MQ2Cast plugin.
-- The outcome is taken from the client's messages for the cast; a cast that
-- finishes without one succeeded.
local mq = require('mq')
local tlo = require('automacros.tlo')
local TLO = tlo.TLO
local num = tlo.number
local M = {}

-- All ranks in the Eleventh-Hour line require a living target at <=45% HP.
-- The 25% tooltip threshold grants the full heal; it is not a cast limit.
local restrictedHeals = {}
for _, entry in ipairs(require('automacros.ability_catalog_data').clr.patchheal2) do
    restrictedHeals[entry[1]:lower()] = true
end
function M.eligible(spell, id)
    local base = tostring(spell):lower():gsub(' rk%. i[iv]*$', '')
    if not restrictedHeals[base] then
        return true
    end
    id = tonumber(id) or 0
    if id <= 0 then
        return false
    end
    local hp
    if id == num(TLO.Me.ID()) then
        hp = tonumber(TLO.Me.PctHPs())
    elseif num(TLO.Spawn('id ' .. id).ID()) == id then
        hp = tonumber(TLO.Spawn('id ' .. id).PctHPs())
    end
    return hp ~= nil and hp > 0 and hp <= 45
end

local outcomes = {
    { 'CAST_FIZZLE', 'Your #*#spell fizzles#*#' },
    { 'CAST_INTERRUPTED', 'Your #*#spell is interrupted#*#' },
    { 'CAST_INTERRUPTED', 'Your casting has been interrupted#*#' },
    { 'CAST_TAKEHOLD', 'Your #*#spell did not take hold#*#' },
    { 'CAST_TAKEHOLD', 'Your spell would not have taken hold#*#' },
    { 'CAST_RESIST', 'Your target resisted the #*#' },
    { 'CAST_OUTOFRANGE', 'Your target is out of range#*#' },
    { 'CAST_CANNOTSEE', 'You cannot see your target#*#' },
    { 'CAST_OUTOFMANA', 'Insufficient Mana to cast this spell#*#' },
    { 'CAST_NOTARGET', 'You must first select a target for this spell#*#' },
    { 'CAST_NOTREADY', 'Spell recast time not yet met#*#' },
    { 'CAST_NOTREADY', "You haven't recovered yet#*#" },
    { 'CAST_STUNNED', "You can't cast spells while stunned#*#" },
    { 'CAST_STANDING', 'You must be standing to cast a spell#*#' },
}
local function state(r)
    if not r.casting then
        r.casting = {}
        for i, o in ipairs(outcomes) do
            local result = o[1]
            assert(
                mq.event('autolua_cast_' .. i, o[2], function(line)
                    -- A secondary proc can fail while the requested spell
                    -- succeeds. Attribute named take-hold messages exactly.
                    if result == 'CAST_TAKEHOLD' and type(line) == 'string' then
                        local rejected = line:match('^Your (.-) spell did not take hold')
                        if
                            rejected
                            and not require('automacros.buffs').isEffect(r.casting.spell, rejected)
                        then
                            return
                        end
                    end
                    -- Keep the first outcome of the cast in progress.
                    if r.casting.spell and not r.casting.outcome then
                        r.casting.outcome = result
                        r.casting.message = line
                    end
                end),
                'Unable to register cast event'
            )
        end
    end
    return r.casting
end

-- A spell is being cast or its casting bar is still up.
function M.busy()
    return num(TLO.Me.Casting.ID()) > 0 or TLO.Window('CastingWindow').Open() == true
end
-- Milliseconds until the current cast completes.
function M.remaining()
    local ms = num(TLO.Me.CastTimeLeft())
    -- The native unsigned countdown can wrap when the cast has just ended.
    if ms >= 2147483648 then
        ms = ms - 4294967296
    end
    return math.max(0, ms)
end
function M.stop(r)
    r:command({}, '/stopcast')
end

-- Watch only spells whose effect depends on the selected recipient. Self,
-- group and untargeted area spells must not inherit an incidental target.
local recipientTypes = {
    Single = true,
    ['No Pets'] = true,
    Pet = true,
    Pet2 = true,
    Corpse = true,
    ["Single Friendly (or Target's Target"] = true,
}
local function recipient(spell, id)
    local kind = tlo.str(TLO.Spell(spell).TargetType())
    if id <= 0 or id == num(TLO.Me.ID()) or not recipientTypes[kind] then
        return
    end
    local range = num(TLO.Spell(spell).MyRange())
    if range <= 0 then
        range = num(TLO.Spell(spell).Range())
    end
    return { id = id, spell = spell, range = range, corpse = kind == 'Corpse' }
end
function M.recipientFailure(r)
    local c = r.castRecipient
    if not c or mq.gettime() < (c.nextCheck or 0) then
        return
    end
    c.nextCheck = mq.gettime() + 100
    local spawn = TLO.Spawn('id ' .. c.id)
    local kind = tlo.str(spawn.Type())
    if
        num(spawn.ID()) ~= c.id
        or (c.corpse and kind ~= 'Corpse')
        or (
            not c.corpse
            and (kind == 'Corpse' or tlo.yes(spawn.Dead()) or tlo.yes(spawn.Hovering()))
        )
    then
        return 'CAST_NOTARGET'
    end
    local distance = tonumber(spawn.Distance3D())
    -- Unknown range/distance is not evidence for cancellation. A small margin
    -- avoids stop/start churn at the edge of the focused spell range.
    if c.range > 0 and distance and distance > c.range * 1.1 then
        return 'CAST_OUTOFRANGE'
    end
end

-- Spell gems and protective AAs share completion and client-error handling.
local function performCast(r, spell, command, ready, targetId, cooldown)
    local c = state(r)
    if M.busy() then
        return 'CAST_DISTRACTED'
    end
    mq.doevents()
    if require('automacros.emotes').poll(r) then
        return 'CAST_INTERRUPTED'
    end
    -- Pausing movement and draining events can take time after the caller's
    -- ready check. A gem already recovering cannot confirm this request.
    if not ready() or not M.eligible(spell, targetId) then
        return 'CAST_NOTREADY'
    end
    if targetId > 0 and num(TLO.Target.ID()) ~= targetId then
        return 'CAST_NOTARGET'
    end
    local castTime = tonumber(TLO.Spell(spell).MyCastTime.Raw())
        or tonumber(TLO.Spell(spell).CastTime.Raw())
    r.castRecipient = recipient(spell, targetId)
    local invalid = M.recipientFailure(r)
    if invalid then
        return invalid
    end
    local cooldownBefore = cooldown()
    c.spell = spell
    c.outcome = nil
    c.message = nil
    r:command({}, command)
    -- Quick Time can make a heal instant even though MyCastTime remains
    -- positive. Its own cooldown confirms a cast missed between pulses.
    -- General readiness also drops during global recovery, so it cannot
    -- confirm activation without a change in this spell/AA's reuse timer.
    local started = false
    local deadline = mq.gettime() + 1500
    while mq.gettime() < deadline do
        mq.doevents()
        r:pumpCombatControls()
        if require('automacros.emotes').poll(r) then
            c.spell = nil
            return 'CAST_INTERRUPTED'
        end
        if c.outcome then
            break
        end
        local timer = cooldown()
        if M.busy() or (cooldownBefore and timer and timer > cooldownBefore) then
            started = true
            break
        end
        mq.delay(20)
    end
    if not started then
        local outcome = c.outcome or 'CAST_NOTREADY'
        if outcome == 'CAST_TAKEHOLD' and c.message then
            r:log('Cast take-hold spell=' .. spell .. ' message=' .. c.message)
        end
        c.spell = nil
        return outcome
    end
    local waitResult = r:waitCast((castTime or 0) + 5000)
    -- Fizzle, interrupt and take-hold messages arrive as the cast ends.
    mq.delay(50)
    mq.doevents()
    local outcome = c.outcome
    if outcome == 'CAST_TAKEHOLD' and c.message then
        r:log('Cast take-hold spell=' .. spell .. ' message=' .. c.message)
    end
    c.spell = nil
    if waitResult then
        return waitResult
    end
    if M.busy() then
        return 'CAST_UNKNOWN'
    end
    return outcome or 'CAST_SUCCESS'
end
-- Pause the existing route while a cleric casts, then resume it.
local function perform(r, spell, command, ready, cooldown)
    -- Keep the intended recipient across the movement wait as a scalar ID.
    -- A manual retarget or disappearing spawn must not redirect this cast.
    local targetId = num(TLO.Target.ID())
    local paused = tlo.str(TLO.Me.Class.ShortName()) == 'CLR'
        and tlo.yes(TLO.AdvPath.Following())
        and not tlo.yes(TLO.AdvPath.Paused())
        and not M.busy()
    if paused then
        r:command({}, '/afollow pause')
        r:wait(1000, function()
            return not tlo.yes(TLO.Me.Moving())
        end)
    end
    local previousCast = r.activeCast
    if not previousCast then
        r.activeCast = { spell = spell, targetId = targetId }
    end
    local ok, result = pcall(performCast, r, spell, command, ready, targetId, cooldown)
    r.castRecipient = nil
    if not previousCast then
        r.activeCast = nil
    end
    if paused and tlo.yes(TLO.AdvPath.Following()) and tlo.yes(TLO.AdvPath.Paused()) then
        r:command({}, '/afollow unpause')
    end
    if not ok then
        if r.casting then
            r.casting.spell = nil
        end
        error(result, 0)
    end
    return result
end
-- Cast a memorized, ready spell on the current target and wait for it.
function M.cast(r, spell)
    local gem = num(TLO.Me.Gem(spell)())
    if
        gem <= 0
        or TLO.Me.SpellReady(spell)() ~= true
        or not M.eligible(spell, num(TLO.Target.ID()))
    then
        return 'CAST_NOTREADY'
    end
    return perform(r, spell, '/cast ' .. gem, function()
        return TLO.Me.SpellReady(spell)() == true
    end, function()
        return tonumber(TLO.Me.GemTimer(spell).Raw())
    end)
end
function M.aa(r, id)
    local spell = tlo.str(TLO.Me.AltAbility(id).Spell.Name())
    if spell == 'NULL' or TLO.Me.AltAbilityReady(id)() ~= true then
        return 'CAST_NOTREADY'
    end
    -- Numeric AltAbilityTimer indices are group IDs, whereas AltAbility
    -- indices are ability IDs. Resolve the name before any cast waits.
    local ability = tlo.str(TLO.Me.AltAbility(id).Name())
    return perform(r, spell, '/squelch /alt act ' .. id, function()
        return TLO.Me.AltAbilityReady(id)() == true
    end, function()
        return tonumber(TLO.Me.AltAbilityTimer(ability)())
    end)
end
return M

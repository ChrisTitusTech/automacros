-- Mission emotes own combat and movement until the server resolves the prompt.
-- Add verified prompt/result pairs here; never execute commands from chat text.
local mq = require('mq')
local tlo = require('automacros.tlo')
local TLO = tlo.TLO
local M = {}
local rules = {
    {
        id = 'avatar_knee',
        prompt = 'The ice encrusted Avatar of War shouts that #1# must bend the knee!',
        success = 'The Avatar of War nods, accepting the subservience of those that gave it#*#',
        failure = 'The restless Avatar of War punishes #1#.',
    },
}

function M.clear(r, reason, stand)
    if not r.emote then
        return
    end
    r:log('Mission emote end id=' .. r.emote.id .. ' result=' .. reason)
    r.emote = nil
    if stand and tlo.on(TLO.Me.Ducking()) then
        mq.cmd('/stand')
    end
    -- Combat and movement are reconsidered on the next ordinary pulse.
end

function M.tick(r)
    local s = r.emote
    if not s then
        return false
    end
    if
        tlo.on(TLO.Me.Hovering())
        or tlo.on(TLO.Me.Dead())
        or tlo.on(TLO.Me.Zoning())
        or tlo.num(TLO.Zone.ID()) ~= s.zone
    then
        M.clear(r, 'death or zone change', false)
        return false
    end
    local now = mq.gettime()
    if now >= (s.nextEnforce or 0) then
        s.nextEnforce = now + 100
        if tlo.on(TLO.Me.Combat()) then
            mq.cmd('/attack off')
        end
        if tlo.on(TLO.Me.AutoFire()) then
            mq.cmd('/autofire off')
        end
        if tlo.on(TLO.Me.Casting.ID()) then
            mq.cmd('/stopcast')
        end
        if not tlo.on(TLO.Me.Ducking()) then
            mq.cmd('/keypress DUCK')
        end
    end
    if now >= s.warnAt then
        s.warnAt = now + 30000
        r:log('Mission emote unresolved; holding duck. /autolua emote release overrides it')
        print(
            '[AutoLua] Mission emote unresolved; holding duck. /autolua emote release overrides it'
        )
    end
    return true
end

function M.begin(r, rule, who)
    if (who or ''):lower() ~= r.character:lower() then
        return
    end
    if r.emote then
        return -- Duplicate prompts must not toggle duck or reset the deadline.
    end
    r.emote = { id = rule.id, zone = tlo.num(TLO.Zone.ID()), warnAt = mq.gettime() + 20000 }
    r:log('Mission emote begin id=' .. rule.id .. ' character=' .. r.character)
    mq.cmd('/attack off')
    mq.cmd('/autofire off')
    mq.cmd('/stopcast')
    if tlo.on(TLO.Twist.Twisting()) then
        mq.cmd('/twist off')
    end
    if tlo.on(TLO.Navigation.Active()) then
        mq.cmd('/nav stop')
    end
    if tlo.on(TLO.MoveTo.Moving()) then
        mq.cmd('/moveto off')
    end
    if tlo.on(TLO.AdvPath.Following()) then
        mq.cmd('/afollow off')
    end
    if tlo.on(TLO.Stick.Active()) then
        mq.cmd('/stick off')
    end
    M.tick(r)
end

function M.register(r)
    r.emoteEvents = {}
    for _, rule in ipairs(rules) do
        local function event(kind, pattern, callback)
            local name = 'autolua_emote_' .. rule.id .. '_' .. kind
            assert(mq.event(name, pattern, callback), 'Unable to register mission emote ' .. name)
            r.emoteEvents[#r.emoteEvents + 1] = name
        end
        event('prompt', rule.prompt, function(_, who)
            M.begin(r, rule, who)
        end)
        event('success', rule.success, function()
            if r.emote and r.emote.id == rule.id and not r.emote.failed then
                M.clear(r, 'success', true)
            end
        end)
        event('failure', rule.failure, function(_, who)
            if r.emote and (who or ''):lower() == r.character:lower() then
                r.emote.failed = true
                r:log(
                    'Mission emote FAILED id=' .. rule.id .. '; holding for manual release or reset'
                )
            end
        end)
    end
end

-- Drain only mission events during a wait, never reenter ordinary routines.
function M.poll(r)
    if r.emoteEvents and mq.gettime() >= (r.emotePollAt or 0) then
        r.emotePollAt = mq.gettime() + 20
        -- One filtered drain preserves the order of prompt/result messages.
        mq.doevents(unpack(r.emoteEvents))
    end
    return M.tick(r)
end

function M.control(r, action)
    if action == 'release' then
        M.clear(r, 'manual release', true)
    else
        print('[AutoLua] Mission emote: ' .. (r.emote and r.emote.id or 'idle'))
    end
end

return M

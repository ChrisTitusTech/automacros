-- Shared mission event lifecycle; action-specific behavior lives in emote_actions.
local mq = require('mq')
local tlo = require('automacros.tlo')
local Decision = require('automacros.decision')
local Actions = require('automacros.emote_actions')
local TLO = tlo.TLO
local M = {}

local function invoke(r, s, hook, ...)
    local callback = s.rule.action[hook]
    if not callback then
        return true
    end
    local ok, err = pcall(callback, r, s, ...)
    if not ok then
        s.failed, s.actionError = true, true
        r:log(
            'Mission emote action ERROR id='
                .. s.id
                .. ' hook='
                .. hook
                .. ' error='
                .. tostring(err)
        )
        print('[AutoLua] Mission emote action failed; /autolua emote status')
    end
    return ok
end

function M.clear(r, reason)
    local s = r.emote
    if not s then
        return
    end
    local cleaned = invoke(r, s, 'finish', reason)
    if not cleaned and (reason == 'success' or reason == 'cancelled') then
        return -- Failed cleanup requires explicit recovery; never report success.
    end
    r:log('Mission emote end id=' .. s.id .. ' result=' .. reason)
    r.emote = nil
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
        M.clear(r, 'death or zone change')
        return false
    end
    local now = mq.gettime()
    if not s.actionError and now >= (s.nextEnforce or 0) then
        s.nextEnforce = now + (s.rule.intervalMs or 100)
        invoke(r, s, 'tick')
    end
    if r.emote ~= s then
        return false
    end
    if now >= s.warnAt then
        s.warnAt = now + 30000
        local message = 'Mission emote unresolved id='
            .. s.id
            .. '; holding action control. /autolua emote release overrides it'
        r:log(message)
        print('[AutoLua] ' .. message)
    end
    return true
end

local function selfNamed(r, _, who)
    return type(who) == 'string' and who:lower() == r.character:lower()
end

function M.begin(r, rule, line, ...)
    if not (rule.applies or selfNamed)(r, line, ...) then
        return
    end
    if r.emote then
        if r.emote.id ~= rule.id then
            r:log('Mission emote conflict active=' .. r.emote.id .. ' ignored=' .. rule.id)
        end
        return -- Never restart an action or toggle posture for duplicate prompts.
    end
    local s = {
        id = rule.id,
        rule = rule,
        zone = tlo.num(TLO.Zone.ID()),
        warnAt = mq.gettime() + (rule.warnAfterMs or 20000),
        captures = { ... },
    }
    r.emote = s
    -- Only the currently owning action can bypass the normal gameplay lock.
    -- Commands come from trusted Lua action code, never raw emote captures.
    function s:command(command)
        if r.emote == self then
            Decision.clear(r)
            mq.cmd(command)
        end
    end
    function s:complete()
        if r.emote == self and not self.failed then
            M.clear(r, 'success')
        end
    end
    r:log('Mission emote begin id=' .. rule.id .. ' character=' .. r.character)
    s:command('/attack off')
    s:command('/autofire off')
    s:command('/stopcast')
    if tlo.on(TLO.Twist.Twisting()) then
        s:command('/twist off')
    end
    Actions.stopMovement(s)
    invoke(r, s, 'begin', line)
    M.tick(r)
end

function M.register(r, rules)
    r.emoteEvents = {}
    local ids = {}
    for _, rule in ipairs(rules or require('automacros.emote_rules')) do
        assert(
            type(rule.id) == 'string' and rule.id:match('^[%w_]+$') and not ids[rule.id],
            'Invalid or duplicate mission emote ID'
        )
        assert(
            type(rule.prompt) == 'string' and type(rule.action) == 'table',
            'Mission emote requires prompt and action'
        )
        assert(
            not rule.intervalMs or rule.intervalMs >= 20,
            'Mission emote interval must be at least 20ms'
        )
        ids[rule.id] = true
        local function event(kind, pattern, callback)
            if not pattern then
                return
            end
            local name = 'autolua_emote_' .. rule.id .. '_' .. kind
            assert(mq.event(name, pattern, callback), 'Unable to register mission emote ' .. name)
            r.emoteEvents[#r.emoteEvents + 1] = name
        end
        event('prompt', rule.prompt, function(line, ...)
            M.begin(r, rule, line, ...)
        end)
        event('success', rule.success, function(line, ...)
            if
                r.emote
                and r.emote.id == rule.id
                and not r.emote.failed
                and (not rule.successMatches or rule.successMatches(r, line, ...))
            then
                M.clear(r, 'success')
            end
        end)
        event('cancel', rule.cancel, function(line, ...)
            if
                r.emote
                and r.emote.id == rule.id
                and (not rule.cancelMatches or rule.cancelMatches(r, line, ...))
            then
                r:log('Mission emote cancelled id=' .. rule.id .. ' line=' .. line)
                M.clear(r, 'cancelled')
            end
        end)
        event('failure', rule.failure, function(line, ...)
            if
                r.emote
                and r.emote.id == rule.id
                and (rule.failureMatches or selfNamed)(r, line, ...)
            then
                r.emote.failed = true
                invoke(r, r.emote, 'failure', line, ...)
                r:log(
                    'Mission emote FAILED id=' .. rule.id .. '; holding for manual release or reset'
                )
            end
        end)
    end
end

-- Drain only mission events during a wait, never reenter ordinary routines.
function M.poll(r)
    if r.emoteEvents and #r.emoteEvents > 0 and mq.gettime() >= (r.emotePollAt or 0) then
        r.emotePollAt = mq.gettime() + 20
        -- One filtered drain preserves the order of prompt/result messages.
        mq.doevents(unpack(r.emoteEvents))
    end
    return M.tick(r)
end

function M.control(r, action)
    if action == 'release' then
        M.clear(r, 'manual release')
    else
        local s = r.emote
        print(
            '[AutoLua] Mission emote: '
                .. (s and (s.id .. (s.failed and ' FAILED' or ' active')) or 'idle')
        )
    end
end

return M

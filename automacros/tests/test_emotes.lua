return function(_, mock, eq)
    local mq = require('mq')
    local R = require('automacros.runtime')
    local Emotes = require('automacros.emotes')
    local saved, time, events = mock.values, mock.time, mock.events
    mock.values = { ['Zone.ID'] = '113', ['Me.Combat'] = 'TRUE' }
    local pulses = 0
    local r = R.new({}, {
        classmainloop = function()
            pulses = pulses + 1
        end,
    }, 'Mildgyth')
    r.log = function() end
    Emotes.register(r)
    local prefix = 'autolua_emote_avatar_knee_'
    local function fire(kind, who)
        mock.events[prefix .. kind].cb('', who)
    end
    local function count(command, start)
        local n = 0
        for i = (start or 0) + 1, #mock.commands do
            if mock.commands[i] == command then
                n = n + 1
            end
        end
        return n
    end
    local before = #mock.commands
    fire('prompt', 'Dantea')
    eq(r.emote, nil, 'another character does not stop this client')
    eq(#mock.commands, before, 'other prompt issues no commands')
    fire('success')
    eq(#mock.commands, before, 'unmatched success does not stand a manual duck')
    fire('prompt', 'mildgyth')
    eq(r.emote.id, 'avatar_knee', 'self prompt owns the hold')
    assert(count('/attack off', before) > 0, 'attack stops immediately')
    assert(count('/stopcast', before) > 0, 'casting stops immediately')
    eq(count('/keypress DUCK', before), 1, 'prompt ducks once')
    fire('prompt', 'Mildgyth')
    eq(count('/keypress DUCK', before), 1, 'duplicate never toggles duck')
    mock.values['Me.Ducking'] = 'TRUE'
    for _, command in ipairs({ '/attack on', '/stand', '/twist 1 2', '/nav id 5', '/cast 1' }) do
        r:command({}, command)
        eq(count(command, before), 0, 'hold blocks stale action ' .. command)
    end
    r:call('classmainloop')
    eq(pulses, 0, 'hold precedes travel and class combat')
    mock.time = mock.time + 31000
    assert(Emotes.tick(r), 'timeout holds until actual result')
    eq(count('/keypress DUCK', before), 1, 'already ducked is never toggled')
    fire('failure', 'Dantea')
    eq(r.emote.failed, nil, 'another failure does not mark this client')
    fire('success')
    eq(r.emote, nil, 'success releases self hold')
    eq(count('/stand', before), 1, 'success stands the owned duck')

    fire('prompt', 'Mildgyth')
    fire('failure', 'Mildgyth')
    fire('success')
    assert(r.emote and r.emote.failed, 'global success cannot hide self punishment')
    r:dispatch('emote', 'release')
    eq(r.emote, nil, 'manual recovery releases failed hold')
    fire('prompt', 'Mildgyth')
    mock.values['Zone.ID'] = '114'
    eq(Emotes.tick(r), false, 'zone change clears hold')
    mock.values['Zone.ID'] = '113'
    fire('prompt', 'Mildgyth')
    mock.values['Me.Hovering'] = 'TRUE'
    eq(Emotes.tick(r), false, 'death clears hold for rez')
    mock.values['Me.Hovering'] = nil

    -- A prompt arriving during a blocking routine must take effect before it
    -- resumes and tries to issue an attack. Only mission events are drained.
    local doevents, delivered = mq.doevents, false
    mq.doevents = function(name)
        if name == prefix .. 'prompt' and not delivered then
            delivered = true
            fire('prompt', 'Mildgyth')
        end
    end
    r:wait(100)
    assert(delivered and r.emote, 'bounded wait drains mission events')
    eq(r:waitCast(500), 'CAST_INTERRUPTED', 'hold interrupts cast monitor')
    r:command({}, '/attack on')
    eq(count('/attack on', before), 0, 'routine cannot resume attacking after wait')
    mq.doevents = doevents
    Emotes.clear(r, 'manual release')

    -- Independently defined movement actions use the same lifecycle and lock,
    -- without duck-specific behavior or changes to the shared engine.
    local begins, ticks, finishes = 0, 0, {}
    local move = {
        id = 'test_move',
        prompt = 'Move #1#!',
        success = 'Arrived #1#!',
        successMatches = function(runtime, _, who)
            return who == runtime.character
        end,
        failure = 'Move failed #1#!',
        action = {
            begin = function(_, state)
                begins = begins + 1
                state.destination = { y = 10, x = 20, z = 30 }
                state:command('/nav locyxz 10 20 30')
            end,
            tick = function(_, state)
                ticks = ticks + 1
                assert(state.destination.y == 10, 'action state persists between ticks')
            end,
            finish = function(_, state, reason)
                finishes[#finishes + 1] = reason
                state:command('/nav stop')
            end,
        },
    }
    local other = { id = 'other', prompt = 'Other #1#!', action = {} }
    local custom = R.new({}, {}, 'Mildgyth')
    custom.log = function() end
    Emotes.register(custom, { move, other })
    local function customFire(id, kind, who)
        mock.events['autolua_emote_' .. id .. '_' .. kind].cb('', who)
    end
    before = #mock.commands
    customFire('test_move', 'prompt', 'Mildgyth')
    local state = custom.emote
    eq(begins, 1, 'custom begin runs once')
    eq(count('/nav locyxz 10 20 30', before), 1, 'owning action can move through lock')
    eq(count('/keypress DUCK', before), 0, 'custom movement does not duck')
    customFire('test_move', 'prompt', 'Mildgyth')
    customFire('other', 'prompt', 'Mildgyth')
    eq(begins, 1, 'duplicates and overlapping rules cannot restart or take ownership')
    eq(custom.emote, state, 'overlapping prompt preserves active action')
    custom:command({}, '/nav locyxz 99 99 99')
    eq(count('/nav locyxz 99 99 99', before), 0, 'normal movement stays locked')
    mock.time = mock.time + 100
    Emotes.tick(custom)
    assert(ticks >= 2, 'custom tick runs across pulses')
    customFire('test_move', 'success', 'Dantea')
    eq(custom.emote, state, 'custom success matcher rejects another character')
    customFire('test_move', 'success', 'Mildgyth')
    eq(custom.emote, nil, 'custom success releases ownership')
    eq(finishes[1], 'success', 'custom cleanup receives resolution reason')
    before = #mock.commands
    state:command('/nav locyxz 10 20 30')
    eq(#mock.commands, before, 'completed action cannot issue late commands')
    customFire('test_move', 'prompt', 'Mildgyth')
    mock.values['Zone.ID'] = '114'
    Emotes.tick(custom)
    eq(finishes[2], 'death or zone change', 'reset cleans custom movement too')
    mock.values['Zone.ID'] = '113'

    local broken = {
        id = 'broken',
        prompt = 'Broken #1#!',
        action = {
            begin = function()
                error('synthetic action failure')
            end,
            tick = function()
                error('tick must not run after action error')
            end,
        },
    }
    local failed = R.new({}, {}, 'Mildgyth')
    failed.log = function() end
    Emotes.register(failed, { broken })
    mock.events.autolua_emote_broken_prompt.cb('', 'Mildgyth')
    assert(failed.emote.failed and failed.emote.actionError, 'custom error is contained and held')
    failed:dispatch('emote', 'release')
    eq(failed.emote, nil, 'custom errors allow manual recovery')

    -- Actions without a server success line can explicitly finish after a
    -- verified local condition (for example reaching the destination).
    local arrived = {
        id = 'arrived',
        prompt = 'Go #1#!',
        action = {
            tick = function(_, active)
                active:complete()
            end,
        },
    }
    local localResult = R.new({}, {}, 'Mildgyth')
    localResult.log = function() end
    Emotes.register(localResult, { arrived })
    mock.events.autolua_emote_arrived_prompt.cb('', 'Mildgyth')
    eq(localResult.emote, nil, 'custom action can explicitly complete on arrival')

    local cleanup = {
        id = 'cleanup',
        prompt = 'Go #1#!',
        success = 'Done!',
        action = {
            finish = function()
                error('synthetic cleanup failure')
            end,
        },
    }
    Emotes.register(localResult, { cleanup })
    mock.events.autolua_emote_cleanup_prompt.cb('', 'Mildgyth')
    mock.events.autolua_emote_cleanup_success.cb('Done!')
    assert(localResult.emote and localResult.emote.failed, 'cleanup failure cannot report success')
    localResult:dispatch('emote', 'release')
    eq(localResult.emote, nil, 'manual override releases even a broken cleanup')

    -- Sustain the duck action if a movement plugin restarts while held.
    before = #mock.commands
    mock.values['Me.Ducking'] = 'TRUE'
    mock.values['Navigation.Active'] = 'TRUE'
    local duck = R.new({}, {}, 'Mildgyth')
    duck.log = function() end
    Emotes.register(duck)
    mock.events[prefix .. 'prompt'].cb('', 'Mildgyth')
    eq(count('/keypress DUCK', before), 0, 'an already ducked prompt never stands')
    mock.time = mock.time + 100
    before = #mock.commands
    Emotes.tick(duck)
    eq(count('/nav stop', before), 1, 'duck action cancels restarted navigation')
    -- Replay the live monk sequence: first knee succeeds, the second is
    -- cancelled by the phase-change line in the same event drain as its prompt.
    local monk = R.new({}, {}, 'Dantea')
    local messages = {}
    monk.log = function(_, message)
        messages[#messages + 1] = message
    end
    Emotes.register(monk)
    mock.values = { ['Zone.ID'] = '113', ['Me.Ducking'] = 'FALSE' }
    local cmd, drain = mq.cmd, mq.doevents
    mq.cmd = function(command)
        cmd(command)
        if command == '/keypress DUCK' then
            mock.values['Me.Ducking'] = mock.values['Me.Ducking'] == 'TRUE' and 'FALSE' or 'TRUE'
        elseif command == '/stand' then
            mock.values['Me.Ducking'] = 'FALSE'
        end
    end
    local prompt = 'The ice encrusted Avatar of War shouts that Dantea must bend the knee!'
    local success = 'The Avatar of War nods, accepting the subservience of those that gave it.'
    local phase = 'The Avatar of War changes the rules and chooses a new field of battle!'
    local pending = {}
    mq.doevents = function(...)
        local allowed = {}
        for _, name in ipairs({ ... }) do
            allowed[name] = true
        end
        local remaining = {}
        for _, event in ipairs(pending) do
            local name = prefix .. event[1]
            if allowed[name] then
                mock.events[name].cb(event[2], event[3])
            else
                remaining[#remaining + 1] = event
            end
        end
        pending = remaining
    end
    pending = { { 'prompt', prompt, 'Dantea' } }
    Emotes.poll(monk)
    eq(mock.values['Me.Ducking'], 'TRUE', 'first monk knee ducks')
    mock.time = mock.time + 10000
    pending = { { 'success', success } }
    Emotes.poll(monk)
    eq(monk.emote, nil, 'first monk knee releases on success')
    eq(mock.values['Me.Ducking'], 'FALSE', 'first monk knee stands')
    mock.time = mock.time + 35000
    pending = { { 'prompt', prompt, 'Dantea' }, { 'cancel', phase } }
    Emotes.poll(monk)
    eq(#pending, 0, 'filtered drain includes cancellation events')
    eq(monk.emote, nil, 'phase transition cancels second knee')
    eq(mock.values['Me.Ducking'], 'FALSE', 'phase cancellation stands monk')
    assert(
        messages[#messages]:find('result=cancelled', 1, true),
        'cancellation is distinct from success'
    )
    before = #mock.commands
    for i = 1, 5 do
        mock.time = mock.time + 100
        eq(Emotes.poll(monk), false, 'later pulses leave cancelled action inactive')
    end
    eq(count('/keypress DUCK', before), 0, 'cancelled action never ducks again')
    pending = { { 'cancel', phase } }
    mock.time = mock.time + 100
    Emotes.poll(monk)
    eq(#mock.commands, before, 'unmatched phase change leaves manual posture alone')
    mq.cmd, mq.doevents = cmd, drain
    mock.values, mock.time, mock.events = saved, time, events
    print(
        'PASS mission emote identity, sustained duck, action lock, result matching and wait preemption'
    )
end

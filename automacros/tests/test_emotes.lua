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
    mock.values, mock.time, mock.events = saved, time, events
    print(
        'PASS mission emote identity, sustained duck, action lock, result matching and wait preemption'
    )
end

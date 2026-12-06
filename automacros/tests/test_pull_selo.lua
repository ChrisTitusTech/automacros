-- Puller requests must reach the bard's next safe AA slot and never deadlock.
return function(setup, mock, eq)
    local saved = mock.values
    mock.values = {
        ['Group.Members'] = '1',
        ['Group.Member[1].ID'] = '20',
        ['Group.Member[1].Name'] = 'BravoBard',
        ['Group.Member[1].Class.ShortName'] = 'BRD',
        ['EverQuest.Server'] = 'erollisi',
    }
    local monk = setup('mnk')
    local Monk = require('automacros.mnk')
    local s = {}
    local sent = #mock.actorSends
    eq(Monk.pullSpeedReady(monk, s, mock.time), false, 'wait briefly for requested speed')
    eq(#mock.actorSends, sent + 1, 'send Actors request immediately')
    eq(mock.actorSends[#mock.actorSends].address.character, 'BravoBard', 'address group bard')
    eq(mock.actorSends[#mock.actorSends].payload.op, 'pullselo', 'request explicit Selo AA')
    eq(Monk.pullSpeedReady(monk, s, mock.time + 1000), false, 'wait for actual buff despite ack')
    eq(#mock.actorSends, sent + 1, 'throttle requests')
    monk.actor = nil
    eq(
        Monk.pullSpeedReady(monk, s, mock.time + 15000),
        true,
        'failed delivery cannot stall pulls forever'
    )
    mock.values["Me.BuffDuration[=Selo's Accelerato].Raw"] = '300000'
    eq(
        Monk.pullSpeedReady(monk, s, mock.time + 16000),
        true,
        'actual buff releases pull immediately'
    )
    eq(s.seloWaitAt, nil, 'buff confirmation resets bounded wait')
    mock.values["Me.BuffDuration[=Selo's Accelerato].Raw"] = '0'
    eq(
        Monk.pullSpeedReady(monk, s, mock.time + 17000),
        false,
        'next buff loss starts a fresh bounded wait'
    )

    mock.values = {
        ['Group.Members'] = '1',
        ['Group.Member[1].Name'] = 'AlphaMonk',
        ['EverQuest.Server'] = 'erollisi',
        ['Me.Class.ShortName'] = 'BRD',
        ['Me.Standing'] = 'TRUE',
        ['Me.Casting.ID'] = '0',
        ["Me.AltAbilityReady[Selo's Sonata]"] = 'TRUE',
        ["Me.BuffDuration[=Selo's Accelerato].Raw"] = '250000',
    }
    local bard = setup('brd')
    bard.seloNext = mock.time + 300000
    local reply
    bard.actor.handler({
        content = { version = 1, kind = 'control', op = 'pullselo' },
        sender = { character = 'AlphaMonk', server = 'erollisi' },
        reply = function(_, p)
            reply = p
        end,
    })
    eq(reply.kind, 'ack', 'group monk request acknowledged')
    eq(bard.pullSeloUntil, mock.time + 10000, 'request schedules immediate priority slot')
    -- Even an already scheduled normal refresh must not delay this request.
    bard.seloNext = mock.time + 300000
    local Camp = require('automacros.camp')
    local returnTick = Camp.returnTick
    Camp.returnTick = function()
        error('Selo request must run before camp upkeep')
    end
    local before = #mock.commands
    require('automacros.brd').classmainloop(bard)
    Camp.returnTick = returnTick
    eq(#mock.commands, before + 1, 'priority slot only activates Selo')
    eq(mock.commands[#mock.commands], '/squelch /alt act 3704', 'activate bard Selo AA now')
    eq(bard.pullSeloUntil, nil, 'consume handled request')
    bard.pullSeloUntil = mock.time + 10000
    eq(require('automacros.bard').selo(bard), false, 'duplicate request respects AA retry throttle')
    mock.values = saved
    print(
        'PASS Actors pull Selo delivery, bard priority, actual buff confirmation and bounded wait'
    )
end

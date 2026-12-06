return function(setup, mock, eq)
    local mq = require('mq')
    local Cast = require('automacros.cast')
    local saved, time, delay = mock.values, mock.time, mq.delay
    mock.values = {}
    local r = setup('clr')
    r.tankMonitor = nil
    local issued, startAt, endAt, pauseTarget
    r.command = function(_, _, line)
        mock.commands[#mock.commands + 1] = line
        if line == '/cast 2' then
            issued = mock.time
            -- Readiness may drop before the casting ID/window arrives.
            mock.values['Me.SpellReady[Remedy]'] = 'FALSE'
        end
        if line == '/afollow pause' then
            mock.values['AdvPath.Paused'] = 'TRUE'
            if pauseTarget then
                mock.values['Target.ID'] = tostring(pauseTarget)
            else
                mock.values['Me.SpellReady[Remedy]'] = 'FALSE'
            end
        end
    end
    mq.delay = function(ms, predicate)
        delay(ms, predicate)
        if issued and startAt and mock.time >= issued + startAt then
            mock.values['Me.Casting.ID'] = endAt and mock.time >= issued + endAt and '0' or '123'
        end
    end
    local function reset(castTime, start, finish)
        issued, startAt, endAt = nil, start, finish
        pauseTarget = nil
        mock.values = {
            ['Me.Class.ShortName'] = 'CLR',
            ['Me.Gem[Remedy]'] = '2',
            ['Me.SpellReady[Remedy]'] = 'TRUE',
            ['Me.Casting.ID'] = '0',
            ['Target.ID'] = '123',
            ['Spell[Remedy].MyCastTime.Raw'] = castTime,
        }
    end
    reset('600', 100, 700)
    eq(Cast.cast(r, 'Remedy'), 'CAST_SUCCESS', 'delayed casting state eventually completes')
    assert(mock.time >= issued + 700, 'gem blackout cannot complete a timed heal before it starts')
    reset('600')
    eq(Cast.cast(r, 'Remedy'), 'CAST_NOTREADY', 'gem blackout alone cannot confirm a timed heal')
    reset(nil)
    eq(Cast.cast(r, 'Remedy'), 'CAST_NOTREADY', 'missing cast time is not proof of an instant heal')
    reset('0')
    eq(Cast.cast(r, 'Remedy'), 'CAST_SUCCESS', 'known instant spell can confirm from cooldown')
    reset('600', 20, 620)
    eq(Cast.cast(r, 'Remedy'), 'CAST_SUCCESS', 'ordinary timed heal completes')
    reset('600', 20, 620)
    mock.values['AdvPath.Following'] = 'TRUE'
    mock.values['AdvPath.Paused'] = 'FALSE'
    eq(Cast.cast(r, 'Remedy'), 'CAST_NOTREADY', 'readiness is rechecked after pausing travel')
    eq(issued, nil, 'no cast command after readiness was lost during travel pause')
    reset('600', 20, 620)
    mock.values['AdvPath.Following'] = 'TRUE'
    mock.values['AdvPath.Paused'] = 'FALSE'
    pauseTarget = 456
    eq(Cast.cast(r, 'Remedy'), 'CAST_NOTARGET', 'target change during travel pause aborts heal')
    eq(issued, nil, 'queued heal is never sent to the replacement target')
    reset('600', 20)
    eq(Cast.cast(r, 'Remedy'), 'CAST_UNKNOWN', 'a cast still active at timeout is not successful')
    assert(mock.time >= issued + 5600, 'completion timeout remains bounded')
    mock.values, mock.time, mq.delay = saved, time, delay
    print(
        'PASS timed cast confirmation, instant casts, timeout and post-pause readiness/target races'
    )
end

return function(setup, mock, eq)
    local mq = require('mq')
    local Cast = require('automacros.cast')
    local saved, time, delay = mock.values, mock.time, mq.delay
    mock.values = {}
    local r = setup('clr')
    r.tankMonitor = nil
    local issued, startAt, endAt, pauseTarget, cooldownAt, reject, takehold
    r.command = function(_, _, line)
        mock.commands[#mock.commands + 1] = line
        if line == '/cast 2' then
            issued = mock.time
            -- Readiness may drop before the casting ID/window arrives.
            mock.values['Me.SpellReady[Remedy]'] = 'FALSE'
        end
        if line == '/squelch /alt act 463' then
            issued = mock.time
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
        if issued and cooldownAt and mock.time >= issued + cooldownAt then
            mock.values['Me.GemTimer[Remedy].Raw'] = '5000'
            mock.values['Me.AltAbilityTimer[Guardian]'] = '90000'
            if reject then
                mock.events.autolua_cast_3.cb()
            end
            if takehold then
                mock.events.autolua_cast_4.cb(takehold)
            end
        end
    end
    local function reset(castTime, start, finish)
        issued, startAt, endAt = nil, start, finish
        pauseTarget = nil
        cooldownAt = nil
        reject = nil
        takehold = nil
        mock.values = {
            ['Me.Class.ShortName'] = 'CLR',
            ['Me.Gem[Remedy]'] = '2',
            ['Me.SpellReady[Remedy]'] = 'TRUE',
            ['Me.GemTimer[Remedy].Raw'] = '0',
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
    reset('0')
    eq(
        Cast.cast(r, 'Remedy'),
        'CAST_NOTREADY',
        'even an instant estimate cannot prove gem consumption'
    )
    reset('600')
    mock.values['Me.GemTimer[Remedy].Raw'] = '1000'
    eq(
        Cast.cast(r, 'Remedy'),
        'CAST_NOTREADY',
        'an unchanged preexisting timer cannot confirm a cast'
    )
    reset(nil)
    eq(Cast.cast(r, 'Remedy'), 'CAST_NOTREADY', 'missing cast time is not proof of an instant heal')
    reset('0')
    cooldownAt = 20
    eq(Cast.cast(r, 'Remedy'), 'CAST_SUCCESS', 'known instant spell can confirm from cooldown')
    reset('0')
    cooldownAt = 20
    takehold = 'Your Secondary Proc spell did not take hold. (Blocked by Other Buff.)'
    eq(
        Cast.cast(r, 'Remedy'),
        'CAST_SUCCESS',
        'unrelated rejected proc does not fail the parent cast'
    )
    reset('0')
    cooldownAt = 20
    takehold = 'Your Remedy spell did not take hold. (Blocked by Stronger Buff.)'
    eq(
        Cast.cast(r, 'Remedy'),
        'CAST_TAKEHOLD',
        'matching rejection still overrides consumed cooldown'
    )
    assert(
        table.concat(r.messages, '\n'):find('Blocked by Stronger Buff.', 1, true),
        'exact server stacking blocker is logged'
    )
    reset('0')
    cooldownAt = 20
    mock.values['Spell[Remedy].NumEffects'] = '1'
    mock.values['Spell[Remedy].Attrib[1]'] = '374'
    mock.values['Spell[Remedy].Trigger[1].Name'] = 'Remedy Payload'
    mock.values['Spell[Remedy Payload].Beneficial'] = 'TRUE'
    mock.values['Spell[Remedy Payload].Duration.TotalSeconds'] = '60'
    takehold = 'Your Remedy Payload spell did not take hold. (Blocked by Stronger Buff.)'
    eq(
        Cast.cast(r, 'Remedy'),
        'CAST_TAKEHOLD',
        'rejected persistent wrapper payload belongs to the cast'
    )
    reset('600')
    cooldownAt = 20
    local before = mock.time
    eq(
        Cast.cast(r, 'Remedy'),
        'CAST_SUCCESS',
        'Quick Time heal confirms despite positive estimated time'
    )
    assert(mock.time - before < 200, 'accelerated heal does not wait through the startup timeout')
    reset('600')
    cooldownAt, reject = 20, true
    eq(
        Cast.cast(r, 'Remedy'),
        'CAST_INTERRUPTED',
        'client interruption overrides a consumed cooldown'
    )
    reset('600')
    cooldownAt = 20
    mock.values['Me.AltAbilityReady[463]'] = 'TRUE'
    mock.values['Me.AltAbility[463].Spell.Name'] = 'Guardian Spell'
    mock.values['Me.AltAbility[463].Name'] = 'Guardian'
    mock.values['Me.AltAbilityTimer[Guardian]'] = '0'
    mock.values['Spell[Guardian Spell].MyCastTime.Raw'] = '1000'
    eq(Cast.aa(r, 463), 'CAST_SUCCESS', 'AA own reuse timer also confirms a missed casting bar')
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

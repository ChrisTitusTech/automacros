return function(setup, mock, eq)
    local mq, Cast = require('mq'), require('automacros.cast')
    local saved, time, delay = mock.values, mock.time, mq.delay
    mock.values = {}
    local r = setup('clr')
    r.tankMonitor = nil
    local issued, change, stops, instant
    r.command = function(_, _, line)
        if line == '/cast 2' then
            issued = mock.time
            mock.values['Me.GemTimer[Heal].Raw'] = '5000'
            mock.values['Me.Casting.ID'] = instant and '0' or '777'
        elseif line == '/stopcast' then
            stops = stops + 1
            mock.values['Me.Casting.ID'] = '0'
        end
    end
    mq.delay = function(ms, predicate)
        delay(ms, predicate)
        if issued then
            if mock.time - issued >= 100 and change then
                change()
            end
            if mock.time - issued >= 600 then
                mock.values['Me.Casting.ID'] = '0'
            end
        end
    end
    local function reset(kind)
        issued, change, stops, instant = nil, nil, 0, false
        mock.values = {
            ['Me.Gem[Heal]'] = '2',
            ['Me.SpellReady[Heal]'] = 'TRUE',
            ['Me.Casting.ID'] = '0',
            ['Me.GemTimer[Heal].Raw'] = '0',
            ['Target.ID'] = '123',
            ['Spawn[id 123].ID'] = '123',
            ['Spawn[id 123].Type'] = 'PC',
            ['Spawn[id 123].Dead'] = 'FALSE',
            ['Spawn[id 123].Distance3D'] = '20',
            ['Spell[Heal].TargetType'] = kind or 'Single',
            ['Spell[Heal].MyCastTime.Raw'] = '600',
            ['Spell[Heal].MyRange'] = '220',
            ['Spell[Heal].Range'] = '200',
        }
    end
    reset()
    change = function()
        mock.values['Spawn[id 123].Dead'] = 'TRUE'
    end
    eq(Cast.cast(r, 'Heal'), 'CAST_NOTARGET', 'recipient death cancels in-flight heal')
    eq(stops, 1, 'one stop command for dead recipient')
    eq(r.castRecipient, nil, 'recipient state released after cancellation')
    eq(r.activeCast, nil, 'owned active cast released')
    reset()
    change = function()
        mock.values['Spawn[id 123].ID'] = '0'
    end
    eq(Cast.cast(r, 'Heal'), 'CAST_NOTARGET', 'despawn cancels cast')
    reset()
    change = function()
        mock.values['Spawn[id 123].Distance3D'] = '250'
    end
    eq(Cast.cast(r, 'Heal'), 'CAST_OUTOFRANGE', 'leaving focused range cancels cast')
    eq(stops, 1, 'range cancellation stops casting')
    reset()
    change = function()
        mock.values['Spawn[id 123].Distance3D'] = '240'
    end
    eq(Cast.cast(r, 'Heal'), 'CAST_SUCCESS', 'focused range and small movement margin retained')
    eq(stops, 0, 'no jitter cancellation at range boundary')
    reset()
    change = function()
        mock.values['Target.ID'] = '456'
        mock.values['Spawn[id 456].Dead'] = 'TRUE'
    end
    eq(Cast.cast(r, 'Heal'), 'CAST_SUCCESS', 'manual retarget cannot redirect recipient monitoring')
    reset()
    mock.values['Spawn[id 123].Distance3D'] = 'NULL'
    eq(Cast.cast(r, 'Heal'), 'CAST_SUCCESS', 'unknown distance is not proof of invalid range')
    reset('Corpse')
    mock.values['Spawn[id 123].Type'] = 'Corpse'
    mock.values['Spawn[id 123].Dead'] = 'TRUE'
    eq(Cast.cast(r, 'Heal'), 'CAST_SUCCESS', 'resurrection can finish on a corpse')
    reset('Corpse')
    mock.values['Spawn[id 123].Type'] = 'Corpse'
    change = function()
        mock.values['Spawn[id 123].ID'] = '0'
    end
    eq(Cast.cast(r, 'Heal'), 'CAST_NOTARGET', 'disappearing corpse cancels resurrection')
    for _, kind in ipairs({ 'Self', 'Group v2', 'PB AE' }) do
        reset(kind)
        change = function()
            mock.values['Spawn[id 123].ID'] = '0'
        end
        eq(Cast.cast(r, 'Heal'), 'CAST_SUCCESS', kind .. ' ignores incidental target loss')
    end
    reset()
    mock.values['Spawn[id 123].ID'] = '0'
    eq(Cast.cast(r, 'Heal'), 'CAST_NOTARGET', 'missing recipient rejected before command')
    eq(issued, nil, 'no cast command on invalid recipient')
    reset()
    instant = true
    change = function()
        mock.values['Spawn[id 123].ID'] = '0'
    end
    eq(
        Cast.cast(r, 'Heal'),
        'CAST_SUCCESS',
        'completed instant cast is never canceled retrospectively'
    )
    reset()
    r.command = function()
        error('simulated command failure')
    end
    local ok = pcall(Cast.cast, r, 'Heal')
    eq(ok, false, 'cast errors propagate')
    eq(r.castRecipient, nil, 'recipient released on error')
    eq(r.activeCast, nil, 'owned active cast released on error')
    eq(r.casting.spell, nil, 'failed command leaves no active outcome listener')
    mock.values, mock.time, mq.delay = saved, time, delay
    print(
        'PASS recipient death/despawn/range cancellation, group/self/rez exceptions and cast cleanup'
    )
end

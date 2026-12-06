return function(setup, mock, eq)
    local War = require('automacros.warrior')
    local saved, time = mock.values, mock.time
    mock.values = {}
    local r = setup('war')
    local stand, ac = 'Ultimate Stand Discipline', 'Courageous Defense'
    r:set({}, 'meleemit', stand)
    r:set({}, 'defenseac', ac)
    r:set({}, 'missall', 'Fortitude Discipline')
    mock.values = {
        ['Me.Standing'] = 'TRUE',
        ['Me.PctHPs'] = 100,
        ['Me.Endurance'] = 20000,
        ['Me.ActiveDisc.Name'] = 'NULL',
        ['Me.CombatAbilityReady[' .. stand .. ']'] = 'TRUE',
        ['Me.CombatAbilityReady[' .. ac .. ']'] = 'TRUE',
        ['Spell[' .. stand .. '].Duration.TotalSeconds'] = 180,
    }
    local before = #mock.commands
    eq(War.discipline(r, stand, true), 'PENDING', 'request major defense')
    mock.time = mock.time + 300
    mock.values['Me.CombatAbilityReady[' .. stand .. ']'] = 'FALSE'
    War.updateDisc(r)
    eq(r.warrior.pending.spell, stand, 'cooldown alone does not finish slot confirmation early')
    eq(War.discipline(r, ac, true), 'SKIPPED', 'AC cannot enter delayed major-defense slot')
    eq(#mock.commands, before + 1, 'no stopdisc or AC during activation gap')
    mock.time = mock.time + 900
    mock.values['Me.ActiveDisc.Name'] = stand
    War.updateDisc(r)
    eq(r.warrior.pending, nil, 'visible major defense confirms')
    eq(War.ready(r, ac), false, 'active Stand blocks AC upkeep')
    mock.values['Me.ActiveDisc.Name'] = 'NULL'
    eq(
        War.ready(r, ac),
        false,
        'transient empty slot still protected for observed defense duration'
    )

    -- Instant attacks remain usable alongside the reserved slot.
    mock.values['Me.CombatAbilityReady[Shield Sunder]'] = 'TRUE'
    eq(War.discipline(r, 'Shield Sunder', false), 'PENDING', 'instant damage does not need slot')
    mock.values['Me.CombatAbilityReady[Shield Sunder]'] = 'FALSE'
    War.updateDisc(r)
    eq(r.warrior.pending, nil, 'instant attack still confirms from cooldown')
    mock.time = mock.time + 180000
    eq(War.ready(r, ac), true, 'AC becomes available after defense reservation expires')
    mock.values['Me.ActiveDisc.ID'] = 123
    eq(War.ready(r, ac), false, 'active ID blocks AC even with unavailable name')
    mock.values['Me.ActiveDisc.ID'] = 0

    -- Replay a cooldown-only confirmation with no active name at all.
    r.warrior.retry[stand] = nil
    mock.values['Me.CombatAbilityReady[' .. stand .. ']'] = 'TRUE'
    eq(War.discipline(r, stand, true), 'PENDING', 'second major defense request')
    mock.values['Me.CombatAbilityReady[' .. stand .. ']'] = 'FALSE'
    mock.time = mock.time + 2600
    War.updateDisc(r)
    eq(r.warrior.pending, nil, 'cooldown fallback releases pending after grace')
    eq(War.ready(r, ac), false, 'cooldown fallback retains slot reservation')

    -- A health crash can preempt delayed major activation with Fortitude.
    r.warrior.retry[stand] = nil
    mock.values['Me.CombatAbilityReady[' .. stand .. ']'] = 'TRUE'
    eq(War.discipline(r, stand, true), 'PENDING', 'major defense before health crash')
    mock.values['Me.PctHPs'] = 15
    mock.values['Me.CombatAbilityReady[Fortitude Discipline]'] = 'TRUE'
    eq(War.mitigate(r, true), true, 'Fortitude preempts delayed mitigation at critical HP')
    eq(
        r.warrior.pending.spell,
        'Fortitude Discipline',
        'emergency avoidance owns pending activation'
    )
    mock.values, mock.time = saved, time
    print(
        'PASS warrior delayed major defense, AC slot protection, instant attacks and emergency preemption'
    )
end

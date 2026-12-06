return function(setup, mock, eq)
    local War = require('automacros.warrior')
    local saved, time = mock.values, mock.time
    local function fresh()
        mock.values = {}
        local r = setup('war')
        mock.values = {
            ['Me.Combat'] = 'TRUE',
            ['Me.Standing'] = 'TRUE',
            ['Me.PctHPs'] = 100,
            ['Me.PctEndurance'] = 80,
            ['Me.Endurance'] = 50000,
            ['Target.ID'] = 99,
            ['Target.Type'] = 'NPC',
            ['Target.PctHPs'] = 80,
            ['Target.Distance3D'] = 15,
            ['Target.MaxRangeTo'] = 25,
            ['Target.LineOfSight'] = 'TRUE',
        }
        r:set({}, 'UseMelee', 1)
        for _, key in ipairs({
            'shieldhit',
            'ref_SelfBuffSingle',
            'ref_StrikeDisc',
            'ref_AggroPet',
            'aehitall',
        }) do
            r:set({}, key, 'NULL')
        end
        mock.commands = {}
        return r
    end
    local function disc(r, key, name, range)
        r:set({}, key, name)
        mock.values['Me.CombatAbility[' .. name .. ']'] = 1
        mock.values['Me.CombatAbilityReady[' .. name .. ']'] = 'TRUE'
        mock.values['Spell[' .. name .. '].MyRange'] = range or 0
    end
    local r = fresh()
    disc(r, 'shieldhit', 'Shield Sunder', 20)
    War.offense(r, 99)
    eq(mock.commands[1], '/doability "Shield Sunder"', 'healthy tank uses Shield Sunder')
    War.offense(r, 99)
    eq(#mock.commands, 1, 'pending activation prevents duplicate discipline requests')

    for key, value in pairs({
        ['Me.Combat'] = 'FALSE',
        ['Me.Standing'] = 'FALSE',
        ['Me.Stunned'] = 'TRUE',
        ['Me.Invis'] = 'TRUE',
        ['Me.Casting.ID'] = 123,
        ['Target.ID'] = 100,
        ['Target.Type'] = 'PC',
        ['Target.PctHPs'] = 0,
        ['Target.LineOfSight'] = 'FALSE',
        ['Target.Mezzed.SpellID'] = 123,
        ['Target.Distance3D'] = 30,
        ['Target.MaxRangeTo'] = 0,
    }) do
        r = fresh()
        disc(r, 'shieldhit', 'Shield Sunder', 20)
        mock.values['Me.AbilityReady[Kick]'] = 'TRUE'
        mock.values[key] = value
        War.offense(r, 99)
        eq(#mock.commands, 0, 'offense safety guard ' .. key)
    end
    r = fresh()
    disc(r, 'ref_StrikeDisc', 'Precision Strike', 10)
    mock.values['Target.PctHPs'] = 19
    War.offense(r, 99)
    eq(#mock.commands, 0, 'weapon range does not override shorter ability range')
    mock.values['Target.Distance3D'] = 9
    War.offense(r, 99)
    eq(mock.commands[1], '/doability "Precision Strike"', 'strike usable at its own range')

    for _, hp in ipairs({ 80, 20, 19 }) do
        r = fresh()
        disc(r, 'ref_StrikeDisc', 'Precision Strike', 20)
        mock.values['Target.PctHPs'] = hp
        War.offense(r, 99)
        eq(#mock.commands, hp < 20 and 1 or 0, 'execute HP restriction at ' .. hp)
    end

    r = fresh()
    disc(r, 'shieldhit', 'Shield Sunder', 20)
    mock.values['Me.PctEndurance'] = 25
    mock.values['Me.AbilityReady[Kick]'] = 'TRUE'
    War.offense(r, 99)
    eq(#mock.commands, 1, 'reserve endurance while retaining free melee skill')
    eq(mock.commands[1], '/squelch /doability Kick', 'free kick at low endurance')

    r = fresh()
    disc(r, 'ref_SelfBuffSingle', 'Determined Reprisal')
    mock.values['Me.Buff[Determined Reprisal].ID'] = 123
    War.offense(r, 99)
    eq(#mock.commands, 0, 'do not recast an active Reprisal')
    mock.values['Me.Buff[Determined Reprisal].ID'] = 0
    mock.values['Spell[Determined Reprisal].Stacks'] = 'FALSE'
    War.offense(r, 99)
    eq(#mock.commands, 0, 'do not cast conflicting Reprisal')

    r = fresh()
    disc(r, 'aehitall', 'Tempest Blades')
    War.offense(r, 99)
    eq(#mock.commands, 0, 'area damage fails closed without verified safe surroundings')

    r = fresh()
    r.warriorHardEncounter = true
    local name = "Wars Sheol's Heroic Blade"
    mock.values['Me.AltAbility[' .. name .. '].ID'] = 3000
    mock.values['Me.AltAbilityReady[' .. name .. ']'] = 'TRUE'
    mock.values['Me.ActiveDisc.Name'] = "Brightfeld's Onslaught Discipline"
    War.offense(r, 99)
    eq(#mock.commands, 0, 'Heroic Blade held during Onslaught')
    mock.values['Me.ActiveDisc.Name'] = 'Courageous Defense'
    War.offense(r, 99)
    eq(mock.commands[1], '/squelch /alt act 3000', 'compatible burn preserves tank defense')
    War.offense(r, 99)
    eq(#mock.commands, 1, 'AA request paced while client readiness catches up')
    r = fresh()
    r.warriorHostileCount = 2
    r.warriorXTIds = { [99] = true, [100] = true }
    r.warrior.nearby = { id = 99, radius = 60, ids = { 99, 100 }, untilTime = mock.time + 500 }
    eq(War.safeAreaAggro(r, true), true, 'confirmed unmezzed pack allows area damage')
    mock.values['Spawn[id 100].Mezzed.SpellID'] = 123
    eq(War.safeAreaAggro(r, true), false, 'sleeping add blocks area damage')
    eq(War.safeAreaAggro(r), true, 'non-damaging area threat retains its existing safety policy')
    local TLO = require('automacros.tlo').TLO
    local spawn = TLO.Spawn
    TLO.Spawn = function()
        return {}
    end
    eq(
        War.safeAreaAggro(r, true),
        false,
        'missing Spawn.Mezzed withholds area damage without error'
    )
    TLO.Spawn = spawn

    r = fresh()
    mock.values['Me.XTarget'] = 1
    mock.values['Me.XTargetSlots'] = 1
    mock.values['Me.XTarget[1].ID'] = 99
    mock.values['Me.XTarget[1].Type'] = 'NPC'
    mock.values['Me.XTarget[1].PctHPs'] = 80
    mock.values['Me.XTarget[1].Distance'] = 15
    mock.values['Me.XTarget[1].PctAggro'] = 50
    mock.values['Me.AbilityReady[Taunt]'] = 'TRUE'
    mock.values['Me.AltAbility[Blast of Anger].ID'] = 3646
    mock.values['Me.AltAbility[Blast of Anger].Spell.MyRange'] = 100
    mock.values['Me.AltAbilityReady[Blast of Anger]'] = 'TRUE'
    r.funcs.checkaggro = function() end
    r.funcs.sitcheck = function() end
    War.tick(r)
    local commands = table.concat(mock.commands, '\n')
    assert(commands:find('/doability Taunt', 1, true), 'lost aggro taunts')
    assert(commands:find('/alt act 3646', 1, true), 'taunt does not postpone snap hate')
    mock.values, mock.time = saved, time
    print(
        'PASS warrior sustained offense, safety guards, endurance reserve, range and burn conflicts'
    )
end

return function(setup, mock, eq)
    local Cast, Cures = require('automacros.cast'), require('automacros.cleric_cures')
    local saved, time, aa = mock.values, mock.time, Cast.aa
    mock.values = {}
    local r = setup('clr')
    local calls, result = {}, 'CAST_SUCCESS'
    Cast.aa = function(_, id)
        calls[#calls + 1] = id
        return result
    end
    r.funcs.spellqueue = function(_, spell)
        calls[#calls + 1] = spell
        return result
    end
    local function reset()
        r.clericCures, calls, result = nil, {}, 'CAST_SUCCESS'
        r:set({}, 'NoCures', 0)
        r:set({}, 'CureTimer', 0)
        r:set({}, 'bigheal1', 'Renewal')
        r:set({}, 'bigheal2', 'NULL')
        mock.values = {
            ['Zone.ID'] = '1',
            ['Me.ID'] = '1',
            ['Me.PctHPs'] = '100',
            ['Group'] = '2',
            ['Group.Members'] = '2',
            ['Group.Member[1].ID'] = '123',
            ['Group.Member[2].ID'] = '124',
            ['Spawn[id 123].ID'] = '123',
            ['Spawn[id 123].Name'] = 'Tank',
            ['Spawn[id 123].Type'] = 'PC',
            ['Spawn[id 123].Distance3D'] = '20',
            ['Spawn[id 124].ID'] = '124',
            ['Spawn[id 124].Type'] = 'PC',
            ['Spawn[id 124].Distance3D'] = '20',
            ['Target.ID'] = '1',
            ['Target.Type'] = 'PC',
        }
    end
    local function ability(id, name, kind, spa)
        mock.values['Me.AltAbilityReady[' .. id .. ']'] = 'TRUE'
        mock.values['Me.AltAbility[' .. id .. '].Spell.Name'] = name
        mock.values['Spell[' .. name .. '].TargetType'] = kind
        mock.values['Spell[' .. name .. '].AERange'] = '100'
        mock.values['Spell[' .. name .. '].MyRange'] = '200'
        mock.values['Spell[' .. name .. '].NumEffects'] = '1'
        mock.values['Spell[' .. name .. '].Attrib[1]'] = tostring(spa)
        mock.values['Spell[' .. name .. '].Base[1]'] = '-30'
    end
    reset()
    ability(153, 'Group Cure', 'Group v2', 36)
    for _ = 1, 100 do
        r:call('singlecure', 123)
    end
    eq(#calls, 0, 'tell/single-cure requests do not cast before healing')
    local count = 0
    for _ in pairs(r.clericCures.pending) do
        count = count + 1
    end
    eq(count, 1, 'duplicate requests coalesce')
    Cures.request(r, 124)
    eq(Cures.tick(r), true, 'one group cure services queued group members')
    eq(#calls, 1, 'one action for both requests')
    eq(calls[1], 153, 'available group cure selected')
    eq(next(r.clericCures.pending), nil, 'covered group requests consumed together')
    eq(r:get({}, 'CureTimer'), 100, 'success earns ten-second cure cooldown')
    local beforeTime = mock.time
    for _ = 1, 1000 do
        Cures.tick(r)
    end
    eq(mock.time, beforeTime, 'repeated queued-cure decisions never wait')
    eq(#calls, 1, 'cooldown prevents duplicate cure across 1000 passes')

    reset()
    ability(153, 'Group Cure', 'Group v2', 36)
    result = 'CAST_NOTREADY'
    Cures.request(r, 123)
    Cures.tick(r)
    eq(r:get({}, 'CureTimer'), 0, 'failed attempt does not suppress cures for ten seconds')
    assert(r.clericCures.pending[123], 'failed request retained')
    Cures.tick(r)
    eq(#calls, 1, 'failure is paced')
    mock.time = mock.time + 3000
    result = 'CAST_SUCCESS'
    Cures.tick(r)
    eq(#calls, 2, 'failure can retry after three seconds')

    reset()
    ability(41, 'Self Cure', 'Self', 36)
    Cures.request(r, 123)
    eq(Cures.tick(r), false, 'self-only AA cannot be spent for another recipient')
    eq(#calls, 0, 'no misdirected self cure')
    reset()
    ability(41, 'Self Cure', 'Self', 369)
    mock.values['Me.Corrupted.ID'] = '900'
    Cures.tick(r)
    eq(calls[1], 41, 'corruption detected and matched to a capable cure')
    reset()
    ability(41, 'Poison Cure', 'Self', 36)
    mock.values['Me.Cursed.ID'] = '901'
    eq(Cures.tick(r), false, 'poison-only action not spent on a curse')
    eq(#calls, 0, 'unsupported counter family does not waste cooldown')

    reset()
    ability(153, 'Group Cure', 'Group v2', 36)
    mock.values['Me.Poisoned.ID'] = '900'
    mock.values['Me.Corrupted.ID'] = '901'
    Cures.tick(r)
    assert(r.clericCures.pending[1].needs[369], 'partial cure retains unsupported counters')
    eq(r.clericCures.pending[1].needs[36], nil, 'removed counter family not retained')

    reset()
    ability(153, 'Group Cure', 'Group v2', 116)
    mock.values['Target.ID'] = '123'
    mock.values['Target.BuffsPopulated'] = 'TRUE'
    mock.values['Target.Cursed.SpellID'] = '902'
    local at, before = mock.time, #mock.commands
    Cures.tick(r)
    eq(mock.time, at, 'retargeting a cure never waits')
    eq(#calls, 0, 'cast awaits acquisition of group-cure center')
    eq(mock.commands[#mock.commands], '/target id 1', 'group cure centered on caster')
    Cures.tick(r)
    eq(#mock.commands, before + 1, 'pending target request not spammed')
    mock.values['Target.ID'] = '1'
    Cures.tick(r)
    eq(calls[1], 153, 'group cure proceeds after target arrives')

    reset()
    ability(153, 'Group Cure', 'Group v2', 36)
    Cures.request(r, 123)
    mock.values['Me.CombatState'] = 'COMBAT'
    mock.values['Me.PctHPs'] = '30'
    eq(Cures.tick(r), false, 'critical healing suppresses queued cures')
    eq(#calls, 0, 'critical heal never interrupted by cure')
    mock.values['Me.CombatState'] = 'ACTIVE'
    mock.values['Me.PctHPs'] = '100'
    r:set({}, 'NoCures', 1)
    eq(Cures.request(r, 124), false, 'NoCures also rejects explicit requests')
    Cures.tick(r)
    eq(next(r.clericCures.pending), nil, 'disabled cures clear outstanding requests')

    reset()
    ability(153, 'Group Cure', 'Group v2', 36)
    Cures.request(r, 123)
    mock.values['Zone.ID'] = '2'
    Cures.tick(r)
    eq(#calls, 0, 'zone changes discard queued recipient IDs')
    reset()
    ability(153, 'Group Cure', 'Group v2', 36)
    Cures.request(r, 123)
    mock.values['Spawn[id 123].Type'] = 'Corpse'
    Cures.tick(r)
    eq(#calls, 0, 'dead recipient discarded')
    reset()
    ability(153, 'Group Cure', 'Group v2', 36)
    Cures.request(r, 123)
    mock.time = mock.time + 15001
    Cures.tick(r)
    eq(#calls, 0, 'old requests expire')
    reset()
    ability(153, 'Group Cure', 'Group v2', 36)
    mock.values['Spawn[id 123].Distance3D'] = '200'
    Cures.request(r, 123)
    eq(Cures.tick(r), false, 'recipient outside group cure radius not treated as covered')

    reset()
    mock.values['Target.ID'] = '123'
    mock.values['Target.BuffsPopulated'] = 'TRUE'
    mock.values['Target.Buff[Gift of Living Death].ID'] = '903'
    mock.values['Me.Gem[Renewal]'] = '8'
    mock.values['Me.SpellReady[Renewal]'] = 'TRUE'
    mock.values['Spell[Renewal].MyRange'] = '200'
    Cures.tick(r)
    eq(calls[1], 'Renewal', 'special Renewal cure behavior retained')

    Cast.aa, mock.values, mock.time = aa, saved, time
    print(
        'PASS coordinated cure queue, counter matching, group coalescing, retries and healing guards'
    )
end

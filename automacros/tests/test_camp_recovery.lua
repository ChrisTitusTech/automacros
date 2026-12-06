return function(setup, mock, eq)
    local Camp = require('automacros.camp')
    local Bard = require('automacros.bard')
    local War = require('automacros.warrior')
    local TLO = require('automacros.tlo').TLO
    local saved, time, class = mock.values, mock.time, mock.class
    local function issued(start, line)
        for i = start + 1, #mock.commands do
            if mock.commands[i] == line then
                return true
            end
        end
        return false
    end
    local function anchor(r, enabled)
        r:set({}, 'AutoCampY', 0)
        r:set({}, 'AutoCampX', 0)
        r:set({}, 'AutoCampZ', 0)
        r:set({}, 'AutoCampZone', 101)
        r:set({}, 'AutoCampRadius', 60)
        r:set({}, 'ReturnToCamp', enabled)
    end
    for _, cls in ipairs({ 'brd', 'war', 'clr', 'mnk' }) do
        for _, enabled in ipairs({ 0, 1 }) do
            mock.values = {}
            local r = setup(cls)
            mock.values = {
                ['Zone.ID'] = '101',
                ['Me.X'] = '0',
                ['Me.Y'] = '0',
                ['Me.Z'] = '0',
                ['Me.Hovering'] = 'TRUE',
                ['Me.Combat'] = 'FALSE',
                ['Me.XTarget'] = '0',
                ['Me.XTarget[1].ID'] = '0',
                ['Target.X'] = '10',
                ['Target.Y'] = '0',
                ['Target.Z'] = '0',
            }
            anchor(r, enabled)
            r.campMovement = 'nav'
            r.campStickOwned = true
            r:set({}, 'UseFellowship', 0)
            local wait = r.wait
            r.wait = function(self, ms, predicate)
                if ms == 500 then
                    mock.time = mock.time + 500
                    mock.values['Me.Hovering'] = 'FALSE'
                else
                    return wait(self, ms, predicate)
                end
            end
            local before = #mock.commands
            r:call('deathsub')
            eq(r:get({}, 'ReturnToCamp'), enabled, cls .. ' resurrection preserves camp preference')
            eq(r:get({}, 'AutoCampX'), 0, cls .. ' resurrection preserves anchor')
            assert(
                issued(before, '/nav stop') and issued(before, '/stick off'),
                cls .. ' death stops owned movement'
            )
            eq(Camp.canPursue(r, TLO.Target), true, cls .. ' same-zone return can resume')
            mock.values['Zone.ID'] = '102'
            eq(
                Camp.canPursue(r, TLO.Target),
                enabled == 0,
                cls .. ' old-zone anchor cannot permit pursuit'
            )
        end
    end

    for _, targetX in ipairs({ 60, 80 }) do
        mock.values = {}
        local r = setup('war')
        mock.values = {
            ['Zone.ID'] = '101',
            ['Me.X'] = '20',
            ['Me.Y'] = '0',
            ['Me.Z'] = '0',
            ['Me.PctHPs'] = '100',
            ['Me.PctEndurance'] = '100',
            ['Me.Standing'] = 'TRUE',
            ['Me.XTarget'] = '1',
            ['Me.XTargetSlots'] = '13',
            ['Me.XTarget[1].ID'] = '99',
            ['Me.XTarget[1].Type'] = 'NPC',
            ['Me.XTarget[1].PctHPs'] = '50',
            ['Me.XTarget[1].Distance'] = tostring(targetX - 20),
            ['Me.XTarget[1].PctAggro'] = '100',
            ['Spawn[id 99].Type'] = 'NPC',
            ['Spawn[id 99].TargetOfTarget.ID'] = '1',
            ['Me.ID'] = '1',
            ['Target.ID'] = '99',
            ['Target.Type'] = 'NPC',
            ['Target.X'] = tostring(targetX),
            ['Target.Y'] = '0',
            ['Target.Z'] = '0',
            ['Target.LineOfSight'] = 'TRUE',
            ['Target.MaxRangeTo'] = '20',
            ['Me.Combat'] = 'TRUE',
            ['Stick.Status'] = 'ON',
            ['Stick.Active'] = 'TRUE',
        }
        anchor(r, 1)
        r:set({}, 'UseMelee', 1)
        r:set({}, 'AutoAssistAt', 100)
        local defenseChecks = 0
        r.funcs.checkaggro = function()
            defenseChecks = defenseChecks + 1
        end
        r.funcs.sitcheck = function() end
        local before = #mock.commands
        War.tick(r)
        eq(
            issued(before, '/stick off'),
            targetX > 60,
            'warrior uses configured radius without pursuit margin'
        )
        eq(issued(before, '/squelch /attack off'), targetX > 60, 'warrior stops out-of-camp attack')
        eq(defenseChecks, 1, 'ordinary defense remains available at the boundary')
    end

    -- Holding the kill target at the boundary must not abandon an add on a peer.
    mock.values = {}
    local threat = setup('war')
    anchor(threat, 1)
    threat:set({}, 'UseMelee', 1)
    threat:set({}, 'AutoAssistAt', 100)
    threat.funcs.checkaggro = function() end
    threat.funcs.sitcheck = function() end
    mock.values = {
        ['Zone.ID'] = '101',
        ['Me.ID'] = '1',
        ['Me.X'] = '0',
        ['Me.Y'] = '0',
        ['Me.Z'] = '0',
        ['Me.PctHPs'] = '100',
        ['Me.Combat'] = 'TRUE',
        ['Me.Standing'] = 'TRUE',
        ['Me.XTarget'] = '2',
        ['Me.XTargetSlots'] = '13',
        ['Me.XTarget[1].ID'] = '99',
        ['Me.XTarget[1].Type'] = 'NPC',
        ['Me.XTarget[1].PctHPs'] = '50',
        ['Me.XTarget[1].Distance'] = '80',
        ['Me.XTarget[1].PctAggro'] = '100',
        ['Me.XTarget[2].ID'] = '100',
        ['Me.XTarget[2].Type'] = 'NPC',
        ['Me.XTarget[2].PctHPs'] = '90',
        ['Me.XTarget[2].Distance'] = '30',
        ['Me.XTarget[2].PctAggro'] = '0',
        ['Target.ID'] = '99',
        ['Target.X'] = '80',
        ['Target.Y'] = '0',
        ['Target.Z'] = '0',
        ['Target.LineOfSight'] = 'TRUE',
        ['Target.MaxRangeTo'] = '20',
        ['Stick.Status'] = 'ON',
        ['Stick.Active'] = 'TRUE',
        ['Spawn[id 99].Type'] = 'NPC',
        ['Spawn[id 99].X'] = '80',
        ['Spawn[id 99].Y'] = '0',
        ['Spawn[id 99].Z'] = '0',
        ['Spawn[id 99].TargetOfTarget.ID'] = '1',
        ['Spawn[id 100].Type'] = 'NPC',
        ['Spawn[id 100].TargetOfTarget.ID'] = '2',
        ['Me.AltAbility[Ageless Enmity].ID'] = '10392',
        ['Me.AltAbility[Ageless Enmity].Spell.Range'] = '100',
        ['Me.AltAbilityReady[Ageless Enmity]'] = 'TRUE',
    }
    threat:set({}, 'AutoAssistAt', 40)
    mock.values['Me.AltAbilityReady[Area Taunt]'] = 'TRUE'
    local mitigateGuard, safeAreaGuard = War.mitigate, War.safeAreaAggro
    local defensiveCalls, requested = 0, {}
    War.mitigate = function()
        defensiveCalls = defensiveCalls + 1
        return false
    end
    War.safeAreaAggro = function()
        return true
    end
    local aa = threat.funcs.aanow
    threat.funcs.aanow = function(_, id)
        requested[#requested + 1] = id
    end
    threat.funcs.checkaggro = require('automacros.war').checkaggro
    local before = #mock.commands
    War.tick(threat)
    eq(#requested, 0, 'boundary does not bypass assist HP for area threat')
    assert(defensiveCalls > 0, 'defense remains active above assist HP')
    assert(not issued(before, '/squelch /target id 100'), 'add threat honors assist HP')
    War.mitigate, War.safeAreaAggro = mitigateGuard, safeAreaGuard
    threat.funcs.aanow = aa
    threat.funcs.checkaggro = function() end
    threat:set({}, 'AutoAssistAt', 100)
    before = #mock.commands
    War.tick(threat)
    assert(
        issued(before, '/squelch /target id 100'),
        'retarget endangered peer add without chasing kill target'
    )
    mock.values['Target.ID'] = '100'
    mock.values['Target.X'] = '30'
    mock.values['Target.Distance3D'] = '30'
    mock.values['Me.Combat'] = 'FALSE'
    mock.values['Stick.Status'] = 'OFF'
    mock.values['Stick.Active'] = 'FALSE'
    mock.time = mock.time + 300
    before = #mock.commands
    War.tick(threat)
    assert(
        issued(before, '/squelch /alt act 10392'),
        'ranged add threat remains available with melee held'
    )
    assert(
        not issued(before, '/squelch /attack on'),
        'add threat does not restart out-of-camp melee'
    )

    -- A hard-fight defensive action must not postpone releasing an old stick.
    mock.values = {}
    local hard = setup('war')
    anchor(hard, 1)
    mock.values = {
        ['Zone.ID'] = '101',
        ['Me.ID'] = '1',
        ['Me.X'] = '0',
        ['Me.Y'] = '0',
        ['Me.Z'] = '0',
        ['Me.PctHPs'] = '100',
        ['Me.Combat'] = 'TRUE',
        ['Me.Standing'] = 'TRUE',
        ['Me.XTarget'] = '1',
        ['Me.XTargetSlots'] = '13',
        ['Me.XTarget[1].ID'] = '99',
        ['Me.XTarget[1].Type'] = 'NPC',
        ['Me.XTarget[1].Named'] = 'TRUE',
        ['Me.XTarget[1].PctHPs'] = '50',
        ['Me.XTarget[1].Distance'] = '80',
        ['Target.ID'] = '99',
        ['Target.X'] = '80',
        ['Target.Y'] = '0',
        ['Target.Z'] = '0',
        ['Stick.Status'] = 'ON',
        ['Stick.Active'] = 'TRUE',
    }
    local mitigate = War.mitigate
    War.mitigate = function()
        return true
    end
    local before = #mock.commands
    War.tick(hard)
    War.mitigate = mitigate
    assert(issued(before, '/stick off'), 'leash release precedes hard-fight defense')

    mock.values = {}
    local bard = setup('brd')
    anchor(bard, 1)
    mock.values = {
        ['Zone.ID'] = '101',
        ['Me.X'] = '0',
        ['Me.Y'] = '0',
        ['Me.Z'] = '0',
        ['Me.Combat'] = 'TRUE',
        ['Stick.Status'] = 'ON',
        ['Stick.Active'] = 'TRUE',
        ['Spawn[id 99].Type'] = 'NPC',
        ['Spawn[id 99].PctHPs'] = '50',
        ['Spawn[id 99].X'] = '80',
        ['Spawn[id 99].Y'] = '0',
        ['Spawn[id 99].Z'] = '0',
        ['Spawn[id 99].Distance3D'] = '80',
    }
    bard.bardFocus = 99
    local Coord = require('automacros.coordination')
    local remote = Coord.remote
    Coord.remote = function()
        return 99
    end
    before = #mock.commands
    Bard.updateFocus(bard)
    Coord.remote = remote
    assert(issued(before, '/stick off'), 'bard leash release precedes control and song scheduling')

    for _, enabled in ipairs({ 0, 1 }) do
        mock.values = {}
        local leap = setup('war')
        anchor(leap, enabled)
        mock.values = {
            ['Me.PctHPs'] = '100',
            ['Me.Endurance'] = '1000',
            ['Target.Distance'] = '40',
            ['Me.Combat'] = 'TRUE',
            ['Target.LineOfSight'] = 'TRUE',
            ['Me.AltAbilityReady[Battle Leap]'] = 'TRUE',
        }
        local requested = {}
        leap.funcs.aanow = function(_, id)
            requested[#requested + 1] = id
        end
        leap:call('checkaggro')
        eq(
            table.concat(requested, ','),
            enabled == 0 and '611' or '',
            'Battle Leap cannot bypass anchored combat movement'
        )
    end

    mock.values = {}
    local displaced = setup('war')
    anchor(displaced, 1)
    displaced:set({}, 'AutoCampRadius', 30)
    mock.values = {
        ['Zone.ID'] = '101',
        ['Me.X'] = '0',
        ['Me.Y'] = '35',
        ['Me.Z'] = '0',
        ['Me.Standing'] = 'TRUE',
        ['Target.ID'] = '99',
        ['Spawn[id 99].X'] = '0',
        ['Spawn[id 99].Y'] = '45',
    }
    eq(
        War.returnToCamp(displaced, 99),
        true,
        '31-40 unit displacement returns inside a 30-unit camp'
    )
    War.stopCampReturn(displaced)
    mock.values['Me.Y'] = '29'
    mock.values['Me.Z'] = '9'
    eq(War.returnToCamp(displaced, 99), true, 'slope recovery uses the same 3D boundary as pursuit')
    War.stopCampReturn(displaced)

    for _, sample in ipairs({
        { 0, 60, 1, true },
        { 0, 61, 1, false },
        { 61, 0, 1, false },
        {
            0,
            120,
            0,
            true,
        },
    }) do
        mock.values = {}
        local r = setup('brd')
        mock.values = {
            ['Zone.ID'] = '101',
            ['Me.X'] = tostring(sample[1]),
            ['Me.Y'] = '0',
            ['Me.Z'] = '0',
            ['Target.ID'] = '99',
            ['Target.X'] = tostring(sample[2]),
            ['Target.Y'] = '0',
            ['Target.Z'] = '0',
            ['Target.MaxRangeTo'] = '20',
            ['Me.Combat'] = 'TRUE',
            ['Stick.Status'] = 'ON',
            ['Stick.Active'] = 'TRUE',
        }
        anchor(r, sample[3])
        r:set({}, 'UseMelee', 1)
        local before = #mock.commands
        Bard.engageFocus(r, { id = 99, dist = 20, hp = 50 })
        eq(issued(before, '/stick off'), not sample[4], 'bard enforces both anchored positions')
        eq(
            issued(before, '/squelch /attack off'),
            not sample[4],
            'bard releases attack beyond saved camp'
        )
    end
    mock.values, mock.time, mock.class = saved, time, class
    print('PASS same-zone resurrection camp retention and anchored warrior/bard pursuit')
end

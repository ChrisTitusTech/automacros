return function(setup, mock, eq)
    local Decision = require('automacros.decision')
    local Melee = require('automacros.cleric_melee')
    local Tank = require('automacros.tank')
    local saved, time = mock.values, mock.time
    mock.values = {}
    local r = setup('clr')
    Decision.begin(r)
    eq(Melee.inCombat(r), false, 'idle scan')
    local misses = r.performance.misses
    eq(Melee.inCombat(r), false, 'false results are reused')
    eq(r.performance.misses, misses, 'repeated scan avoids another traversal')
    assert(r.performance.hits > 0, 'reuse is measured')

    mock.values['Me.CombatState'] = 'COMBAT'
    r:command({}, '/stand')
    eq(Melee.inCombat(r), true, 'command discards old combat snapshot')
    mock.values['Me.CombatState'] = 'ACTIVE'
    r:wait(0)
    eq(Melee.inCombat(r), false, 'even a zero-length wait discards snapshot')
    mock.values['Me.CombatState'] = 'COMBAT'
    mock.time = mock.time + 1
    eq(Melee.inCombat(r), true, 'frame-clock change forces fresh data')
    mock.values['Me.CombatState'] = 'ACTIVE'
    Decision.begin(r)
    eq(Melee.inCombat(r), false, 'new pass cannot reuse prior pass data')

    mock.values['Me.CombatState'] = 'COMBAT'
    mock.values['Spawn[id 123].PctHPs'] = '100'
    r:set({}, 'tankid', 123)
    eq(Tank.healingLock(r), false, 'healthy tank is unlocked')
    mock.values['Spawn[id 123].PctHPs'] = '30'
    r:set({}, 'healpoint', 80)
    eq(Tank.healingLock(r), true, 'setting changes invalidate healing safety data')
    mock.values['Spawn[id 123].PctHPs'] = '100'
    r:command({}, '/doevents')
    eq(Tank.healingLock(r), false, 'event processing reacquires health')

    local scans = 0
    local function yieldingScan()
        scans = scans + 1
        mock.time = mock.time + 1
        return true
    end
    Decision.read(r, 'yielding', yieldingScan)
    Decision.read(r, 'yielding', yieldingScan)
    eq(scans, 2, 'a scan spanning a frame cannot populate the cache')
    r.decisionCache = nil
    Melee.inCombat(r)
    eq(r.decisionCache, nil, 'standalone calls do not retain snapshots')

    mock.values = {
        ['Me.XTarget[1].ID'] = '99',
        ['Me.XTarget'] = '1',
        ['Me.XTargetSlots'] = '1',
        ['Spawn[id 123].PctHPs'] = '60',
    }
    r.tankWaitNext = 0
    Tank.monitorWait(r, false)
    eq(r.tankWaitNext - mock.time, 100, 'tank pressure samples at 100ms')
    mock.values['Spawn[id 123].PctHPs'] = '100'
    mock.time = r.tankWaitNext
    Tank.monitorWait(r, false)
    eq(r.tankWaitNext - mock.time, 200, 'stable tank retains 200ms cadence')
    mock.values['Me.XTarget[1].Named'] = 'TRUE'
    mock.time = r.tankWaitNext
    Tank.monitorWait(r, false)
    eq(r.tankWaitNext - mock.time, 100, 'hard encounters use faster sampling')

    r.contained = true
    r.funcs.classmainloop = function()
        error('test failure containment')
    end
    r:call('classmainloop')
    eq(r.decisionCache, nil, 'contained errors still release decision scope')
    mock.values, mock.time = saved, time
    print('PASS scalar scan reuse, command/wait/frame invalidation and adaptive tank monitoring')
end

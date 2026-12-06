return function(setup, mock, eq)
    local saved = mock.values
    mock.values = {
        ['Me.PctHPs'] = '35',
        ['Me.CurrentHPs'] = '3500',
        ['Me.X'] = '300',
        ['Me.Y'] = '200',
        ['Me.Z'] = '5',
        ['Me.XTarget'] = '1',
        ['Me.XTargetSlots'] = '13',
        ['Me.XTarget[9].ID'] = '900',
        ['Spawn[id 900].ID'] = '900',
        ['Spawn[id 900].Type'] = 'NPC',
        ['Spawn[id 900].Targetable'] = 'TRUE',
        ['Zone.ID'] = '101',
        ['Me.Casting.ID'] = '999',
        ['Me.Combat'] = 'TRUE',
        ['Stick.Active'] = 'TRUE',
        ['Navigation.Active'] = 'TRUE',
        ['Navigation.MeshLoaded'] = 'TRUE',
        ['Navigation.PathExists[loc 200.000 100.000 5.000]'] = 'TRUE',
        ['Me.AbilityReady[Feign Death]'] = 'TRUE',
    }
    local r = setup('mnk')
    local Monk = require('automacros.mnk')
    r:set({}, 'ReturnToCamp', 1)
    r:set({}, 'AutoCampRadius', 30)
    for _, phase in ipairs({ 'outbound', 'awaitAggro', 'reacquire' }) do
        r.monk = {
            phase = phase,
            camp = { x = 100, y = 200, z = 5, zone = 101 },
            navOwned = true,
            navStarted = mock.time,
            attackOwned = true,
            stickOwned = true,
            sideDest = { x = 350, y = 200, z = 5 },
            pullLevitation = { deadline = mock.time + 7000 },
        }
        local before = #mock.commands
        Monk.classmainloop(r)
        eq(r.monk.phase, 'returning', phase .. ' retreats before survival/ability processing')
        eq(r.monk.waitMobId, 900, 'retain actual sparse-slot XTarget')
        eq(r.monk.sideDest, nil, 'cancel sideways pull movement')
        eq(r.monk.pullLevitation, nil, 'cancel pending preparation')
        eq(mock.commands[before + 1], '/stopcast', 'interrupt cast rather than await activation')
        eq(mock.commands[before + 2], '/nav stop', 'cancel outbound route')
        eq(mock.commands[before + 3], '/squelch /attack off', 'release owned attack')
        eq(mock.commands[before + 4], '/stick off', 'release owned stick')
        eq(
            mock.commands[before + 5],
            '/nav loc 200.000 100.000 5.000 distance=8',
            'start home path in same pulse despite stale active nav'
        )
        eq(#mock.commands, before + 5, 'no tag, feign or offensive ability before movement')
    end
    -- A count update can precede both the slot ID and spawn details.
    mock.values['Me.XTarget[9].ID'] = '0'
    mock.values['Me.Casting.ID'] = '0'
    r.monk =
        { phase = 'awaitAggro', camp = { x = 100, y = 200, z = 5, zone = 101 }, navOwned = true }
    local before = #mock.commands
    Monk.classmainloop(r)
    eq(r.monk.phase, 'returning', 'raw XTarget population starts retreat before metadata')
    eq(
        mock.commands[#mock.commands],
        '/nav loc 200.000 100.000 5.000 distance=8',
        'unresolved XTarget still starts home movement'
    )
    eq(#mock.commands, before + 2, 'only stop approach and navigate home')
    local count = #mock.commands
    eq(Monk.retreatOnPullXTarget(r, r.monk, {}), false, 'ongoing return is not restarted')
    eq(#mock.commands, count, 'no repeated path replacement while returning')
    mock.values = saved
    print('PASS immediate XTarget retreat precedes casts, feign and abilities in every pull phase')
end

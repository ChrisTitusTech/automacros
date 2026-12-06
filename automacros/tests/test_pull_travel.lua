return function(setup, mock, eq)
    local saved = mock.values
    mock.values = {
        ['Me.X'] = '0',
        ['Me.Y'] = '0',
        ['Me.Z'] = '5',
        ['Navigation.MeshLoaded'] = 'TRUE',
        ['Navigation.PathExists[loc 0.000 0.000 5.000]'] = 'TRUE',
    }
    local r = setup('mnk')
    local Monk = require('automacros.mnk')
    r:set({}, 'ReturnToCamp', 1)
    r:set({}, 'AutoCampRadius', 30)
    for _, case in ipairs({ { 250, 100, 100, 100 }, { 500, 200, 200, 150 } }) do
        local radius, a, b, c = unpack(case)
        r:set({}, 'PullRadius', radius)
        local s = {
            phase = 'outbound',
            camp = { x = 0, y = 0, z = 5, zone = 101 },
            tripTravelDistance = 0,
            tripTravelPos = { x = 0, y = 0, z = 5 },
            navOwned = true,
        }
        mock.values['Navigation.Active'] = 'TRUE'
        mock.values['Me.X'], mock.values['Me.Y'] = tostring(a), '0'
        eq(Monk.guardPullTravel(r, s), false, 'first leg stays within budget')
        mock.values['Me.Y'] = tostring(b)
        eq(Monk.guardPullTravel(r, s), false, 'sideways movement counts toward budget')
        eq(s.tripTravelDistance, a + b, 'count both zigzag legs')
        -- Changing target within a trip must not replenish distance.
        s.pullId = 901
        mock.values['Me.X'] = tostring(a - c)
        local before = #mock.commands
        eq(Monk.guardPullTravel(r, s), true, 'turn home at radius plus 50 total movement')
        eq(s.tripTravelDistance, radius + 50, 'count backtracking despite smaller camp distance')
        eq(s.phase, 'returning', 'budget exhaustion starts return')
        eq(mock.commands[before + 1], '/nav stop', 'stop approach immediately')
        eq(
            mock.commands[before + 2],
            '/nav loc 0.000 0.000 5.000 distance=8',
            'start camp route in same pulse'
        )
        mock.values['Me.X'], mock.values['Me.Y'] = '0', '0'
        eq(Monk.guardPullTravel(r, s), false, 'homeward movement does not restart retreat')
        eq(s.tripTravelDistance, radius + 50, 'do not count the return leg')
    end
    r:dispatch('pullradius', '1000')
    eq(r:get({}, 'PullRadius'), 1000, 'command accepts maximum')
    r:dispatch('pullradius', '1001')
    eq(r:get({}, 'PullRadius'), 1000, 'command rejects above maximum')
    r.gui = require('automacros.gui').new(r, 'mnk')
    r.gui:apply('PullRadius', 1001)
    eq(r:get({}, 'PullRadius'), 1000, 'GUI rejects above maximum')
    mock.ini['General/PullRadius'] = '10000'
    r:call('classvarsetup')
    eq(r:get({}, 'PullRadius'), 1000, 'clamp oversized persisted radius')
    eq(mock.ini['General/PullRadius'], '1000', 'persist corrected radius')
    mock.values = saved
    print('PASS monk total outbound travel budget, zigzags, retargeting and 1000-unit radius cap')
end

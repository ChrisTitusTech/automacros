return function(_, mock, eq)
    local mq = require('mq')
    local R = require('automacros.runtime')
    local Shared = require('automacros.shared')
    local Travel = require('automacros.travel')
    local Obs = require('automacros.observer')
    local saved, time, class = mock.values, mock.time, mock.class
    local function runtime()
        local r = R.new(Shared, {}, 'Test')
        r.log = function() end
        return r
    end
    local function issued(since, command)
        for i = since + 1, #mock.commands do
            if mock.commands[i] == command then
                return true
            end
        end
        return false
    end

    for _, exists in ipairs({ false, true }) do
        mock.values = {
            ['Target.ID'] = '123',
            ['Me.Standing'] = 'TRUE',
            ['Spawn[id 501].ID'] = exists and '501' or '0',
        }
        local r = runtime()
        local before = #mock.commands
        eq(r:call('aanow', 7689, 501), 'CAST_NOTARGET', 'failed AA target acquisition aborts')
        assert(not issued(before, '/squelch /alt act 7689'), 'never spend AA on old target')
    end
    mock.values = { ['Target.ID'] = '501', ['Me.Standing'] = 'TRUE', ['Spawn[id 501].ID'] = '501' }
    local r = runtime()
    local before = #mock.commands
    r:call('aanow', 7689, 501)
    assert(issued(before, '/squelch /alt act 7689'), 'confirmed requested target allows AA')

    mock.values = { ['Me.Hovering'] = 'TRUE' }
    r = runtime()
    r:enqueue('@command', 'stop')
    local started = mock.time
    local ok, err = pcall(r.call, r, 'deathsub')
    assert(not ok and tostring(err):find('Mock exit', 1, true), 'stop exits while awaiting rez')
    eq(r.running, false, 'death wait processes queued stop')
    assert(mock.time - started < 500, 'stop does not wait for resurrection')

    for _, owner in ipairs({ false, true }) do
        mock.values = { ['Stick.Active'] = 'TRUE' }
        r = runtime()
        r.campStickOwned = owner
        before = #mock.commands
        pcall(r.stop, r)
        eq(issued(before, '/stick off'), owner, 'stop releases only owned stick movement')
        if owner then
            eq(r.campStickOwned, false, 'ownership cleared before exit')
        end
    end

    local ensure, read = Obs.ensure, Obs.read
    Obs.ensure = function() end
    Obs.read = function()
        return { 'autolua-travel-undead', '2', '101', '0', 'TRUE', '1' }
    end
    for _, missing in ipairs({ 'self', 'peer', 'none' }) do
        mock.values = {
            ['Me.Class.ShortName'] = 'CLR',
            ['Me.Standing'] = 'TRUE',
            ['Me.PctHPs'] = '100',
            ['Zone.ID'] = '101',
            ['Me.Invis'] = 'TRUE',
            ['Me.Invis[2]'] = missing == 'self' and 'FALSE' or 'TRUE',
            ['Group.Members'] = '1',
            ['Group.Member[1].ID'] = '2',
            ['Group.Member[1].Name'] = 'Peer',
            ['Group.Member[1].PctHPs'] = '100',
            ['Spawn[id 2].Invis'] = 'TRUE',
            ['Spawn[id 2].Invis[2]'] = missing == 'peer' and 'FALSE' or 'TRUE',
            ['Me.AltAbility[Group Perfected Invisibility to Undead].ID'] = '1234',
            ['Me.AltAbilityReady[Group Perfected Invisibility to Undead]'] = 'TRUE',
        }
        r = runtime()
        r.travel = { phase = 'active', leader = 'Test', zone = 101, buffAt = 0 }
        before = #mock.commands
        Travel.tick(r)
        eq(
            issued(before, '/squelch /alt act 1234'),
            missing ~= 'none',
            'ordinary invis does not mask missing undead invis: ' .. missing
        )
    end
    Obs.ensure, Obs.read = ensure, read
    mock.values, mock.time, mock.class = saved, time, class
    print(
        'PASS AA target confirmation, responsive death controls, owned movement cleanup and undead invisibility'
    )
end

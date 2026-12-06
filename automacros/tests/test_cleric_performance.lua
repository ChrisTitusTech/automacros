return function(setup, mock, eq)
    local Bus = require('automacros.transport')
    local savedValues, savedTime, requestBuff = mock.values, mock.time, Bus.requestBuff
    mock.values = {}
    local r = setup('clr')
    mock.values = {
        ['Group'] = '5',
        ['Group.Members'] = '5',
        ['Target.ID'] = '999',
        ['Target.BuffsPopulated'] = 'FALSE',
    }
    for i = 0, 5 do
        mock.values['Group.Member[' .. i .. '].ID'] = tostring(100 + i)
        mock.values['Group.Member[' .. i .. '].Distance'] = '20'
    end
    r.groupBuffScan = nil
    r:set({}, 'groupbufftimer', 0)
    local targets, passes = 0, 0
    repeat
        local before, time = #mock.commands, mock.time
        r:call('buffgroup')
        eq(mock.time, time, 'buff scan never delays healing')
        local issued = 0
        for i = before + 1, #mock.commands do
            if mock.commands[i]:match('^/target id ') then
                issued = issued + 1
            end
        end
        assert(issued <= 1, 'at most one recipient targeted per pass')
        targets, passes = targets + issued, passes + 1
        mock.time = mock.time + 50
        assert(passes < 150, 'stalled buff scan must finish')
    until not r.groupBuffScan
    eq(targets, 6, 'all six recipients inspected despite timeouts')
    assert(r:get({}, 'groupbufftimer') > 0, 'completed scan is paced')

    r:set({}, 'groupbufftimer', 0)
    r:set({}, 'GroupBuff', 'Test Buff')
    r:set({}, 'GroupBuffRecast', 0)
    mock.values['Spell[Test Buff].StacksTarget'] = 'TRUE'
    r:call('buffgroup')
    mock.values['Target.ID'] = '100'
    mock.values['Target.BuffsPopulated'] = 'TRUE'
    r:call('buffgroup')
    eq(r:get({}, 'GroupBuffRecast'), 1, 'missing buff queued after data arrives')
    eq(r.groupBuffTarget, 100, 'correct recipient retained')
    eq(r.groupBuffScan, nil, 'found buff completes scan')

    r:set({}, 'groupbufftimer', 0)
    r:call('buffgroup')
    mock.values['Target.ID'] = '100'
    mock.values['Target.BuffsPopulated'] = 'FALSE'
    r:call('buffgroup')
    mock.values['Target.ID'] = '999'
    r:call('buffgroup')
    eq(r.groupBuffScan.index, 1, 'manual retarget skips old recipient')
    mock.values['Me.CombatState'] = 'COMBAT'
    mock.values['Me.PctHPs'] = '30'
    r:call('buffgroup')
    eq(r.groupBuffScan, nil, 'urgent healing cancels upkeep scan')

    mock.values = {
        ['Group'] = '1',
        ['Window[MMGW_ManageWnd].Child[MMGW_SuspendButton].Enabled'] = 'TRUE',
        ['Mercenary.State'] = 'DEAD',
    }
    local time, before = mock.time, #mock.commands
    for _ = 1, 100 do
        r:call('extraheal')
    end
    eq(mock.time, time, 'mercenary recovery never waits')
    local notifications = 0
    for i = before + 1, #mock.commands do
        if mock.commands[i]:find('/notify MMGW_ManageWnd', 1, true) then
            notifications = notifications + 1
        end
    end
    eq(notifications, 1, 'stalled mercenary recovery is throttled')
    mock.time = mock.time + 5000
    r:call('extraheal')
    eq(r.mercenaryRetryAt, mock.time + 5000, 'mercenary retry resumes after backoff')

    mock.values = {
        ['Me.XTarget[1].ID'] = '99',
        ['Me.XTarget'] = '1',
        ['Spawn[id 123].ID'] = '123',
        ['Spawn[id 123].PctHPs'] = '100',
        ['Me.SpellReady[Promised]'] = 'TRUE',
        ['Zone.ID'] = '1',
    }
    r:set({}, 'tankid', 123)
    r:set({}, 'tankname', 'Tank')
    r:set({}, 'promheal', 'Promised')
    r:set({}, 'PromisedTimer', 0)
    local replies, requests, casts = {}, 0, 0
    Bus.requestBuff = function(_, _, _, callback)
        requests = requests + 1
        replies[#replies + 1] = callback
        return true
    end
    r.funcs.spellqueue = function()
        casts = casts + 1
        return 'CAST_SUCCESS'
    end
    time = mock.time
    for _ = 1, 100 do
        r:call('promisedheal')
    end
    eq(mock.time, time, 'peer request never blocks main loop')
    eq(requests, 1, 'pending peer query is not duplicated')
    eq(casts, 0, 'pending response is not interpreted as absent buff')
    mock.values['Spawn[id 123].PctHPs'] = '30'
    replies[1]('NULL')
    r:call('promisedheal')
    eq(casts, 0, 'critical tank healing takes precedence over reply')
    mock.values['Spawn[id 123].PctHPs'] = '100'
    r:call('promisedheal')
    eq(casts, 1, 'confirmed missing buff applied after health recovers')
    eq(r:get({}, 'PromisedTimer'), 250, 'successful cast keeps authoritative cooldown')

    r:set({}, 'PromisedTimer', 0)
    r:call('promisedheal')
    mock.time = mock.time + 1001
    r:call('promisedheal')
    eq(casts, 2, 'timeout permits existing cache fallback')
    replies[2]('90000')
    eq(r.buffQuery, nil, 'late reply cannot revive expired query')

    local _, done = r:queryBuffAsync('OldTank', 'Promised', 1000)
    eq(done, false, 'new query pending')
    r:queryBuffAsync('NewTank', 'Promised', 1000)
    replies[3]('90000')
    eq(r.buffQuery.value, nil, 'old tank reply cannot update new tank query')
    mock.values['Zone.ID'] = '2'
    r:queryBuffAsync('NewTank', 'Promised', 1000)
    replies[4]('90000')
    eq(r.buffQuery.value, nil, 'old zone reply cannot update current query')
    replies[5]('5000')
    local value, ready = r:queryBuffAsync('NewTank', 'Promised', 1000)
    eq(value, '5000', 'current response consumed')
    eq(ready, true, 'current response ready')
    Bus.requestBuff = requestBuff

    -- Preserve group-heal priority, worst-member selection and optional pets.
    mock.values = {
        ['Group'] = '2',
        ['Target.ID'] = '999',
        ['Me.SpellReady[Group Remedy]'] = 'TRUE',
        ['Spawn[id 103].PctHPs'] = '20',
        ['Spawn[id 103].Distance'] = '10',
    }
    for i = 0, 2 do
        local key = 'Group.Member[' .. i .. ']'
        mock.values[key .. '.ID'] = tostring(100 + i)
        mock.values[key .. '.Name'] = 'Friend' .. i
        mock.values[key .. '.PctHPs'] = i == 0 and '100' or tostring(70 - i * 10)
        mock.values[key .. '.Distance'] = '10'
        mock.values['Group.Member[Friend' .. i .. '].PctHPs'] = mock.values[key .. '.PctHPs']
        mock.values['Group.Member[Friend' .. i .. '].Distance'] = '10'
    end
    mock.values['Group.Member[1].Pet.ID'] = '103'
    mock.values['Group.Member[1].Pet.PctHPs'] = '20'
    mock.values['Group.Member[1].Pet.Distance'] = '10'
    r:set({}, 'groupfastheal', 'Group Remedy')
    r:set({}, 'grouphealpoint', 75)
    r:set({}, 'pethealpoint', 0)
    local selected
    r.funcs.spellqueue = function(_, spell)
        selected = spell
    end
    r.funcs.healqueue = function(_, id)
        selected = tonumber(id)
    end
    r:call('healgroup')
    eq(selected, 'Group Remedy', 'multiple injured members get group healing')
    mock.values['Me.SpellReady[Group Remedy]'] = 'FALSE'
    r:call('healgroup')
    eq(selected, 102, 'lowest health living member selected ahead of disabled pet healing')
    mock.values['Group.Member[2].Hovering'] = 'TRUE'
    r:call('healgroup')
    eq(selected, 101, 'dead member excluded')
    for i = 0, 2 do
        mock.values['Group.Member[' .. i .. '].PctHPs'] = '100'
    end
    r:set({}, 'pethealpoint', 50)
    r:call('healgroup')
    eq(selected, 103, 'enabled pet healing still selects injured pet')
    -- An AA inside the scan yields; later member reads must be reacquired.
    r:set({}, 'qmtarget', 101)
    mock.values['Group.Member[1].PctMana'] = '30'
    mock.values['Me.AltAbilityReady[Quiet Miracle]'] = 'TRUE'
    r.funcs.aanow = function()
        mock.time = mock.time + 100
    end
    r:call('healgroup')

    -- Repeated full class passes use the real policies, with stable idle data.
    mock.values = {}
    local idle = setup('clr')
    for _ = 1, 1000 do
        local time = mock.time
        idle:call('classmainloop')
        eq(mock.time, time, 'idle decision pass has no blocking upkeep waits')
        mock.time = mock.time + 50
    end
    mock.values, mock.time = savedValues, savedTime
    print(
        'PASS cleric nonblocking upkeep, paced retries, late reply isolation and 1000 idle passes'
    )
end

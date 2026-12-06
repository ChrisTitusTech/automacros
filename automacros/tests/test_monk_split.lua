return function(setup, mock, eq)
    local mq = require('mq')
    local Monk = require('automacros.mnk')
    local TLO = require('automacros.tlo').TLO
    local savedValues, savedScan = mock.values, mq.getFilteredSpawns
    local savedSpawn = TLO.Spawn
    TLO.Spawn = function(query)
        local native = savedSpawn(query)
        return setmetatable({}, {
            __index = function(_, key)
                assert(key ~= 'Mezzed', 'Spawn has no Mezzed member; use the confirmed Target')
                return native[key]
            end,
        })
    end
    local function set(k, v)
        mock.values[k] = tostring(v)
    end
    local function seen(n, command)
        for i = n + 1, #mock.commands do
            if mock.commands[i] == command then
                return true
            end
        end
        return false
    end
    local function prepare()
        mock.values = {
            ['Me.ID'] = '1',
            ['Me.Level'] = '119',
            ['Me.PctHPs'] = '100',
            ['Me.CurrentHPs'] = '10000',
            ['Me.PctEndurance'] = '100',
            ['Me.Standing'] = 'TRUE',
            ['Me.State'] = 'STAND',
            ['Me.X'] = '100',
            ['Me.Y'] = '200',
            ['Me.Z'] = '5',
            ['Zone.ID'] = '101',
            ['Me.XTarget'] = '0',
            ['Me.XTargetSlots'] = '13',
            ['Group.Members'] = '0',
            ['SpawnCount[pc nogroup notid 1 radius 1000]'] = '0',
            ['Navigation.MeshLoaded'] = 'TRUE',
            ['Navigation.Active'] = 'FALSE',
            ['Me.AltAbility[Moving Mountains].ID'] = '797',
            ['Me.AltAbility[Moving Mountains].Spell.MyRange'] = '200',
            ['Me.AltAbilityReady[Moving Mountains]'] = 'TRUE',
            ['Me.AltAbility[Imitate Death].ID'] = '420',
            ['Me.AltAbilityReady[Imitate Death]'] = 'TRUE',
            ['Me.AltAbility[Distant Strike].ID'] = '376',
            ['Me.AltAbilityReady[Distant Strike]'] = 'TRUE',
            ['Me.AltAbility[Distant Strike].Spell.MyRange'] = '300',
            ['Me.AltAbility[Distant Strike].Spell.ID'] = '1234',
            ['Target.ID'] = '900',
            ['Spawn[id 900].ID'] = '900',
            ['Spawn[id 900].Type'] = 'NPC',
            ['Spawn[id 900].Targetable'] = 'TRUE',
            ['Spawn[id 900].CleanName'] = 'a crowded kobold',
            ['Spawn[id 900].Class.ID'] = '1',
            ['Spawn[id 900].PctHPs'] = '100',
            ['Spawn[id 900].X'] = '250',
            ['Spawn[id 900].Y'] = '200',
            ['Spawn[id 900].Z'] = '5',
            ['Spawn[id 900].Distance3D'] = '150',
            ['Spawn[id 900].LineOfSight'] = 'TRUE',
            ['SpawnCount[npc loc 250.000 200.000 5.000 radius 45 zradius 25]'] = '3',
        }
        mq.getFilteredSpawns = function(predicate)
            local sp = {
                ID = function()
                    return 900
                end,
                Type = function()
                    return 'NPC'
                end,
                X = function()
                    return tonumber(TLO.Spawn('id 900').X())
                end,
                Y = function()
                    return 200
                end,
            }
            return predicate(sp) and { sp } or {}
        end
        local r = setup('mnk')
        r:set({}, 'AutoPull', 1)
        r:set({}, 'ReturnToCamp', 1)
        local s = r.monk
        s.camp = { x = 100, y = 200, z = 5, zone = 101 }
        s.pullId, s.pullName = 900, 'a crowded kobold'
        s.deadline, s.tripDeadline = mock.time + 45000, mock.time + 120000
        s.phase = 'outbound'
        return r, s
    end
    local function tick(r, elapsed)
        mock.time = mock.time + (elapsed or 100)
        Monk.classmainloop(r)
    end
    local function triggerFade(r)
        local count, id, hate =
            mock.values['Me.XTarget'],
            mock.values['Me.XTarget[9].ID'],
            mock.values['Me.XTarget[9].PctAggro']
        set('Spawn[id 900].X', 240)
        set('Spawn[id 900].Distance3D', 140)
        set('Me.XTarget', 1)
        set('Me.XTarget[9].ID', 900)
        tick(r)
        assert(r.monk.feign, 'movement and matching XTarget request Imitate Death')
        mock.values['Me.XTarget'], mock.values['Me.XTarget[9].ID'], mock.values['Me.XTarget[9].PctAggro'] =
            count, id, hate
    end
    local function down(r)
        if r.monk.splitPending then
            triggerFade(r)
        end
        set('Me.State', 'FEIGN')
        set('Me.Feigning', 'TRUE')
        set('Me.Standing', 'FALSE')
        set('Me.Invis', 'TRUE')
        tick(r)
        eq(r.monk.feign.stage, 'down', 'confirm actual feign pose')
    end
    local function isolate()
        set('Spawn[id 900].X', 110)
        set('Spawn[id 900].Distance3D', 10)
        set('SpawnCount[npc loc 110.000 200.000 5.000 radius 45 zradius 25]', 1)
    end
    local function stand(r)
        set('Me.State', 'STAND')
        set('Me.Feigning', 'FALSE')
        set('Me.Standing', 'TRUE')
        tick(r)
        set('Me.Invis', 'FALSE')
        tick(r)
    end
    local r, s = prepare()
    eq(Monk.canSplitPull(r, s, 900), true, 'both instant AAs ready in range permit split')
    local before = #mock.commands
    eq(Monk.beginSplitPull(r, s), true, 'begin controlled split')
    eq(mock.commands[before + 1], '/alt act 797', 'yank first')
    eq(#mock.commands, before + 1, 'do not request Imitate Death with the yank')
    eq(s.feign, nil, 'wait for actual pull movement before feigning')
    set('Me.XTarget', 1)
    set('Me.XTarget[9].ID', 900)
    set('Me.XTarget[9].PctAggro', 100)
    tick(r)
    eq(s.feign, nil, 'XTarget alone is insufficient while target is stationary')
    eq(#mock.commands, before + 1, 'stationary XTarget does not trigger FD or normal retreat')
    triggerFade(r)
    eq(
        mock.commands[#mock.commands],
        '/alt act 420',
        'fade after both movement and matching XTarget'
    )
    down(r)
    isolate()
    before = #mock.commands
    tick(r, 1000)
    eq(s.feign.stage, 'down', 'XTarget/hate reset required even with separated target')
    assert(not seen(before, '/stand'), 'do not stand with pack hate')
    set('Me.XTarget', 0)
    set('Me.XTarget[9].ID', 0)
    tick(r)
    eq(s.feign.stage, 'standing', 'stand only after reset and confirmed separation')
    stand(r)
    eq(s.phase, 'outbound', 'resume tagging same separated NPC')
    eq(s.feign, nil, 'complete owned split feign recovery')
    before = #mock.commands
    tick(r)
    assert(seen(before, '/alt act 376'), 'Distant Strike retags separated mob')
    eq(s.phase, 'awaitAggro', 'confirm retag normally')
    set('Me.XTarget', 1)
    set('Me.XTarget[9].ID', 900)
    tick(r)
    eq(s.phase, 'returning', 'retag aggro triggers immediate normal return')

    r, s = prepare()
    set('Me.AltAbilityReady[Imitate Death]', 'FALSE')
    eq(Monk.canSplitPull(r, s, 900), false, 'never yank without ready escape')
    set('Me.AltAbilityReady[Imitate Death]', 'TRUE')
    s.pullImmune['a crowded kobold'] = true
    eq(Monk.canSplitPull(r, s, 900), false, 'known pull immunity prevents split')
    s.pullImmune['a crowded kobold'] = nil
    set('Spawn[id 900].Distance3D', 201)
    eq(Monk.canSplitPull(r, s, 900), false, 'do not approach distant packs for split')
    set('Spawn[id 900].Distance3D', 150)
    set('Target.Mezzed.SpellID', 55)
    eq(Monk.canSplitPull(r, s, 900), false, 'never yank a mezzed target')
    set('Target.Mezzed.SpellID', 0)
    set('Target.Mezzed.SpellID', 55)
    set('Target.ID', 901)
    eq(
        Monk.canSplitPull(r, s, 900),
        true,
        'another target mez does not exclude unselected candidate'
    )
    local count = #mock.commands
    eq(Monk.beginSplitPull(r, s), true, 'select candidate before checking its own mez')
    eq(mock.commands[count + 1], '/squelch /target id 900', 'request candidate target first')
    eq(#mock.commands, count + 1, 'never yank before target confirmation')
    set('Target.ID', 900)
    eq(Monk.beginSplitPull(r, s), false, 'confirmed mezzed target prevents yank')
    set('Target.Mezzed.SpellID', 0)
    local nativeTarget = TLO.Target
    TLO.Target = setmetatable({}, {
        __index = function(_, key)
            if key == 'Mezzed' then
                return nil
            end
            return nativeTarget[key]
        end,
    })
    eq(Monk.canSplitPull(r, s, 900), true, 'missing target mez buff is handled safely')
    TLO.Target = nativeTarget
    r:set({}, 'MonkAutoFD', 0)
    eq(Monk.canSplitPull(r, s, 900), false, 'respect emergency feign disable')

    r, s = prepare()
    Monk.beginSplitPull(r, s)
    down(r)
    before = #mock.commands
    tick(r, 1000)
    eq(s.feign.stage, 'down', 'no retag if Moving Mountains did not separate target')
    assert(not seen(before, '/stand'), 'wait for actual displacement')
    tick(r, 10000)
    eq(s.feign.split, nil, 'bounded separation failure cancels split')
    stand(r)
    eq(s.phase, 'returning', 'failed split uses safe recovery')
    assert(not seen(before, '/alt act 376'), 'never retag failed split')
    assert(s.splitRetry[900] > mock.time, 'failed target split retry paced')

    r, s = prepare()
    Monk.beginSplitPull(r, s)
    triggerFade(r)
    before = #mock.commands
    tick(r, 1100)
    eq(s.feign, nil, 'unconfirmed Imitate Death does not claim successful escape')
    eq(s.phase, 'returning', 'failed escape returns instead of retagging moved target')
    tick(r)
    eq(s.phase, 'idle', 'finish safe return when already at camp')
    assert(not seen(before, '/alt act 376'), 'no Distant Strike into unsplit pack')

    r, s = prepare()
    s.phase = 'idle'
    tick(r, 2000)
    eq(s.pullId, 900, 'crowded candidate eligible when split prerequisites are met')
    before = #mock.commands
    tick(r)
    assert(
        seen(before, '/alt act 797') and not seen(before, '/alt act 420'),
        'normal pull loop starts Moving Mountains then waits for movement and XTarget'
    )
    r, s = prepare()
    s.phase = 'idle'
    set('Spawn[id 901].ID', 901)
    set('Spawn[id 901].Type', 'NPC')
    set('Spawn[id 901].Targetable', 'TRUE')
    set('Spawn[id 901].CleanName', 'an isolated kobold')
    set('Spawn[id 901].X', 350)
    set('Spawn[id 901].Y', 200)
    set('Spawn[id 901].Z', 5)
    set('Spawn[id 901].Distance3D', 250)
    set('Spawn[id 901].LineOfSight', 'TRUE')
    local scan = mq.getFilteredSpawns
    mq.getFilteredSpawns = function(predicate)
        local result = scan(predicate)
        local extra = {
            ID = function()
                return 901
            end,
            Type = function()
                return 'NPC'
            end,
            X = function()
                return 350
            end,
            Y = function()
                return 200
            end,
        }
        if predicate(extra) then
            result[#result + 1] = extra
        end
        return result
    end
    tick(r, 2000)
    eq(s.pullId, 901, 'prefer an isolated normal pull over splitting a closer pack')

    r, s = prepare()
    Monk.beginSplitPull(r, s)
    set('Me.XTarget', 1)
    set('Me.XTarget[9].ID', 900)
    set('Me.XTarget[9].PctAggro', 100)
    down(r)
    set('Me.PctHPs', 70)
    before = #mock.commands
    tick(r)
    eq(s.feign.stage, 'escapeStand', 'damage while feigned invokes existing emergency escape')
    eq(s.feign.split, nil, 'unsafe failed feign can never resume split retag')
    assert(not seen(before, '/alt act 376'), 'no tag while split escape is failing')

    r, s = prepare()
    Monk.beginSplitPull(r, s)
    set('Spawn[id 900].X', 240)
    set('Spawn[id 900].Distance3D', 140)
    before = #mock.commands
    tick(r)
    eq(s.feign, nil, 'movement alone is insufficient without the target on XTarget')
    assert(not seen(before, '/alt act 420'), 'no early fade on movement alone')
    tick(r, 3100)
    eq(s.splitPending, nil, 'bound the movement/XTarget wait')
    eq(s.phase, 'returning', 'missing confirmation aborts toward camp')
    assert(not seen(before, '/alt act 420'), 'timeout does not blindly fade')

    r, s = prepare()
    Monk.beginSplitPull(r, s)
    set('Spawn[id 900].X', 240)
    set('Spawn[id 900].Distance3D', 140)
    set('Spawn[id 901].ID', 901)
    set('Spawn[id 901].Type', 'NPC')
    set('Spawn[id 901].Targetable', 'TRUE')
    set('Me.XTarget', 1)
    set('Me.XTarget[9].ID', 901)
    before = #mock.commands
    tick(r)
    eq(s.phase, 'returning', 'unrelated aggro aborts deliberate split wait')
    assert(
        not seen(before, '/alt act 420'),
        'another mob on XTarget never confirms the split target'
    )

    TLO.Spawn = savedSpawn
    mock.values, mq.getFilteredSpawns = savedValues, savedScan
    print(
        'PASS controlled Moving Mountains / Imitate Death split, separation, hate reset, retag and failures'
    )
end

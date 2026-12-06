return function(setup, mock, eq)
    local saved = mock.values
    mock.values = {}
    local r = setup('clr')
    mock.values = {
        ['Me.CurrentMana'] = '50000',
        ['Me.PctMana'] = '100',
        ['Me.PctAggro'] = '0',
        ['Me.XTarget[1].ID'] = '500',
        ['Me.XTarget[1].Name'] = 'Enemy',
        ['Me.XTarget[1].PctHPs'] = '70',
        ['Spawn[NPC los Enemy].Distance'] = '20',
        ['Spawn[id 123].ID'] = '123',
        ['Spawn[id 123].PctHPs'] = '70',
        ['Me.XTarget[2].Type'] = 'PC',
        ['Me.XTarget[2].ID'] = '123',
        ['Me.XTarget[2].Name'] = 'Friend',
        ['Me.XTarget[2].PctHPs'] = '70',
        ['Me.XTarget[Friend].PctHPs'] = '70',
        ['Target.ID'] = '123',
        ['Me.SpellReady[Direct Remedy]'] = 'TRUE',
        ['Spell[Direct Remedy].Mana'] = '100',
    }
    r:set({}, 'healpoint', 80)
    r:set({}, 'grouphealpoint', 75)
    r:set({}, 'remedyheal1', 'Direct Remedy')
    r:set({}, 'nukeheal1', 'Damage Heal One')
    r:set({}, 'nukeheal2', 'Damage Heal Two')
    -- Exercise each damage/heal branch in both selectors, including its
    -- enabled behavior so a missing precondition cannot hide a regression.
    local casts = {}
    r.funcs.spellqueue = function(_, spell, id)
        casts[#casts + 1] = { spell = spell, id = tonumber(id) }
        return 'CAST_SUCCESS'
    end
    r.funcs.autocastmemorized = function(_, spell)
        casts[#casts + 1] = { spell = spell, id = tonumber(mock.values['Target.ID']) }
        return 'CAST_SUCCESS'
    end
    for _, selector in ipairs({ 'healqueue', 'healxt' }) do
        for _, damage in ipairs({ 'Damage Heal One', 'Damage Heal Two' }) do
            mock.values['Me.SpellReady[Damage Heal One]'] = 'FALSE'
            mock.values['Me.SpellReady[Damage Heal Two]'] = 'FALSE'
            mock.values['Me.SpellReady[' .. damage .. ']'] = 'TRUE'
            for _, mode in ipairs({ 0, 1 }) do
                r:set({}, 'UseMelee', mode)
                local before = #mock.commands
                casts = {}
                r:call(selector, 123)
                eq(#casts, 1, selector .. ' requests one heal')
                eq(casts[1].spell, mode == 0 and 'Direct Remedy' or damage, selector .. ' spell')
                eq(casts[1].id, mode == 0 and 123 or 500, selector .. ' recipient')
                if mode == 0 then
                    for i = before + 1, #mock.commands do
                        assert(
                            not mock.commands[i]:find('/target id 500', 1, true),
                            'no NPC retarget'
                        )
                    end
                end
            end
        end
    end
    mock.values = saved
    print('PASS cleric group and XTarget healing keep friendly targets with melee disabled')
end

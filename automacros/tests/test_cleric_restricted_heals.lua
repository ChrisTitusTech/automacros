return function(setup, mock, eq)
    local Cast = require('automacros.cast')
    local Tank = require('automacros.tank')
    local saved, time = mock.values, mock.time
    mock.values = {}
    local r = setup('clr')
    mock.values = {
        ['Me.ID'] = '101',
        ['Me.PctHPs'] = '100',
        ['Me.CurrentMana'] = '50000',
        ['Me.XTarget'] = '2',
        ['Me.XTarget[1].ID'] = '500',
        ['Me.XTarget[2].ID'] = '123',
        ['Me.XTarget[2].Name'] = 'Friend',
        ['Me.XTarget[2].Type'] = 'PC',
        ['Spawn[id 123].ID'] = '123',
        ['Spawn[id 123].Distance'] = '10',
        ['Target.ID'] = '123',
        ['Me.Gem[Direct Remedy]'] = '2',
        ['Me.SpellReady[Direct Remedy]'] = 'TRUE',
        ['Me.Gem[Eighteenth Rejuvenation Rk. II]'] = '3',
        ['Me.SpellReady[Eighteenth Rejuvenation Rk. II]'] = 'TRUE',
    }
    for _, entry in ipairs(require('automacros.ability_catalog_data').clr.patchheal2) do
        for _, rank in ipairs({ '', ' Rk. II', ' Rk. III' }) do
            local spell = entry[1] .. rank
            for _, hp in ipairs({ 0, 1, 24, 25, 34, 35, 45, 46, 80, 100 }) do
                mock.values['Spawn[id 123].PctHPs'] = tostring(hp)
                eq(Cast.eligible(spell, 123), hp > 0 and hp <= 45, spell .. ' HP=' .. hp)
            end
            mock.values['Spawn[id 123].PctHPs'] = nil
            eq(Cast.eligible(spell, 123), false, spell .. ' unknown health')
        end
    end
    local patch = 'Eighteenth Rejuvenation Rk. II'
    eq(Cast.eligible(patch, 0), false, 'restricted heal needs recipient')
    eq(Cast.eligible(patch, 101), false, 'healthy self cannot receive restricted heal')
    mock.values['Me.PctHPs'] = '25'
    eq(Cast.eligible(patch, 101), true, 'self uses current HP')
    mock.values['Me.PctHPs'] = '100'
    eq(Cast.eligible('Direct Remedy', 123), true, 'ordinary heal has no HP restriction')
    r:set({}, 'patchheal', patch)
    r:set({}, 'patchheal2', patch)
    r:set({}, 'patchhealpoint', 100)
    r:set({}, 'patchheal2point', 100)
    r:set({}, 'healpoint', 80)
    r:set({}, 'grouphealpoint', 80)
    r:set({}, 'remedyheal1', 'Direct Remedy')
    r:set({}, 'tankid', 123)
    local casts = {}
    r.funcs.spellqueue = function(_, spell)
        casts[#casts + 1] = spell
        return 'CAST_SUCCESS'
    end
    r.funcs.autocastmemorized = r.funcs.spellqueue
    for _, selector in ipairs({ 'healqueue', 'healxt', 'locked' }) do
        for _, hp in ipairs({ 34, 45, 46, 70 }) do
            mock.values['Spawn[id 123].PctHPs'] = tostring(hp)
            mock.values['Me.XTarget[2].PctHPs'] = tostring(hp)
            mock.values['Me.XTarget[Friend].PctHPs'] = tostring(hp)
            casts = {}
            if selector == 'locked' then
                Tank.lockedHeal(r)
            else
                r:call(selector, 123)
            end
            eq(#casts, 1, selector .. ' selects one heal')
            eq(casts[1], hp <= 45 and patch or 'Direct Remedy', selector .. ' HP=' .. hp)
        end
    end
    -- Recheck after movement waits: another healer may lift the target above 45%.
    mock.values['Spawn[id 123].PctHPs'] = '45'
    mock.values['Me.Class.ShortName'] = 'CLR'
    mock.values['AdvPath.Following'] = 'TRUE'
    local castCommands = 0
    r.command = function(_, _, line)
        if line == '/afollow pause' then
            mock.values['Spawn[id 123].PctHPs'] = '46'
        elseif line:find('/cast', 1, true) then
            castCommands = castCommands + 1
        end
    end
    eq(Cast.cast(r, patch), 'CAST_NOTREADY', 'heal became ineligible during movement pause')
    eq(castCommands, 0, 'no cast command above HP limit')
    mock.values, mock.time = saved, time
    print('PASS cleric Eleventh-Hour eligibility and fallback')
end

return function(setup, mock, eq)
    local Auras = require('automacros.cleric_auras')
    local Buffs = require('automacros.buffs')
    local saved, time = mock.values, mock.time
    mock.values = {}
    local r = setup('clr')
    local absorb, hp = 'Aura of the Persistent', 'Bastion of Divinity'
    mock.values = {
        ['Me.ID'] = '1',
        ['Me.CurrentMana'] = '10000',
        ['Me.AltAbility[Spirit Mastery].ID'] = '1',
        ['Me.Aura[1].Name'] = 'Reverent Aura',
        ['Me.Aura[2].Name'] = 'Aura of Divinity Rk. II',
        ['Me.Book[' .. absorb .. ']'] = '1',
        ['Me.Book[' .. hp .. ']'] = '2',
        ['Spell[' .. absorb .. '].Stacks'] = 'TRUE',
        ['Spell[' .. hp .. '].Stacks'] = 'TRUE',
    }
    r:set({}, 'aurabuff1', absorb)
    r:set({}, 'aurabuff2', hp)
    local casts, removals = {}, {}
    r.funcs.buffqueue = function(_, spell)
        casts[#casts + 1] = spell
        return 'CAST_SUCCESS'
    end
    r.command = function(_, _, line)
        removals[#removals + 1] = line
    end
    eq(Buffs.needed(absorb, 1), false, 'ordinary Stacks=true cannot bypass full aura slots')
    Auras.maintain(r)
    eq(removals[1], '/removeaura Reverent Aura', 'upgrade only matching older aura')
    eq(#casts, 0, 'wait for removal confirmation')
    -- Failed removals are bounded too, independently of the other family.
    r:set({}, 'aurabuff2', 'NULL')
    mock.time = mock.time + 3001
    Auras.maintain(r)
    eq(#removals, 1, 'no removal loop if game retains old aura')
    mock.values['Me.Aura[1].Name'] = nil
    eq(Buffs.needed(absorb, 1), true, 'free slot permits aura creation')
    Auras.maintain(r)
    eq(casts[1], absorb, 'cast upgrade after old aura disappears')
    mock.time = mock.time + 3001
    Auras.maintain(r)
    eq(#casts, 1, 'success without aura creation cannot spam every buff scan')
    mock.time = mock.time + 60000
    Auras.maintain(r)
    eq(#casts, 2, 'missing aura can retry after backoff')
    mock.values['Me.Aura[1].Name'] = 'Persistent Aura'
    eq(Buffs.needed(absorb, 1), false, 'display-name alias confirms aura despite absent buff')
    mock.time = mock.time + 60000
    Auras.maintain(r)
    eq(#casts, 2, 'active aura is never recast')
    eq(
        Buffs.needed(absorb .. ' Rk. II', 1),
        false,
        'rankless alias does not cause replacement loop'
    )
    eq(Buffs.needed('Aura of the Reverent', 1), false, 'never downgrade stronger active aura')
    mock.values['Me.Aura[1].Name'] = 'Unrelated Aura'
    r.clericAuraNext = nil
    Auras.maintain(r)
    eq(#removals, 1, 'full slots never evict unrelated auras')
    eq(#casts, 2, 'full slots never request a doomed cast')
    mock.values['Me.Aura[2].Name'] = nil
    mock.values['Me.AltAbility[Spirit Mastery].ID'] = nil
    eq(Buffs.needed(absorb, 1), false, 'without Spirit Mastery one occupied slot is full')
    mock.values['Me.Aura[1].Name'] = nil
    eq(Buffs.needed(absorb, 1), true, 'single-aura cleric may fill its empty slot')
    eq(Buffs.needed(absorb, 2), false, 'aura is self only')
    mock.values['Me.Aura[1].Name'] = 'Aura of Divinity Rk. III'
    eq(Buffs.needed('Aura of Divinity Rk. II', 1), false, 'higher rank satisfies same tier')
    mock.values['Me.Aura[1].Name'] = 'Aura of Divinity Rk. II'
    eq(Buffs.needed('Aura of Divinity Rk. II', 1), false, 'exact rank satisfies same tier')
    mock.values, mock.time = saved, time
    print('PASS cleric aura slots, upgrades, aliases and bounded retries')
end

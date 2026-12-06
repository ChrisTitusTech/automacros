return function(setup, mock, eq)
    local saved = mock.values
    mock.values = { ['Me.Standing'] = 'TRUE' }
    local r = setup('mnk')
    local Monk = require('automacros.mnk')
    local s, start = {}, #mock.commands
    eq(Monk.pullLevitationReady(r, s, mock.time), true, 'optional clicky missing permits pull')
    mock.values['FindItem[=Ball of Fluffy Cotton].ID'] = '1234'
    mock.values['Me.ItemReady[Ball of Fluffy Cotton]'] = 'TRUE'
    mock.values['FindItem[=Ball of Fluffy Cotton].CastTime.Raw'] = '5000'
    eq(Monk.pullLevitationReady(r, s, mock.time), true, 'unknown stacking does not click')
    mock.values['Spell[Nimbus of the Cloudwalker].Stacks'] = 'FALSE'
    eq(Monk.pullLevitationReady(r, s, mock.time), true, 'conflicting buff prevents click')
    mock.values['Spell[Nimbus of the Cloudwalker].Stacks'] = 'TRUE'
    mock.values['Me.SPA[57]'] = '1'
    eq(
        Monk.pullLevitationReady(r, s, mock.time),
        true,
        'any levitation effect avoids redundant click'
    )
    mock.values['Me.SPA[57]'] = '0'
    mock.values['Me.Levitating'] = 'TRUE'
    eq(Monk.pullLevitationReady(r, s, mock.time), true, 'physical levitation also avoids click')
    mock.values['Me.Levitating'] = 'FALSE'
    mock.values['Me.Buff[=Nimbus of the Cloudwalker].ID'] = '21638'
    eq(Monk.pullLevitationReady(r, s, mock.time), true, 'existing Nimbus avoids click')
    mock.values['Me.Buff[=Nimbus of the Cloudwalker].ID'] = '0'
    eq(#mock.commands, start, 'all skip paths leave item unused')
    mock.values['Me.ItemReady[Ball of Fluffy Cotton]'] = 'FALSE'
    eq(Monk.pullLevitationReady(r, s, mock.time), false, 'wait for carried item cooldown')
    eq(#mock.commands, start, 'do not use unavailable item')
    mock.values['Me.ItemReady[Ball of Fluffy Cotton]'] = 'TRUE'
    eq(Monk.pullLevitationReady(r, s, mock.time), false, 'click requires effect confirmation')
    eq(mock.commands[#mock.commands], '/useitem "Ball of Fluffy Cotton"', 'use exact carried item')
    eq(Monk.pullLevitationReady(r, s, mock.time + 1000), false, 'allow five-second cast to finish')
    eq(#mock.commands, start + 1, 'no repeated click during cast')
    mock.values['Me.ItemReady[Ball of Fluffy Cotton]'] = 'FALSE'
    eq(
        Monk.pullLevitationReady(r, s, mock.time + 7000),
        false,
        'cooldown alone is not proof of levitation'
    )
    mock.values['Me.ItemReady[Ball of Fluffy Cotton]'] = 'TRUE'
    eq(Monk.pullLevitationReady(r, s, mock.time + 8000), false, 'pace retry after failed landing')
    eq(#mock.commands, start + 1, 'no spam on failure')
    eq(
        Monk.pullLevitationReady(r, s, mock.time + 17000),
        false,
        'retry failed click after ten seconds'
    )
    eq(#mock.commands, start + 2, 'one retry issued')
    mock.values['Me.SPA[57]'] = '1'
    eq(Monk.pullLevitationReady(r, s, mock.time + 18000), true, 'levitation confirms success')
    eq(s.pullLevitation, nil, 'clear pending click after actual effect')
    mock.values = saved
    print(
        'PASS monk optional cotton levitation, stacking, existing effects and failed-click retries'
    )
end

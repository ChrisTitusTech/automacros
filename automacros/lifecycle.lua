-- Shared startup and pulse order for the bard, cleric and warrior.
-- The monk owns a separate loop because pulling controls its movement lifecycle.
local tlo = require('automacros.tlo')
local TLO, num, on, text = tlo.TLO, tlo.num, tlo.on, tlo.text
local M = {}

function M.main(r, ...)
    local frame = r:frame({}, ...)
    r:command(frame, '/doevents flush')
    r:call('autoversioncheck', '9')
    r:call('varsetup')
    r:call('classvarsetup')
    r:call('aliassetup')
    if r.funcs.classaliassetup then
        r:call('classaliassetup')
    end
    r:call('setupspells')
    if on(TLO.Cursor.ID()) then
        r:command(frame, '/autoinventory')
    end

    while r.running do
        if on(TLO.Me.Zoning()) then
            r:call('zoning')
        end
        if num(r:read(frame, 'changetoini')) == 1 then
            r:call('inichanges')
        end
        if on(TLO.Cursor.ID()) then
            r:call('bagmodrods')
        end
        r:command(frame, '/doevents')
        r:call('classmainloop')
        if on(TLO.Me.Hovering()) then
            r:call('deathsub')
        end
        if
            on(TLO.Spawn(text(r:read(frame, 'followtoonname'))).ID())
            and not on(TLO.MoveTo.Moving())
        then
            r:call('followtoon')
        end
        if not on(TLO.Me.XTarget(1).ID()) then
            r:call('autocampcheck')
        end
        r:pace()
    end
end

return M

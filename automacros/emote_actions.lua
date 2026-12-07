-- Trusted action implementations. Each invocation gets its own scalar state.
local tlo = require('automacros.tlo')
local TLO = tlo.TLO
local M = {}

function M.stopMovement(s)
    if tlo.on(TLO.Navigation.Active()) then
        s:command('/nav stop')
    end
    if tlo.on(TLO.MoveTo.Moving()) then
        s:command('/moveto off')
    end
    if tlo.on(TLO.AdvPath.Following()) then
        s:command('/afollow off')
    end
    if tlo.on(TLO.Stick.Active()) then
        s:command('/stick off')
    end
end

M.duck = {
    tick = function(r, s)
        if tlo.on(TLO.Me.Combat()) then
            s:command('/attack off')
        end
        if tlo.on(TLO.Me.AutoFire()) then
            s:command('/autofire off')
        end
        if tlo.on(TLO.Me.Casting.ID()) then
            s:command('/stopcast')
        end
        if tlo.on(TLO.Twist.Twisting()) then
            s:command('/twist off')
        end
        M.stopMovement(s)
        if not tlo.on(TLO.Me.Ducking()) then
            s:command('/keypress DUCK')
        elseif not s.duckConfirmed then
            s.duckConfirmed = true
            r:log('Mission emote duck confirmed id=' .. s.id)
        end
    end,
    finish = function(r, s, reason)
        if
            (reason == 'success' or reason == 'cancelled' or reason == 'manual release')
            and tlo.on(TLO.Me.Ducking())
        then
            s:command('/stand')
        end
    end,
}

return M

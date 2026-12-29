-- FMG Things in the Dark: MIMIC RISK TEST, M.A.D. on the screen (RM-25; owner, 2026-12-27). TEST CODE, remove before an upload.
-- Within 10 tiles of your Mimic the screen is M.A.D.: faint at first, and the closer it gets the narrower, darker and more
-- blurred the view, with a heartbeat in it and a shaking picture. Killing it or driving it off ends it. What is outside the clear circle
-- stays visible as a strong blur, or nobody would see it come (owner, 2026-12-27).
-- Vision: vanilla's search mode overlay, a clear circle with a blurred, dark rest. Shake: the camera is moved after the game has placed it
-- and before it draws (the game sets it anew every frame, so nothing adds up). Aim: the aiming delay is kept high.
if isServer() then return end
require "ISUI/ISUIElement"

local T = FMGThingsInTheDark
local P = T.MimicProbe
P.MAD = { FAR = 10, CLOSE = 2, LEAST = 0.15, RISE = 700, FADE = 2500, SHAKE = 9, DELAY = 40 }      -- tiles, share, ms from none to full and back, pixels, aiming

-- How M.A.D. you are with it d tiles away (nil = no Mimic after you), 0 to 1. Only within 10 tiles (owner, 2026-12-27, test HA5).
function P.madAt(d)
    local M = P.MAD
    if d == nil or d > M.FAR then return 0 end
    local near = math.max(0, math.min(1, (M.FAR - d) / (M.FAR - M.CLOSE)))
    return M.LEAST + (1 - M.LEAST) * near
end

-- The heart: two thumps, u = 0 to 1 through one beat.
function P.madBeat(u)
    local first, second = math.max(0, 1 - u / 0.2), math.max(0, 1 - math.abs(u - 0.32) / 0.13)
    return math.min(1, first * first + 0.6 * second)
end

-- What the screen shows at strength s and heartbeat b.
function P.madLook(s, b)
    local function mix(from, to) return from + (to - from) * s end
    return { radius = mix(15, 7.5) * (1 - 0.08 * s * b), soft = mix(7, 4.5), blur = math.min(1, mix(0.6, 1) + 0.15 * s * b), desat = mix(0.15, 0.6),
        dark = mix(0.05, 0.42) + 0.1 * s * b, inside = 0.35 * s * s * b, shake = P.MAD.SHAKE * s * s * (0.35 + 0.65 * b), edge = s * (0.15 + 0.5 * b), bpm = mix(55, 140) }
end

local level, phase, lastMs, on, byHand, view, look, toldAt = 0, 0, 0, false, false, nil, nil, 0

local Edge = ISUIElement:derive("FMGTitDMimicMad")
function Edge:render()                       -- blood-dark edges that swell with the heart
    if look == nil then return end
    local w, h = getCore():getScreenWidth(), getCore():getScreenHeight()
    local n, deep = 16, h * (0.10 + 0.16 * level)
    local step = deep / n
    for i = 0, n - 1 do
        local a = look.edge * (1 - i / n) * (1 - i / n) * 0.5
        self:drawRect(0, i * step, w, step, a, 0.22, 0, 0)
        self:drawRect(0, h - (i + 1) * step, w, step, a, 0.22, 0, 0)
        self:drawRect(i * step, 0, step, h, a, 0.22, 0, 0)
        self:drawRect(w - (i + 1) * step, 0, step, h, a, 0.22, 0, 0)
    end
end

local function off(me)
    local sm = getSearchMode()
    sm:setOverrideSearchManager(0, false)
    sm:setEnabled(0, false)
    if me then me:setAimingDelay(0) end
    if view then view:removeFromUIManager() end
    view, look, on, level = nil, nil, false, 0
    P.toServer("mad", { on = false })
    P.log("M.A.D. off")
end

local function shake(px)
    if px < 0.5 or IsoCamera == nil then return end
    local z = getCore():getZoom(0)
    IsoCamera.setOffX(IsoCamera.getOffX() - IsoCamera.getRightClickOffX() + (ZombRandFloat(-1, 1)) * px * z)
    IsoCamera.setOffY(IsoCamera.getOffY() - IsoCamera.getRightClickOffY() + (ZombRandFloat(-1, 1)) * px * z)
end

function P.madTick(now)
    local ms = math.max(0, math.min(200, now - lastMs))
    lastMs = now
    local me = getSpecificPlayer(0)
    if me == nil or me:isDead() then if on then off(me) end return end
    local want = P.madAt(P.nearMimic())
    if byHand then want = math.max(want, 0.6) end
    if level < want then level = math.min(want, level + ms / P.MAD.RISE) else level = math.max(want, level - ms / P.MAD.FADE) end
    if level <= 0 then if on then off(me) end return end
    if not on then
        on = true
        view = ISUIElement.new(Edge, 0, 0, 1, 1)         -- one pixel, so it never takes a click; it draws outside itself
        view:initialise() view:addToUIManager() view:backMost()
        P.log(string.format("M.A.D. on, it is %.1f tiles away", P.nearMimic() or -1))
        toldAt = 0
    end
    if now - toldAt > 1000 then toldAt = now P.toServer("mad", { on = true }) end       -- full panic as long as it lasts (owner, 2026-12-27)
    look = P.madLook(level, P.madBeat(phase))
    phase = (phase + ms * look.bpm / 60000) % 1
    look = P.madLook(level, P.madBeat(phase))
    local sm = getSearchMode()
    if not sm:isOverrideSearchManager(0) then sm:setOverrideSearchManager(0, true) end
    sm:getRadius(0):setTargets(look.radius, look.radius)
    sm:getGradientWidth(0):setTargets(look.soft, look.soft)
    sm:getBlur(0):setTargets(look.blur, look.blur)
    sm:getDesat(0):setTargets(look.desat, look.desat)
    sm:getDarkness(0):setTargets(look.dark, look.dark)
    if not sm:isEnabled(0) then sm:setEnabled(0, true) end
    shake(look.shake)
    local slow = P.MAD.DELAY * level
    if me:isAiming() and me:getAimingDelay() < slow then me:setAimingDelay(slow) end
end

function P.madMenu(menu) menu:addOption(byHand and "M.A.D. off (MP10)" or "M.A.D. on (MP10)", nil, function() byHand = not byHand end) end
function P.madLevel() return level, look end

local failed = nil
Events.OnTick.Add(function()
    local ok, err = pcall(P.madTick, T.now())
    if not ok and err ~= failed then
        failed = err
        P.log("error: " .. tostring(err))
    end
end)

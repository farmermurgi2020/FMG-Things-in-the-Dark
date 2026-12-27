-- FMG Things in the Dark: MIMIC RISK TEST, the smoke that hides each change of body (owner, 2026-12-27: thicker, the moment itself must
-- not show). TEST CODE, remove before an upload.
-- Drawn by every game over the Mimic from two of the game's own pictures: soft dark discs that cover, smoke wisps that move on top.
if isServer() then return end
require "ISUI/ISUIElement"

local T = FMGThingsInTheDark
local P = T.MimicProbe
local RISE, HOLD, FADE = 550, 550, 900           -- ms before the change, thick after it, thinning out
local DISCS, WISPS, TURN = 48, 18, 2.39996       -- TURN: spreads them evenly over the cloud
local clouds, view = {}, nil

-- How thick it is, 0 to 1, t ms after the change (before it: negative).
function P.smokeAt(t)
    if t < -RISE or t > HOLD + FADE then return 0 end
    if t < -120 then return (t + RISE) / (RISE - 120) end
    if t <= HOLD then return 1 end
    return 1 - (t - HOLD) / FADE
end

-- inMs = how long until the body changes.
function P.smoke(x, y, z, inMs)
    clouds[#clouds + 1] = { x = x, y = y, z = z, at = T.now() + inMs, begun = T.now() }
    P.log("thick smoke, the change in " .. inMs .. " ms")
end

local View = ISUIElement:derive("FMGTitDMimicSmoke")
function View:render()
    local now, disc = T.now(), getTexture("media/textures/NewShadow.png")
    local zoom = getCore():getZoom(0)
    for _, c in ipairs(clouds) do
        local t = now - c.at
        local thick = P.smokeAt(t)
        if thick > 0 then
            local tile = 128 / zoom              -- one tile across, in pixels
            local cx, cy = isoToScreenX(0, c.x, c.y, c.z), isoToScreenY(0, c.x, c.y, c.z)
            local age = math.max(0, t + RISE) / 1000
            local open = 0.55 + 0.45 * math.min(1, age / 0.4)
            for i = 0, DISCS - 1 do
                local r = math.sqrt((i + 0.5) / DISCS)
                local x, y = math.cos(i * TURN) * r * 0.68 * open, 0.55 + math.sin(i * TURN) * r * 0.85 + 0.12 * age
                local size = (0.65 + 0.25 * ((i * 7) % 5) / 4) * (0.6 + 0.4 * thick)
                local a = math.min(1, thick * 1.35 - 0.35 * ((i * 3) % 7) / 6)
                if a > 0 and disc then self:drawTextureScaled(disc, cx + (x - size / 2) * tile, cy - (y + size / 2) * tile, size * tile, size * tile, a, 1, 1, 1) end
            end
            for i = 0, WISPS - 1 do
                local r = math.sqrt((i + 0.5) / WISPS)
                local x, y = math.cos(i * TURN + 1) * r * 0.65, 0.5 + math.sin(i * TURN + 1) * r * 0.7 + 0.25 * age
                local tex = getTexture("Smoke_03_" .. (i * 4 + math.floor(age * 18)) % 30)
                local size, a = 1 + 0.15 * (i % 3), math.min(1, thick * 1.2 - 0.2 * (i % 3))
                if a > 0 and tex then self:drawTextureScaled(tex, cx + (x - size / 2) * tile, cy - (y + size * 0.75) * tile, size * tile, size * 1.6 * tile, a, 1, 1, 1) end
            end
        end
    end
end

Events.OnTick.Add(function()
    for i = #clouds, 1, -1 do if T.now() - clouds[i].at > HOLD + FADE then table.remove(clouds, i) end end
    if #clouds > 0 and view == nil then
        view = ISUIElement.new(View, 0, 0, 1, 1)         -- one pixel, so it never takes a click; it draws outside itself
        view:initialise()
        view:addToUIManager()
        view:backMost()
    elseif #clouds == 0 and view then
        view:removeFromUIManager()
        view = nil
    end
end)

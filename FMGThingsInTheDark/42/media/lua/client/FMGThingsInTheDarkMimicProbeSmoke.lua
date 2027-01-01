-- FMG Things in the Dark: THE MIMIC, the smoke that hides each change of body (owner, 2026-12-27: thicker, the moment itself must
-- not show).
-- Drawn by every game over the Mimic in the look of its void (owner, 2026-12-27): the same black pool spreads on the ground, the same torn
-- shreds rise from it, soft black discs behind them cover what changes. Pictures: tools/mimic_void.py.
if isServer() then return end
require "ISUI/ISUIElement"

local T = FMGThingsInTheDark
local P = T.MimicProbe
local RISE, HOLD, FADE = 550, 550, 900           -- ms before the change, thick after it, thinning out
P.VOIDS = "media/textures/fmg_titd_mimicprobe_void/"
local DISCS, WISPS, TURN = 48, 34, 2.39996       -- TURN: spreads them evenly over the cloud
local clouds, view = {}, nil

-- How thick it is, 0 to 1, t ms after the change (before it: negative).
function P.smokeAt(t)
    if t < -RISE or t > HOLD + FADE then return 0 end
    if t < -120 then return (t + RISE) / (RISE - 120) end
    if t <= HOLD then return 1 end
    return 1 - (t - HOLD) / FADE
end

-- dim = how solid the whole cloud is at its thickest. Some 8 of its pictures lie over each other everywhere, so each gets only its share: with
-- 40% for every picture the puff was still 98% solid (test HA2, measured 2026-12-28).
function P.shareOf(dim) return dim >= 1 and 1 or 1 - (1 - dim) ^ (1 / 8) end

-- inMs = how long until the body changes. size: 1 = hides a body; the trail of the first visit is smaller. dim: how solid, 1 = nothing shows through.
function P.smoke(x, y, z, inMs, size, dim)
    clouds[#clouds + 1] = { x = x, y = y, z = z, at = T.now() + inMs, begun = T.now(), size = size or 1, dim = P.shareOf(dim or 1) }
    if size == nil then P.log("thick smoke, the change in " .. inMs .. " ms") end
end

local View = ISUIElement:derive("FMGTitDMimicSmoke")
function View:render()
    local now, disc = T.now(), getTexture("media/textures/NewShadow.png")
    local eye = T.View3D          -- where it is on the screen, in the game's own view or in Viewpoint's
    local solid = eye.on()
    for _, c in ipairs(clouds) do
        local t = now - c.at
        local thick = P.smokeAt(t)
        local cx, cy, tile = nil, nil, nil
        if thick > 0 then cx, cy, tile = eye.spot(c.x, c.y, c.z) end
        if cx and solid then thick = thick * eye.clear(c, c.x, c.y, c.z) end
        if cx and thick > 0 then
            tile = tile * c.size                          -- one tile across, in pixels
            local age = math.max(0, t + RISE) / 1000
            local open = 0.55 + 0.45 * math.min(1, age / 0.4)
            local pool = getTexture(P.VOIDS .. "ground_0.png")
            local wide = 3.1 * open * tile
            if solid then eye.flat(self, pool, c.x, c.y, c.z, 0.78 * open * c.size, c.dim * math.min(1, thick * 1.2))
            elseif pool then self:drawTextureScaled(pool, cx - wide / 2, cy - wide / 4, wide, wide / 2, c.dim * math.min(1, thick * 1.2), 1, 1, 1) end
            for i = 0, DISCS - 1 do
                local r = math.sqrt((i + 0.5) / DISCS)
                local x, y = math.cos(i * TURN) * r * 0.68 * open, 0.66 + math.sin(i * TURN) * r * 0.98 + 0.12 * age
                local size = (0.65 + 0.25 * ((i * 7) % 5) / 4) * (0.6 + 0.4 * thick)
                local a = math.min(1, thick * 1.35 - 0.35 * ((i * 3) % 7) / 6)
                if a > 0 and disc then self:drawTextureScaled(disc, cx + (x - size / 2) * tile, cy - (y + size / 2) * tile, size * tile, size * tile, a * c.dim, 1, 1, 1) end
            end
            for i = 0, WISPS - 1 do
                -- each rises, spreads and thins out, then starts again; the last ones only go up
                local u = (age / 1.1 + i * 0.618) % 1
                local r = math.sqrt((i + 0.5) / WISPS)
                local x, y = math.cos(i * TURN + 1) * r * 0.85 * open, math.sin(i * TURN + 1) * r * 0.4 - 0.1 + 0.35 * u + 0.75 * (i % 3) / 2 * (1 - 0.3 * r)
                local tex = getTexture(P.VOIDS .. "shred_" .. i % 8 .. ".png")
                local w, h = (0.6 + 0.35 * u) * tile, (0.9 + 0.9 * u) * tile
                local a = math.min(1, thick * 1.2) * math.min(1, 4 * u, 2.2 * (1 - u))
                if a > 0 and tex then self:drawTextureScaled(tex, cx + x * tile - w / 2, cy - y * tile - h, w, h, a * c.dim, 1, 1, 1) end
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

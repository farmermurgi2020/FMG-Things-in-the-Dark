-- FMG Things in the Dark: MIMIC RISK TEST, the struggle on screen (MP9). TEST CODE, remove before an upload.
-- A broken gravestone with the key to tap, in a ring of 24 pieces of stone. One colour for all of it: yellow at the start, red
-- when you lose, green when you win (owner, 2026-12-26). Pictures: tools/make-mimic-probe-struggle.js.
if isServer() then return end
require "ISUI/ISUIElement"

local P = FMGThingsInTheDark.MimicProbe
local DIR = "media/textures/fmg_titd_mimicprobe_struggle/"
local PIECES, RADIUS = 24, 132
P.STRUGGLE_Y = 0.74                   -- the ring's middle, as a share of the screen height: below the two of you
local LOOSE_X = { 5, -5, 5 }          -- which way each key's broken-off corner jumps when you tap

-- 0 to 100 -> hue: 0 red, 50 yellow, 120 green
function P.struggleHue(meter)
    if meter < P.PIN_START then return 50 * math.max(0, meter - 14) / (P.PIN_START - 14) end
    return 50 + 70 * (meter - P.PIN_START) / (100 - P.PIN_START)
end

local function rgb(hue, sat, light)
    local c = (1 - math.abs(2 * light - 1)) * sat
    local x, low = c * (1 - math.abs((hue / 60) % 2 - 1)), light - c / 2
    if hue < 60 then return c + low, x + low, low end
    if hue < 120 then return x + low, c + low, low end
    return low, c + low, x + low
end

local View = ISUIElement:derive("FMGTitDMimicStruggle")
local view, art = nil, {}
local function picture(size, name)
    local key = size .. "/" .. name
    if art[key] == nil then art[key] = getTexture(DIR .. key .. ".png") or false end
    return art[key] or nil
end

function View:render()
    local pin = P.pinState()
    if pin == nil or pin.step ~= "choke" then return end
    local w, h = getCore():getScreenWidth(), getCore():getScreenHeight()
    local size = h > 1300 and "150" or "100"
    -- 1 : 1 up to 1080 high, 1.5 up to 1600, larger screens stretch it
    local s = h <= 1300 and 1 or h <= 1700 and 1.5 or h / 1080
    local cx, cy = math.floor(w / 2), math.floor(math.min(h * P.STRUGGLE_Y, h - 175 * s))
    local function put(name, x, y, wide, high, a, r, g, b)
        local tex = picture(size, name)
        if tex then self:drawTextureScaled(tex, cx + math.floor(x * s + 0.5), cy + math.floor(y * s + 0.5), math.floor(wide * s + 0.5), math.floor(high * s + 0.5), a, r, g, b) end
    end
    local hue = P.struggleHue(pin.meter)
    local r, g, b = rgb(hue, 0.8, 0.4)
    local lr, lg, lb = rgb(hue, 1, 0.6)
    local edge = picture("100", "edge")
    if edge then self:drawTextureScaled(edge, 0, 0, w, h, 0.75 * (1 - pin.meter / 100), 0.43, 0, 0) end

    put("ring", -165, -165, 330, 330, 1, 1, 1, 1)
    local lit = math.floor(pin.meter / 100 * PIECES)
    local function piece(i, name, a, cr, cg, cb)
        local at = i * 2 * math.pi / PIECES
        put(name .. i, RADIUS * math.sin(at) - 32, -RADIUS * math.cos(at) - 32, 64, 64, a, cr, cg, cb)
    end
    for i = 0, PIECES - 1 do
        if i < lit then piece(i, "fill", 0.5, r, g, b) else piece(i, "fill", 0.72, 0.04, 0.03, 0.03) end
    end
    put("cracks", -165, -165, 330, 330, 1, 1, 1, 1)
    for i = 0, lit - 1 do piece(i, "light", 1, lr, lg, lb) end

    -- the button sinks 9 pixels at each tap and its loose corner jumps
    local tapped = FMGThingsInTheDark.now() - (pin.tapAt or 0) < 80
    local down, key = tapped and 9 or 0, "key" .. (pin.key - 1) .. "_"
    local function layer(name, dx, dy, a, cr, cg, cb) put(key .. name, -120 + dx, -100 + dy, 240, 200, a, cr, cg, cb) end
    layer("shadow", 0, 0, 1, 1, 1, 1)
    layer("under", 0, 0, tapped and 1 or 0.85, r, g, b)
    layer("base", 0, down, 1, 1, 1, 1)
    layer("loose", tapped and LOOSE_X[pin.key] or 0, tapped and down - 4 or 0, 1, 1, 1, 1)
    layer("light", 0, down, tapped and 1 or 0.85, lr, lg, lb)
    layer("label", 0, down, 1, 1, 1, 1)
end

local asked = false
Events.OnTick.Add(function()
    local pin = P.pinState()
    if pin and not asked then
        asked = true                  -- during the leap, so the pictures are there when the struggle starts
        local size = getCore():getScreenHeight() > 1300 and "150" or "100"
        local missing = 0
        local function need(name) if picture(size, name) == nil then missing = missing + 1 end end
        for k = 0, 2 do for _, l in ipairs({ "shadow", "under", "base", "loose", "light", "label" }) do need("key" .. k .. "_" .. l) end end
        for i = 0, PIECES - 1 do need("fill" .. i) need("light" .. i) end
        need("ring") need("cracks")
        P.log("struggle pictures, size " .. size .. ": " .. missing .. " missing")
    end
    local want = pin ~= nil and pin.step == "choke"
    if want and view == nil then
        view = ISUIElement.new(View, 0, 0, getCore():getScreenWidth(), getCore():getScreenHeight())
        view:initialise()
        view:addToUIManager()
        view:setAlwaysOnTop(true)
    elseif not want and view then
        view:removeFromUIManager()
        view = nil
    end
end)

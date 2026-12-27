-- FMG Things in the Dark: MIMIC RISK TEST, the three effect icons (RM-25, RM-29; approved on the Workbench 2026-12-27). TEST CODE, remove
-- before an upload.
-- A column left of the game's moodles, drawn like them: same size option, same round background, text when the mouse is over one. With
-- FMG-RNGesus in the game it stands one column further left, that one is taken. Pictures: tools/make-mimic-probe-body.js.
if isServer() then return end
require "ISUI/ISUIElement"

local T = FMGThingsInTheDark
local P = T.MimicProbe
local EDGE, GAP, TOP, WIGGLE = 10, 10, 120, 800
local SIZES = { 32, 48, 64, 80, 96, 128 }

-- on = how strong, 0 to 1 (nil or 0: not there)
local ICONS = {
    { id = "mad", name = "M.A.D.", bad = true, lines = { "Your Mimic is after you.", "The closer it is, the less you see and the worse you aim.", "Kill it or drive it off." },
        on = function() return P.madLevel and P.madLevel() or 0 end },
    { id = "death", name = "Fought off Death", lines = { "You beat your own Mimic.", "Skills go up faster." }, on = function() return P.xpOn and 1 or 0 end },
    { id = "fear", name = "Fear of My Reflection", bad = true, lines = { "The last one died looking at themselves.", "Stay away from mirrors." }, on = function() return P.fearOn and 1 or 0 end },
}

local function size() return SIZES[getCore():getOptionMoodleSize()] or 48 end

function P.iconsShown()
    local list = {}
    for _, i in ipairs(ICONS) do if i.on() > 0 then list[#list + 1] = i end end
    return list
end

local Column = ISUIElement:derive("FMGTitDMimicIcons")
function Column:render()
    local s, now, other = size(), T.now(), FMG_RNGesus and FMG_RNGesus.Buffs
    local x0 = getCore():getScreenWidth() - EDGE - s - (GAP + s) * (other and 2 or 1)
    local solid, line = getTexture("media/ui/Moodles/" .. s .. "/_Moodles_BGsolid.png"), getTexture("media/ui/Moodles/" .. s .. "/_Moodles_BGoutline.png")
    local mx, my, over, overY = getMouseX(), getMouseY(), nil, 0
    for n, i in ipairs(P.iconsShown()) do
        local y = TOP + (n - 1) * (s + GAP)
        if i.since == nil then i.since = now end
        local fresh = math.max(0, 1 - (now - i.since) / WIGGLE)
        local x = x0 + math.sin(now / 60) * 15 * fresh * fresh
        local c = i.bad and getCore():getBadHighlitedColor() or getCore():getGoodHighlitedColor()
        local k = 0.25 + 0.75 * math.min(1, i.on())
        if solid then self:drawTextureScaled(solid, x, y, s, s, 1, 0.5 + (c:getR() - 0.5) * k, 0.5 + (c:getG() - 0.5) * k, 0.5 + (c:getB() - 0.5) * k) end
        if line then self:drawTextureScaled(line, x, y, s, s, 1, 1, 1, 1) end
        local tex = getTexture("media/ui/fmg_titd_mimicprobe/" .. i.id .. ".png")
        if tex then self:drawTextureScaled(tex, x, y, s, s, 1, 1, 1, 1) end
        if mx >= x0 and mx < x0 + s and my >= y and my < y + s then over, overY = i, y end
    end
    if over then
        local tall, wide = getTextManager():getFontHeight(UIFont.Small), getTextManager():MeasureStringX(UIFont.Small, over.name)
        for _, l in ipairs(over.lines) do wide = math.max(wide, getTextManager():MeasureStringX(UIFont.Small, l)) end
        self:drawRect(x0 - 16 - wide, overY - 2, wide + 12, tall * (#over.lines + 1) + 4, 0.6, 0, 0, 0)
        self:drawTextRight(over.name, x0 - 10, overY, 1, 1, 1, 1, UIFont.Small)
        for n, l in ipairs(over.lines) do self:drawTextRight(l, x0 - 10, overY + n * tall, 0.8, 0.8, 0.8, 1, UIFont.Small) end
    end
end

local view, failed = nil, nil
function P.iconTick()
    local me = getSpecificPlayer(0)
    for _, i in ipairs(ICONS) do if i.on() <= 0 then i.since = nil end end
    local want = me ~= nil and not me:isDead() and #P.iconsShown() > 0
    if want and view == nil then
        view = ISUIElement.new(Column, 0, 0, 1, 1)         -- one pixel, so it never takes a click; it draws outside itself
        view:initialise() view:addToUIManager()
    elseif not want and view then
        view:removeFromUIManager()
        view = nil
    end
end
Events.OnTick.Add(function()
    local ok, err = pcall(P.iconTick)
    if not ok and err ~= failed then
        failed = err
        P.log("error: " .. tostring(err))
    end
end)

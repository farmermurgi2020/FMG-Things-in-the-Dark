-- FMG Things in the Dark: drawing helpers for the mod's own windows, in the look of the FMG-RNGesus Admin panel (owner, 2027-01-01). Taken from that
-- mod's UI_Kit.lua and cut down, so neither mod needs the other.
-- A window is laid out in units for Font Size 16px; everything drawn here is multiplied by K.S, so it grows with the game's Font Size.
if isServer() then return end

local T = FMGThingsInTheDark
T.Client = T.Client or {}
local K = {}
T.Client.Kit = K

local FONT_PX = { 16, 19, 26, 33, 38 }
local real = 1
pcall(function() real = getCore():getOptionFontSizeReal() end)
K.S = FONT_PX[math.max(1, math.min(5, tonumber(real) or 1))] / 16
K.FS, K.FM, K.FL = UIFont.Small, UIFont.Medium, UIFont.Large
local S, FS, TM = K.S, K.FS, getTextManager()
K.LS, K.LM, K.LL = TM:getFontHeight(K.FS) / S, TM:getFontHeight(K.FM) / S, TM:getFontHeight(K.FL) / S

local function px(v) return math.floor(v * S + 0.5) end
local function rgb(hex)
    return { tonumber(string.sub(hex, 1, 2), 16) / 255, tonumber(string.sub(hex, 3, 4), 16) / 255, tonumber(string.sub(hex, 5, 6), 16) / 255 }
end
K.C = {
    bg = rgb("1b1e21"), panel2 = rgb("23272b"), line = rgb("3a4046"), lineSoft = rgb("2c3136"), title = rgb("121416"), rowLine = rgb("22262a"),
    tip = rgb("0c0d0e"), well = rgb("15181b"), tabOff = rgb("181b1e"), rowSel = rgb("262a2e"), hoverLine = rgb("6b737b"),
    fg = rgb("e9e6df"), muted = rgb("9aa1a8"), dim = rgb("5f666d"), gold = rgb("e9c45c"), goldInk = rgb("1d1a10"), red = rgb("ff8f8f"), black = { 0, 0, 0 },
}
local C = K.C

function K.inside(r, x, y) return r ~= nil and x >= r.x and y >= r.y and x < r.x + r.w and y < r.y + r.h end

-- Shapes and text ------------------------------------------------------------------------------------
function K.rect(ui, x, y, w, h, c, a)
    if w > 0 and h > 0 then ui:drawRect(px(x), px(y), px(x + w) - px(x), px(y + h) - px(y), a or 1, c[1], c[2], c[3]) end
end
local rect = K.rect
function K.border(ui, x, y, w, h, c, a) ui:drawRectBorder(px(x), px(y), px(x + w) - px(x), px(y + h) - px(y), a or 1, c[1], c[2], c[3]) end
function K.text(ui, s, x, y, c, a, font) ui:drawText(s, px(x), px(y), c[1], c[2], c[3], a or 1, font or FS) end
function K.textC(ui, s, x, y, c, a, font) ui:drawTextCentre(s, px(x), px(y), c[1], c[2], c[3], a or 1, font or FS) end
function K.textR(ui, s, x, y, c, a, font) ui:drawTextRight(s, px(x), px(y), c[1], c[2], c[3], a or 1, font or FS) end
function K.textW(s, font) return TM:MeasureStringX(font or FS, s) / S end

-- How many units of each of a corner's r rows lie outside the quarter circle.
local masks = {}
local function insets(r)
    if masks[r] then return masks[r] end
    local m = {}
    for row = 1, r do
        local cy, cut = r - row + 0.5, 0
        for col = 1, r do
            local cx = r - col + 0.5
            if cx * cx + cy * cy > r * r then cut = col else break end
        end
        m[row] = cut
    end
    masks[r] = m
    return m
end
function K.roundRect(ui, x, y, w, h, r, c, a, squareTop, squareBottom)
    r = math.min(r, math.floor(math.min(w, h) / 2))
    if r < 1 then return rect(ui, x, y, w, h, c, a) end
    local ins, top, bottom = insets(r), squareTop and 0 or r, squareBottom and 0 or r
    for i = 0, top - 1 do rect(ui, x + ins[i + 1], y + i, w - 2 * ins[i + 1], 1, c, a) end
    for i = 0, bottom - 1 do rect(ui, x + ins[i + 1], y + h - 1 - i, w - 2 * ins[i + 1], 1, c, a) end
    rect(ui, x, y + top, w, h - top - bottom, c, a)
end
local roundRect = K.roundRect
function K.roundFrame(ui, x, y, w, h, r, line, fill, a)
    roundRect(ui, x, y, w, h, r, line, a)
    roundRect(ui, x + 1, y + 1, w - 2, h - 2, math.max(0, r - 1), fill, a)
end

-- Capitals with room between them.
local spacedAt = {}
local function spread(s, font, sp)
    local key = tostring(font) .. sp .. "|" .. s
    local e = spacedAt[key]
    if e then return e end
    e = { w = 0 }
    for i = 1, #s do
        local ch = string.sub(s, i, i)
        e[i] = { ch = ch, x = e.w }
        e.w = e.w + K.textW(ch, font) + sp
    end
    e.w = math.max(0, e.w - sp)
    spacedAt[key] = e
    return e
end
function K.spacedW(s, font, sp) return spread(s, font or FS, sp).w end
function K.spaced(ui, s, x, y, c, a, font, sp)
    for _, q in ipairs(spread(s, font or FS, sp)) do K.text(ui, q.ch, x + q.x, y, c, a, font) end
end
function K.spacedC(ui, s, x, y, c, a, font, sp) K.spaced(ui, s, x - K.spacedW(s, font, sp) / 2, y, c, a, font, sp) end

local wrapped, wrappedN = {}, 0
function K.wrap(s, w)
    local key = math.floor(w) .. "|" .. s
    local lines = wrapped[key]
    if lines then return lines end
    if wrappedN > 500 then wrapped, wrappedN = {}, 0 end
    lines = {}
    local cur = ""
    for word in string.gmatch(s, "%S+") do
        local try = cur == "" and word or cur .. " " .. word
        if cur ~= "" and K.textW(try) > w then lines[#lines + 1] = cur cur = word else cur = try end
    end
    if cur ~= "" then lines[#lines + 1] = cur end
    wrapped[key], wrappedN = lines, wrappedN + 1
    return lines
end
-- Cut short with ".." when it doesn't fit.
function K.fit(s, w)
    if K.textW(s) <= w then return s end
    while #s > 1 and K.textW(s .. "..") > w do s = string.sub(s, 1, -2) end
    return s .. ".."
end

-- A tooltip next to the mouse, inside the window (w, h).
function K.tip(ui, s, mx, my, w, h)
    local lines, lw = K.wrap(s, 250), 0
    for _, l in ipairs(lines) do lw = math.max(lw, K.textW(l)) end
    local tw, th = lw + 18, #lines * K.LS + 12
    local x, y = math.max(4, math.min(w - tw - 4, mx + 14)), my + 16
    if y + th > h - 4 then y = my - th - 8 end
    rect(ui, x, y, tw, th, C.tip)
    K.border(ui, x, y, tw, th, C.line)
    for i, l in ipairs(lines) do K.text(ui, l, x + 9, y + 6 + (i - 1) * K.LS, C.fg) end
end

-- Things to click ------------------------------------------------------------------------------------
-- The window sets ui.hits = {} at the start of each drawing; the last area drawn under the mouse takes the click.
function K.hit(ui, x, y, w, h, fn, arg) ui.hits[#ui.hits + 1] = { x = x, y = y, w = w, h = h, fn = fn, arg = arg } end
function K.click(ui, x, y)
    for i = #ui.hits, 1, -1 do
        local q = ui.hits[i]
        if K.inside(q, x, y) then
            if q.fn then q.fn(ui, q.arg) end
            return true
        end
    end
    return false
end
-- kind: nil, "gold" (the main one) or "red" (takes something away)
function K.button(ui, label, r, mx, my, fn, kind)
    local over = K.inside(r, mx, my)
    local line = kind == "gold" and C.gold or over and (kind == "red" and C.red or C.hoverLine) or C.line
    K.roundFrame(ui, r.x, r.y, r.w, r.h, 3, line, kind == "gold" and not over and C.goldInk or over and C.panel2 or C.bg)
    K.textC(ui, label, r.x + r.w / 2, r.y + (r.h - K.LS) / 2, kind == "gold" and C.gold or kind == "red" and over and C.red or C.fg)
    K.hit(ui, r.x, r.y, r.w, r.h, fn)
end
function K.switch(ui, x, y, on, fn, arg)
    roundRect(ui, x, y, 30, 16, 8, on and C.gold or C.line)
    roundRect(ui, x + 1, y + 1, 28, 14, 7, on and C.goldInk or C.panel2)
    roundRect(ui, on and x + 17 or x + 3, y + 3, 10, 10, 5, on and C.gold or C.dim)
    K.hit(ui, x, y, 30, 16, fn, arg)
end

-- A list with rows of one height. s = { pos = 0 }; wheel and mouse release go to s.pos and s.drag.
local function onThumb(ui, s) s.drag = { y = ui:getMouseY() / S, pos = s.pos } end
function K.list(ui, s, x, y, w, h, count, rowH, mx, my, drawRow)
    local most = math.max(0, count * rowH - h)
    local thumb = most > 0 and math.max(20, (h - 8) * h / (count * rowH)) or nil
    if s.drag and thumb then s.pos = s.drag.pos + (my - s.drag.y) * most / math.max(1, h - 8 - thumb) end
    s.pos = math.max(0, math.min(s.pos, most))
    ui:setStencilRect(px(x), px(y), px(w), px(h))
    for i = math.floor(s.pos / rowH) + 1, math.min(count, math.floor((s.pos + h) / rowH) + 1) do
        local ry = y + (i - 1) * rowH - s.pos
        local top, bottom = math.max(ry, y), math.min(ry + rowH, y + h)
        local clip = { x = x, y = top, w = thumb and w - 12 or w, h = bottom - top }
        drawRow(i, { x = x, y = ry, w = clip.w, h = rowH }, K.inside(clip, mx, my), clip)
    end
    ui:clearStencilRect()
    if thumb then
        local ty = y + 4 + (h - 8 - thumb) * s.pos / most
        roundRect(ui, x + w - 9, y + 4, 5, h - 8, 2, C.panel2)
        roundRect(ui, x + w - 9, ty, 5, thumb, 2, s.drag and C.muted or C.line)
        K.hit(ui, x + w - 12, ty, 11, thumb, onThumb, s)
    end
end

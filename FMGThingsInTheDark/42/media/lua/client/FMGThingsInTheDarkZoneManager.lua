-- FMG Things in the Dark: Zone Manager (admin tool on the world map). Owner, 2026-12-20.
-- World map > right-click > "Things In The Dark Zone Manager": draw rectangles (two corners), name them, set their purpose's own settings
-- (T.ZONE_PURPOSES), save, rename, delete. The server checks and stores every change.
-- The look of the FMG-RNGesus Admin panel (owner, 2027-01-01): a tab for each kind of zone, its zones on the left, the chosen one on the right. While
-- you draw on the map only a strip with what to do stays. It is a window of its own above the map, not a part of it: other mods draw
-- their zones over the map's own windows (Map Zones, owner's note 2027-01-01).
-- Map hooks follow FMG Vehicle Zoning (save the original, handle only our own picking mode, else call it), with
-- field names of our own (fmgTitD*) so both mods can be installed together.
if isServer() then return end

require "ISUI/Maps/ISWorldMap"
require "ISUI/ISContextMenu"
require "ISUI/ISPanel"
require "ISUI/ISTextEntryBox"

local T = FMGThingsInTheDark
T.Client = T.Client or {}
local C = T.Client
local K = C.Kit
local D, S, LS = K.C, K.S, K.LS
local ZM = {}
C.ZoneManager = ZM

local TITLE = "Things In The Dark Zone Manager"
local Panel = ISPanel:derive("FMGThingsInTheDarkZonePanel")
ZM.Panel = Panel
local panel
-- units of the kit (Font Size 16px)
local W, H, PAD, LIST_W = 660, 476, 12, 210
local BAR, FOOT, ROW = LS + 18, LS + 16, LS + 14

-- Single player: the one player owns the game. Multiplayer: the admin role (the server checks again).
local function isAdmin()
    if not isClient() then return true end
    return getAccessLevel() == "admin"
end

local function bounds(a, b)
    return {
        x1 = math.floor(math.min(a.x, b.x)), y1 = math.floor(math.min(a.y, b.y)),
        x2 = math.floor(math.max(a.x, b.x)), y2 = math.floor(math.max(a.y, b.y)),
    }
end
local function sizeText(b) return (b.x2 - b.x1 + 1) .. " x " .. (b.y2 - b.y1 + 1) .. " tiles" end

local icons = {}
local function icon(name)
    if icons[name] == nil then icons[name] = getTexture("media/ui/fmg_titd_zones/" .. name .. ".png") or false end
    return icons[name] or nil
end
-- One Angel or Mimic, its face: framed = it is on the map, see-through = it waits until somebody comes near. Real pixels.
local function drawFace(ui, name, x, y, size, waits)
    local tex = icon(name)
    if not waits then
        ui:drawRect(x - 2, y - 2, size + 4, size + 4, 1, D.gold[1], D.gold[2], D.gold[3])
        ui:drawRect(x - 1, y - 1, size + 2, size + 2, 1, D.bg[1], D.bg[2], D.bg[3])
    end
    if tex then ui:drawTextureScaled(tex, x, y, size, size, waits and 0.55 or 1, 1, 1, 1)
    else ui:drawRectBorder(x, y, size, size, 1, 0, 0, 0) end
end

-- The window ------------------------------------------------------------------------------------------
function Panel:new(map, x, y)
    local o = ISPanel.new(self, x, y, W * S, H * S)
    o.map = map
    o.background = false
    o.moveWithMouse = true
    o.zones, o.hits, o.scroll = {}, {}, { pos = 0 }
    o.kind = T.ZONE_PURPOSES[1].id
    o.ticks = {}
    return o
end

-- The game's own text boxes, in real pixels; placed anew in every frame, the others hidden.
function Panel:box(w, numbers)
    local b = ISTextEntryBox:new("", 0, 0, w * S, (LS + 8) * S)
    b:initialise()
    b:instantiate()
    b.backgroundColor = { r = D.well[1], g = D.well[2], b = D.well[3], a = 1 }
    b.borderColor = { r = D.line[1], g = D.line[2], b = D.line[3], a = 1 }
    if numbers then b:setOnlyNumbers(true) end
    b:setVisible(false)
    self:addChild(b)
    self.boxes[#self.boxes + 1] = b
    return b
end
function Panel:place(b, x, y)
    b:setX(x * S)
    b:setY(y * S)
    b.placed = true
end

function Panel:createChildren()
    self.boxes, self.entries = {}, {}
    self.nameEntry = self:box(270)
    for _, p in ipairs(T.ZONE_PURPOSES) do
        for _, s in ipairs(p.settings or {}) do
            if not s.tick then self.entries[p.id .. "." .. s.id] = self:box(56, true) end
        end
    end
    self.nameEntry:setText(T.ZONE_PURPOSES[1].name)
    self:fillSettings(nil)
    self:setStatus("Draw a zone on the map, name it, then save. Click a zone on the map to edit it.")
end

function Panel:purpose() return self.kind end
function Panel:setStatus(text) self.status = text or "" end

-- The saved zones of one kind, in the order of their numbers.
function Panel:listOf(kind)
    local ids = {}
    for id, z in pairs(self.zones) do if z.purpose == kind then ids[#ids + 1] = id end end
    local function number(id) return tonumber(id:match("%d+$")) or 0 end
    table.sort(ids, function(a, b) return number(a) < number(b) end)
    return ids
end

-- Another kind: a saved zone keeps its own, so this starts a new one (owner, 2026-12-31).
function Panel:onKind(kind)
    if kind == self.kind then return end
    local name, old = self.nameEntry:getText(), T.zonePurpose(self.kind)
    self.kind, self.scroll = kind, { pos = 0 }
    if self.selectedId or name == old.name then return self:onNew() end
    self:fillSettings(nil)          -- a name you typed and a rectangle you drew stay
end

-- The settings of a saved zone, or the defaults (nil).
function Panel:fillSettings(z)
    for _, p in ipairs(T.ZONE_PURPOSES) do
        for _, s in ipairs(p.settings or {}) do
            local v = z and z.purpose == p.id and z.settings and z.settings[s.id] or nil
            v = math.floor(v or s.default)
            if s.tick then self.ticks[p.id .. "." .. s.id] = v == 1 else self.entries[p.id .. "." .. s.id]:setText(tostring(v)) end
        end
    end
end

-- What was typed; nil and a message when something isn't a number within its limits.
function Panel:readSettings()
    local out = {}
    for _, s in ipairs(T.zonePurpose(self.kind).settings or {}) do
        local key, v = self.kind .. "." .. s.id, nil
        if s.tick then v = self.ticks[key] and 1 or 0 else v = tonumber(self.entries[key]:getText()) end
        if v == nil or v ~= math.floor(v) or v < s.min or v > s.max then
            return nil, s.label .. ": a whole number from " .. s.min .. " to " .. s.max .. "."
        end
        out[s.id] = v
    end
    return out
end
function Panel:onTick(key) self.ticks[key] = not self.ticks[key] end

function Panel:clearDraft()
    self.map.fmgTitDPicking = false
    self.map.fmgTitDCorner1, self.map.fmgTitDCorner2, self.map.fmgTitDCursor = nil, nil, nil
end

function Panel:onPick()
    self:clearDraft()
    self.before = { self.corner1, self.corner2 }
    self.corner1, self.corner2 = nil, nil
    self.map.fmgTitDPicking, self.map.fmgTitDPress = true, nil
    self:setStatus("Click two opposite corners on the map.")
end
function Panel:onPickCancel()
    self:clearDraft()
    self.corner1, self.corner2 = self.before[1], self.before[2]
    self:setStatus("Nothing drawn.")
end

function Panel:onSave()
    if not self.corner1 or not self.corner2 then
        self:setStatus("Draw the zone on the map first.")
        return
    end
    local settings, wrong = self:readSettings()
    if wrong then
        self:setStatus(wrong)
        return
    end
    local b = bounds(self.corner1, self.corner2)
    self:setStatus("Saving...")     -- before sending: in single player the answer is there before toServer returns
    T.toServer("zoneSave", {
        id = self.selectedId, name = self.nameEntry:getText(),
        purpose = self:purpose(), settings = settings,
        x1 = b.x1, y1 = b.y1, x2 = b.x2, y2 = b.y2,
    })
end

function Panel:onNew()
    self.selectedId, self.sure = nil, nil
    self.corner1, self.corner2 = nil, nil
    self:clearDraft()
    -- the kind stays as chosen: several zones of one kind are often drawn in a row
    self.nameEntry:setText(T.zonePurpose(self.kind).name)
    self:fillSettings(nil)
    self:setStatus("New zone: draw it on the map, name it, save.")
end

-- Asks once more: the button says so.
function Panel:onDelete()
    if not self.selectedId or not self.zones[self.selectedId] then return end
    if self.sure ~= self.selectedId then
        self.sure = self.selectedId
        self:setStatus("Delete " .. self.zones[self.selectedId].name .. "? Click once more to delete it.")
        return
    end
    self.sure = nil
    T.toServer("zoneDelete", { id = self.selectedId })
end

function Panel:onClose()
    self:clearDraft()
    self:setVisible(false)
    self:removeFromUIManager()
end

function Panel:load(id)
    local z = self.zones[id]
    if not z then return end
    self.selectedId, self.sure = id, nil
    self:clearDraft()
    self.kind = z.purpose
    self.nameEntry:setText(z.name)
    self:fillSettings(z)
    self.corner1, self.corner2 = { x = z.x1, y = z.y1 }, { x = z.x2, y = z.y2 }
    self:setStatus("Change what you like, then save." .. (z.note and " " .. z.note or ""))
end

-- Drawing it ------------------------------------------------------------------------------------------
-- The window is drawn in prerender, under its text boxes, and the tooltip in render, over them.
function Panel:drawFrame(h, mx, my)
    K.roundFrame(self, 0, 0, W, h, 4, D.line, D.bg)
    K.roundRect(self, 1, 1, W - 2, BAR - 1, 3, D.title, 1, false, true)
    K.rect(self, 0, BAR, W, 1, D.line)
    local s = 16
    local r = { x = W - 10 - s, y = math.floor((BAR - s) / 2), w = s, h = s }
    local over = K.inside(r, mx, my)
    K.border(self, r.x, r.y, s, s, over and D.hoverLine or D.line)
    for i = 4, 11 do
        K.rect(self, r.x + i, r.y + i, 1, 1, over and D.fg or D.muted)
        K.rect(self, r.x + s - 1 - i, r.y + i, 1, 1, over and D.fg or D.muted)
    end
    K.hit(self, r.x - 4, r.y - 4, s + 8, s + 8, Panel.onClose)
    if over then self.hint = "Close the zone manager and hide the zones" end
    return r.x
end

function Panel:drawTabs(right, mx, my)
    local x = 10
    for _, p in ipairs(T.ZONE_PURPOSES) do
        local n, label = #self:listOf(p.id), string.gsub(p.label, " Zone$", "")
        local w = K.textW(label) + K.textW(tostring(n)) + 40
        local r, on = { x = x, y = 6, w = w, h = BAR - 6 }, self.kind == p.id
        K.roundRect(self, r.x, r.y, r.w, r.h + 1, 6, D.line, 1, false, true)
        K.roundRect(self, r.x + 1, r.y + 1, r.w - 2, on and r.h + 1 or r.h - 1, 5, on and D.bg or D.tabOff, 1, false, true)
        local ty = r.y + (r.h - LS) / 2
        K.rect(self, x + 10, r.y + (r.h - 8) / 2, 8, 8, p.color)
        K.text(self, label, x + 23, ty, (on or K.inside(r, mx, my)) and D.fg or D.muted)
        K.textR(self, tostring(n), x + w - 10, ty, D.dim)
        K.hit(self, r.x, r.y, r.w, r.h, Panel.onKind, p.id)
        x = x + w + 2
    end
end

function Panel:drawList(mx, my)
    local top, bottom = BAR + 1, H - FOOT
    K.rect(self, LIST_W, top, 1, bottom - top, D.lineSoft)
    K.spaced(self, "SAVED", PAD, top + 10, D.gold, 1, nil, 2)
    local y = top + LS + 20
    K.rect(self, 0, y - 1, LIST_W, 1, D.lineSoft)
    local ids, rowH = self:listOf(self.kind), LS * 2 + 13
    local h = bottom - y - LS - 22
    if #ids == 0 then K.text(self, "None of this kind yet", PAD, y + 8, D.dim) end
    K.list(self, self.scroll, 0, y, LIST_W, h, #ids, rowH, mx, my, function(i, r, over, clip)
        local id = ids[i]
        local z, on = self.zones[id], id == self.selectedId
        if on then
            K.rect(self, r.x + 1, r.y, r.w - 1, r.h - 1, D.rowSel)
            K.rect(self, r.x + 1, r.y, 3, r.h - 1, D.gold)
        elseif over then K.rect(self, r.x + 1, r.y, r.w - 1, r.h - 1, D.panel2) end
        K.text(self, K.fit(z.name, r.w - PAD - 8), PAD, r.y + 5, D.fg)
        K.text(self, K.fit(id .. ", " .. sizeText(z), r.w - PAD - 8), PAD, r.y + 5 + LS, D.muted)
        K.rect(self, 1, r.y + r.h - 1, LIST_W - 1, 1, D.rowLine)
        K.hit(self, clip.x, clip.y, clip.w, clip.h, Panel.load, id)
    end)
    K.rect(self, 0, bottom - LS - 21, LIST_W, 1, D.lineSoft)
    K.button(self, "New zone", { x = PAD, y = bottom - LS - 15, w = LIST_W - PAD * 2, h = LS + 9 }, mx, my, Panel.onNew)
end

-- "2 on the map" with its face, and how many wait.
function Panel:drawCounts(p, z, x, y)
    local there, waiting = 0, 0
    for _, s in pairs(z.spots or {}) do if s.w then waiting = waiting + 1 else there = there + 1 end end
    K.text(self, p.spots, x, y, D.muted)
    x = x + K.textW(p.spots) + 14
    for _, q in ipairs({ { there .. " on the map", false }, { waiting .. " waiting", true } }) do
        drawFace(self, p.icon, math.floor(x * S), math.floor((y - 2) * S), math.floor(20 * S), q[2])
        K.text(self, q[1], x + 28, y, D.fg)
        x = x + 28 + K.textW(q[1]) + 18
    end
end

function Panel:drawEditor(mx, my)
    local p, z = T.zonePurpose(self.kind), self.selectedId and self.zones[self.selectedId] or nil
    local x, right, y = LIST_W + 16, W - 16, BAR + 11
    local function line() K.rect(self, LIST_W + 1, y, W - LIST_W - 2, 1, D.rowLine) y = y + 10 end
    K.spaced(self, z and string.upper(p.label) .. " " .. string.upper(self.selectedId) or "NEW " .. string.upper(p.label), x, y, D.gold, 1, nil, 2)
    y = y + LS + 12
    K.text(self, "Name", x, y + 4, D.muted)
    self:place(self.nameEntry, x + 60, y)
    y = y + ROW
    K.text(self, "Area", x, y + 4, D.muted)
    local b = self.corner1 and self.corner2 and bounds(self.corner1, self.corner2) or nil
    K.text(self, b and sizeText(b) .. ", from " .. b.x1 .. "," .. b.y1 or "not drawn yet", x + 60, y + 4, b and D.fg or D.dim)
    local label = b and "Draw it again" or "Draw on the map"
    local w = K.textW(label) + 20
    K.button(self, label, { x = right - w, y = y, w = w, h = LS + 8 }, mx, my, Panel.onPick, not b and "gold" or nil)
    y = y + ROW + 4
    line()
    for _, s in ipairs(p.settings or {}) do
        local key = p.id .. "." .. s.id
        if K.inside({ x = x, y = y, w = right - x, h = LS + 8 }, mx, my) then self.hint = s.tip end
        K.text(self, s.label, x, y + 4, D.fg)
        if s.tick then K.switch(self, right - 56, y + (LS + 8 - 16) / 2, self.ticks[key], Panel.onTick, key)
        else
            self:place(self.entries[key], right - 56, y)
            K.textR(self, s.min .. " to " .. s.max, right - 66, y + 4, D.dim)
        end
        y = y + ROW
    end
    if not p.settings then
        K.text(self, "Nothing else to set for this kind.", x, y, D.dim)
        y = y + LS + 8
    end
    y = y + 4
    line()
    if z then
        if p.spots then
            self:drawCounts(p, z, x, y)
            y = y + LS + 12
        end
        K.text(self, "Created by " .. (z.by or "(not recorded)"), x, y, D.muted)
        K.text(self, z.saved and "Last saved " .. z.saved .. " by " .. (z.editor or "?") or "Last saved: not recorded", x, y + LS, D.muted)
        y = y + LS * 2 + 10
    end
    for _, l in ipairs(K.wrap(self.status, right - x)) do
        K.text(self, l, x, y, D.fg)
        y = y + LS
    end
    local by = H - FOOT - LS - 20
    label = z and "Save changes" or "Save new zone"
    w = K.textW(label) + 28
    K.button(self, label, { x = right - w, y = by, w = w, h = LS + 10 }, mx, my, Panel.onSave, "gold")
    if z then
        label = self.sure == self.selectedId and "Yes, delete it" or "Delete"
        K.button(self, label, { x = x, y = by, w = K.textW(label) + 28, h = LS + 10 }, mx, my, Panel.onDelete, "red")
    end
end

function Panel:drawFooter()
    local y = H - FOOT
    K.roundRect(self, 1, y, W - 2, FOOT - 1, 3, D.title, 1, true, false)
    K.rect(self, 0, y, W, 1, D.line)
    local n = 0
    for _ in pairs(self.zones) do n = n + 1 end
    K.text(self, n == 1 and "1 zone in all. The server saves every change at once." or n .. " zones in all. The server saves every change at once.", PAD, y + (FOOT - LS) / 2, D.muted)
    local brand = "ZONE MANAGER"
    K.spaced(self, brand, W - PAD - K.spacedW(brand, nil, 2), y + (FOOT - LS) / 2, D.dim, 1, nil, 2)
end

-- While you draw on the map: only what to do, and a way out of it.
function Panel:drawStrip(mx, my)
    K.spaced(self, "DRAW THE ZONE", PAD, (BAR - LS) / 2, D.gold, 1, nil, 2)
    K.text(self, self.status, PAD, BAR + 12, D.fg)
    local w = K.textW("Cancel") + 28
    K.button(self, "Cancel", { x = W - PAD - w, y = BAR + 8, w = w, h = LS + 8 }, mx, my, Panel.onPickCancel)
end

function Panel:draw()
    if not self.map:isVisible() then return self:onClose() end          -- however the map was closed
    self.hits, self.hint = {}, nil
    local picking = self.map.fmgTitDPicking == true
    local h = picking and BAR + LS + 26 or H
    if self.height ~= h * S then self:setHeight(h * S) end
    for _, b in ipairs(self.boxes) do b.placed = false end
    local mx, my = self:getMouseX() / S, self:getMouseY() / S
    local right = self:drawFrame(h, mx, my)
    if picking then self:drawStrip(mx, my)
    else
        self:drawTabs(right, mx, my)
        self:drawList(mx, my)
        self:drawEditor(mx, my)
        self:drawFooter()
    end
    for _, b in ipairs(self.boxes) do if b:getIsVisible() ~= b.placed then b:setVisible(b.placed) end end
end

local function guarded(self, fn)
    local ok, err = pcall(fn, self)
    if ok then return end
    T.log("zone manager closed after a drawing error: " .. tostring(err))
    self:onClose()
end
function Panel:prerender() guarded(self, Panel.draw) end
function Panel:render()
    if self.hint then K.tip(self, self.hint, self:getMouseX() / S, self:getMouseY() / S, W, H) end
end

function Panel:onMouseDown(x, y)
    self:bringToTop()
    if K.click(self, x / S, y / S) then return true end
    if y / S < BAR then return ISPanel.onMouseDown(self, x, y) end
    return true
end
function Panel:onMouseUp(x, y)
    self.scroll.drag = nil
    return ISPanel.onMouseUp(self, x, y)
end
function Panel:onMouseUpOutside(x, y)
    self.scroll.drag = nil
    return ISPanel.onMouseUpOutside(self, x, y)
end
function Panel:onMouseWheel(del)
    self.scroll.pos = self.scroll.pos + del * 60          -- K.list keeps it within the list
    return true
end

-- Map drawing -------------------------------------------------------------------------------------
local function drawRectOnMap(map, b, color, selected, draft)
    local pts = { { b.x1, b.y1 }, { b.x2 + 1, b.y1 }, { b.x2 + 1, b.y2 + 1 }, { b.x1, b.y2 + 1 } }
    local s = {}
    for i, p in ipairs(pts) do
        s[i] = { map.mapAPI:worldToUIX(p[1], p[2]), map.mapAPI:worldToUIY(p[1], p[2]) }
    end
    local r, g, bl = color[1], color[2], color[3]
    map:drawPolygon(nil, s[1][1], s[1][2], s[2][1], s[2][2], s[3][1], s[3][2], s[4][1], s[4][2],
        r, g, bl, draft and 0.28 or (selected and 0.26 or 0.16))
    local thick = (selected or draft) and 5 or 3
    for i = 1, 4 do
        local n = s[i % 4 + 1]
        map.javaObject:DrawLine(nil, s[i][1], s[i][2], n[1], n[2], thick, r, g, bl, 0.95)
    end
end

-- A zone's Angels or Mimics, each by its face (owner, 2027-01-01); the floor when it isn't 0. Smaller ones in a zone that is small on the screen.
local function drawSpots(map, z, p)
    local api = map.mapAPI
    local wide = math.abs(api:worldToUIX(z.x2 + 1, z.y2 + 1) - api:worldToUIX(z.x1, z.y1))
    local size = wide < 80 and 12 or 20 * math.max(1, math.floor(S + 0.25))
    for _, s in pairs(z.spots or {}) do
        local x, y = math.floor(api:worldToUIX(s.x + 0.5, s.y + 0.5) - size / 2), math.floor(api:worldToUIY(s.x + 0.5, s.y + 0.5) - size / 2)
        drawFace(map, p and p.icon or "angel", x, y, size, s.w)
        if s.z ~= 0 then map:drawText(tostring(math.floor(s.z)), x + size + 4, y + size / 2 - LS * S / 2, 0, 0, 0, 1, UIFont.Small) end
    end
end

local function drawZones(map)
    if not panel or panel.map ~= map or not panel:isVisible() then return end
    for id, z in pairs(panel.zones) do
        local p = T.zonePurpose(z.purpose)
        drawRectOnMap(map, z, p and p.color or { 0.8, 0.8, 0.8 }, panel.selectedId == id, false)
        drawSpots(map, z, p)
    end
    local first = map.fmgTitDCorner1
    local second = map.fmgTitDCorner2 or map.fmgTitDCursor
    if first and second then
        local p = T.zonePurpose(panel:purpose())
        drawRectOnMap(map, bounds(first, second), p and p.color or { 1, 1, 1 }, true, true)
    end
end

-- The smallest saved zone under a map click.
local function zoneAt(map, x, y)
    local wx = math.floor(map.mapAPI:uiToWorldX(x, y))
    local wy = math.floor(map.mapAPI:uiToWorldY(x, y))
    local best, bestArea
    for id, z in pairs(panel.zones) do
        if wx >= z.x1 and wx <= z.x2 and wy >= z.y1 and wy <= z.y2 then
            local area = (z.x2 - z.x1 + 1) * (z.y2 - z.y1 + 1)
            if bestArea == nil or area < bestArea then best, bestArea = id, area end
        end
    end
    return best
end

local function open(map)
    if panel == nil or panel.map ~= map then
        panel = Panel:new(map, panel and panel:getX() or 12, panel and panel:getY() or 12)
        panel:initialise()
    end
    panel:addToUIManager()
    panel:setVisible(true)
    panel:bringToTop()
    T.toServer("zoneList", {})
end
function ZM.current() return panel end

local function installMapHooks()
    if ISWorldMap.fmgTitDZoneHooks then return end
    ISWorldMap.fmgTitDZoneHooks = true

    local origDown = ISWorldMap.onMouseDown
    local origUp = ISWorldMap.onMouseUp
    local origMove = ISWorldMap.onMouseMove
    local origPrerender = ISWorldMap.prerender
    local origRightUp = ISWorldMap.onRightMouseUp
    local origContextGet = ISContextMenu.get
    local origClose = ISWorldMap.close
    local lastMenu

    ISContextMenu.get = function(...)
        lastMenu = origContextGet(...)
        return lastMenu
    end

    ISWorldMap.onMouseDown = function(self, x, y)
        if self.fmgTitDPicking then
            self.fmgTitDClick, self.fmgTitDPress = nil, true
            return true
        end
        self.fmgTitDClick = true
        local result = origDown(self, x, y)
        if panel and panel.map == self and panel:isVisible() then panel:bringToTop() end          -- another mod may have raised its own window
        return result
    end

    ISWorldMap.onMouseUp = function(self, x, y)
        if self.fmgTitDPicking and panel and panel.map == self then
            -- the button reacts to the press and the window shrinks at once, so its release lands on the map: no corner (test NT2)
            if not self.fmgTitDPress then return true end
            self.fmgTitDPress = nil
            local point = { x = math.floor(self.mapAPI:uiToWorldX(x, y)), y = math.floor(self.mapAPI:uiToWorldY(x, y)) }
            if not self.fmgTitDCorner1 then
                self.fmgTitDCorner1 = point
                panel.corner1 = point
                panel:setStatus("First corner set. Click the opposite corner.")
            else
                self.fmgTitDCorner2 = point
                panel.corner2 = point
                self.fmgTitDPicking = false
                local b = bounds(self.fmgTitDCorner1, point)
                panel:setStatus(string.format("Drawn: %d,%d to %d,%d (%d x %d tiles). Name it and save.",
                    b.x1, b.y1, b.x2, b.y2, b.x2 - b.x1 + 1, b.y2 - b.y1 + 1))
            end
            return true
        end
        local wasClick = self.fmgTitDClick and not self.dragMoved
        self.fmgTitDClick = nil
        if wasClick and panel and panel.map == self and panel:isVisible() then
            local id = zoneAt(self, x, y)
            if id then
                panel:load(id)
                self.dragging = false
                return true
            end
        end
        return origUp(self, x, y)
    end

    ISWorldMap.onMouseMove = function(self, dx, dy)
        if self.fmgTitDPicking and self.fmgTitDCorner1 then
            local mx, my = self:getMouseX(), self:getMouseY()
            self.fmgTitDCursor = { x = self.mapAPI:uiToWorldX(mx, my), y = self.mapAPI:uiToWorldY(mx, my) }
            return true
        end
        local result = origMove(self, dx, dy)
        if self.dragMoved then self.fmgTitDClick = nil end
        return result
    end

    -- drawn in prerender: after the map, under the map's own windows (as FMG Vehicle Zoning RM-15)
    -- closing the map closes the zone manager too, so the next map opens without the zones
    ISWorldMap.close = function(self, ...)
        if panel and panel.map == self and panel:isVisible() then panel:onClose() end
        return origClose(self, ...)
    end
    ISWorldMap.prerender = function(self)
        origPrerender(self)
        local ok, err = pcall(drawZones, self)
        if not ok then T.log("zone drawing error: " .. tostring(err)) end
    end

    ISWorldMap.onRightMouseUp = function(self, x, y)
        lastMenu = nil
        local result = origRightUp(self, x, y)
        if isAdmin() and lastMenu then
            lastMenu:addOption(TITLE, self, open)
        end
        return result
    end
    T.log("zone manager map hooks installed")
end

Events.OnGameStart.Add(installMapHooks)

-- Server replies --------------------------------------------------------------------------------------
function ZM.onCommand(command, args)
    if not panel then return end
    if command == "zones" then
        panel.zones = type(args.zones) == "table" and args.zones or {}
        if panel.selectedId and not panel.zones[panel.selectedId] then
            panel.selectedId = nil
            panel.corner1, panel.corner2 = nil, nil
        end
        if not panel.statusLocked then
            local n = 0
            for _ in pairs(panel.zones) do n = n + 1 end
            if n == 0 then panel:setStatus("No zones yet. Without an Angel Drop off Zone, grabbed players land anywhere on the map.") end
        end
        panel.statusLocked = nil
    elseif command == "zoneResult" then
        if args.ok and type(args.id) == "string" then panel.selectedId = args.id end
        panel:setStatus(tostring(args.message or ""))
        panel.statusLocked = true   -- keep this message when the zone list arrives right after
    end
end

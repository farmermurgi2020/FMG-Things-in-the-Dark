-- FMG Things in the Dark: Zone Manager (admin tool on the world map). Owner, 2026-12-20.
-- World map > right-click > "Things In The Dark Zone Manager": draw rectangles (two corners), name them, pick a
-- purpose with its own settings (T.ZONE_PURPOSES), save, rename, delete. The server checks and stores every change.
-- Map hooks follow FMG Vehicle Zoning (save the original, handle only our own picking mode, else call it), with
-- field names of our own (fmgTitD*) so both mods can be installed together.
if isServer() then return end

require "ISUI/Maps/ISWorldMap"
require "ISUI/ISContextMenu"
require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISComboBox"
require "ISUI/ISTextEntryBox"
require "ISUI/ISTickBox"
require "ISUI/ISLabel"
require "ISUI/ISRichTextPanel"

local T = FMGThingsInTheDark
T.Client = T.Client or {}
local C = T.Client
local ZM = {}
C.ZoneManager = ZM

local TITLE = "Things In The Dark Zone Manager"
local Panel = ISPanel:derive("FMGThingsInTheDarkZonePanel")
local panel
local ROW = 30      -- height of one settings row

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

-- Panel -------------------------------------------------------------------------------------------
function Panel:new(map)
    local o = ISPanel.new(self, 12, 12, 320, 392)
    o.map = map
    o.background = true
    o.zones = {}
    return o
end

function Panel:createChildren()
    local y = 10
    self:addChild(ISLabel:new(12, y, 20, TITLE, 1, 0.85, 0.85, 1, UIFont.Medium, true))
    -- owner, 2026-12-20: a clear way to leave the zone view while the map stays open
    self.xButton = self:button(self.width - 32, 6, 26, "X", Panel.onClose)
    self.xButton.tooltip = "Close the zone manager and hide the zones"
    y = y + 30
    self:addChild(ISLabel:new(12, y + 4, 20, "Name", 1, 1, 1, 1, UIFont.Small, true))
    self.nameEntry = ISTextEntryBox:new(T.ZONE_PURPOSES[1].name, 88, y, 220, 24)
    self.nameEntry:initialise()
    self:addChild(self.nameEntry)
    y = y + 32
    self:addChild(ISLabel:new(12, y + 4, 20, "Purpose", 1, 1, 1, 1, UIFont.Small, true))
    self.purposeCombo = ISComboBox:new(88, y, 220, 24, self, Panel.onPurposeChosen)
    self.purposeCombo:initialise()
    for _, p in ipairs(T.ZONE_PURPOSES) do self.purposeCombo:addOptionWithData(p.label, p.id) end
    self:addChild(self.purposeCombo)
    y = y + 32
    -- each purpose's own settings; the window grows for the chosen one (owner, 2026-12-31)
    self.settingRows, self.settingsY = {}, y
    for _, p in ipairs(T.ZONE_PURPOSES) do
        for i, s in ipairs(p.settings or {}) do
            local sy = y + (i - 1) * ROW
            local label = ISLabel:new(12, sy + 4, 20, s.label, 1, 1, 1, 1, UIFont.Small, true)
            self:addChild(label)
            local entry
            if s.tick then
                entry = ISTickBox:new(248, sy + 2, 60, 20, "")
                entry:initialise()
                self:addChild(entry)
                entry:addOption("")
                entry:setSelected(1, s.default == 1)
                entry.tooltip = s.tip
            else
                entry = ISTextEntryBox:new(tostring(s.default), 248, sy, 60, 24)
                entry:initialise()
                self:addChild(entry)
                entry:setOnlyNumbers(true)
                entry:setTooltip(s.tip)
            end
            self.settingRows[#self.settingRows + 1] = { purpose = p.id, setting = s, label = label, entry = entry }
        end
    end
    y = y + 2
    self.pickButton = self:button(12, y, 144, "Pick 2 corners", Panel.onPick)
    self.saveButton = self:button(164, y, 144, "Save / update", Panel.onSave)
    y = y + 32
    self.newButton = self:button(12, y, 96, "New", Panel.onNew)
    self.deleteButton = self:button(112, y, 96, "Delete", Panel.onDelete)
    self.closeButton = self:button(212, y, 96, "Close", Panel.onClose)
    y = y + 38
    self.savedLabel = ISLabel:new(12, y + 4, 20, "Saved", 1, 1, 1, 1, UIFont.Small, true)
    self:addChild(self.savedLabel)
    self.zoneCombo = ISComboBox:new(88, y, 220, 24, self, Panel.onZoneChosen)
    self.zoneCombo:initialise()
    self.zoneCombo:addOptionWithData("Select a saved zone...", nil)
    self:addChild(self.zoneCombo)
    y = y + 32
    self.status = self:textBox(y, self.height - y - 56)
    -- owner, 2026-12-31: by whom it was made, when it was last saved and by whom
    self.info = self:textBox(self.height - 50, 44)
    self.baseHeight, self.movers = self.height, {}
    for _, e in ipairs({ self.pickButton, self.saveButton, self.newButton, self.deleteButton, self.closeButton, self.savedLabel, self.zoneCombo, self.status, self.info }) do
        self.movers[#self.movers + 1] = { e = e, y = e:getY() }
    end
    self:layout()
    self:setStatus("Pick 2 corners on the map, name the zone, then Save. Click a zone on the map to edit it.")
end

function Panel:textBox(y, h)
    local t = ISRichTextPanel:new(12, y, 296, h)
    t.background = false
    t.border = false
    t.clip = true
    t.autosetheight = false
    t.marginLeft, t.marginTop, t.marginRight, t.marginBottom = 0, 2, 2, 2
    t:initialise()
    self:addChild(t)
    return t
end

function Panel:showInfo()
    local z = self.selectedId and self.zones[self.selectedId]
    local text = ""
    if z then
        text = "Created by " .. (z.by or "(not recorded)") .. " <LINE> "
            .. (z.saved and "Last saved " .. z.saved .. " by " .. (z.editor or "?") or "Last saved: not recorded")
    end
    self.info:setText(text)
    self.info:paginate()
end

function Panel:purpose()
    return self.purposeCombo:getOptionData(self.purposeCombo.selected)
end

-- Shows the chosen purpose's settings and moves everything below them.
function Panel:layout()
    local id, extra = self:purpose(), 0
    for _, row in ipairs(self.settingRows) do
        local on = row.purpose == id
        row.label:setVisible(on)
        row.entry:setVisible(on)
        if on then extra = extra + ROW end
    end
    for _, m in ipairs(self.movers) do m.e:setY(m.y + extra) end
    self:setHeight(self.baseHeight + extra)
end

function Panel:onPurposeChosen()
    -- a saved zone keeps its kind: with another one chosen, the next Save makes a new zone (owner, 2026-12-31: the list shows one kind)
    if self.selectedId then
        self:onNew()
        self:layout()
        return
    end
    -- a name nobody typed goes along with the purpose
    local name, p = self.nameEntry:getText(), T.zonePurpose(self:purpose())
    for _, q in ipairs(T.ZONE_PURPOSES) do
        if name == q.name and p then self.nameEntry:setText(p.name) break end
    end
    self:layout()
    self:refreshList()
end

-- The settings of a saved zone, or the defaults (nil).
function Panel:fillSettings(z)
    for _, row in ipairs(self.settingRows) do
        local v = z and z.purpose == row.purpose and z.settings and z.settings[row.setting.id] or nil
        v = math.floor(v or row.setting.default)
        if row.setting.tick then row.entry:setSelected(1, v == 1) else row.entry:setText(tostring(v)) end
    end
end

-- What was typed; nil and a message when something isn't a number within its limits.
function Panel:readSettings()
    local out, id = {}, self:purpose()
    for _, row in ipairs(self.settingRows) do
        if row.purpose == id then
            local s, v = row.setting, nil
            if s.tick then v = row.entry:isSelected(1) and 1 or 0 else v = tonumber(row.entry:getText()) end
            if v == nil or v ~= math.floor(v) or v < s.min or v > s.max then
                return nil, s.label .. ": a whole number from " .. s.min .. " to " .. s.max .. "."
            end
            out[s.id] = v
        end
    end
    return out
end

function Panel:button(x, y, w, label, fn)
    local b = ISButton:new(x, y, w, 26, label, self, fn)
    b:initialise()
    self:addChild(b)
    return b
end

function Panel:setStatus(text)
    self.status:setText(text or "")
    self.status:paginate()
end

function Panel:prerender()
    ISPanel.prerender(self)
    self:drawRect(0, 0, self.width, self.height, 0.9, 0.05, 0.04, 0.07)
    self:drawRectBorder(0, 0, self.width, self.height, 1, 0.62, 0.22, 0.86)
end

function Panel:clearDraft()
    self.map.fmgTitDPicking = false
    self.map.fmgTitDCorner1, self.map.fmgTitDCorner2, self.map.fmgTitDCursor = nil, nil, nil
end

function Panel:onPick()
    self:clearDraft()
    self.corner1, self.corner2 = nil, nil
    self.map.fmgTitDPicking = true
    self:setStatus("Click two opposite corners on the map.")
end

function Panel:onSave()
    if not self.corner1 or not self.corner2 then
        self:setStatus("Pick both corners first.")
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
    self.selectedId = nil
    self.corner1, self.corner2 = nil, nil
    self:clearDraft()
    -- the purpose stays as chosen: several zones of one kind are often drawn in a row
    self.nameEntry:setText(T.zonePurpose(self:purpose()).name)
    self:fillSettings(nil)
    self:refreshList()
    self:setStatus("New zone: pick 2 corners, name it, Save.")
end

function Panel:onDelete()
    if not self.selectedId then
        self:setStatus("Choose a saved zone first (list or click it on the map).")
        return
    end
    T.toServer("zoneDelete", { id = self.selectedId })
end

function Panel:onClose()
    self:clearDraft()
    self:setVisible(false)
end

function Panel:load(id)
    local z = self.zones[id]
    if not z then return end
    self.selectedId = id
    self:clearDraft()
    self.nameEntry:setText(z.name)
    for i = 1, #self.purposeCombo.options do
        if self.purposeCombo:getOptionData(i) == z.purpose then self.purposeCombo.selected = i end
    end
    self:fillSettings(z)
    self:layout()
    self.corner1, self.corner2 = { x = z.x1, y = z.y1 }, { x = z.x2, y = z.y2 }
    local p = T.zonePurpose(z.purpose)
    local there, waiting = 0, 0
    for _, s in pairs(z.spots or {}) do
        if s.w then waiting = waiting + 1 else there = there + 1 end
    end
    local spots = z.spots and p and p.spots and (" " .. string.format(p.spots, there, waiting)) or ""
    self:setStatus("Editing " .. z.name .. " (" .. (p and p.label or z.purpose) .. ", "
        .. (z.x2 - z.x1 + 1) .. " x " .. (z.y2 - z.y1 + 1) .. " tiles). Pick 2 corners to redraw it, Save to keep changes." .. spots .. (z.note and " " .. z.note or ""))
    self:refreshList()
end

function Panel:onZoneChosen(combo)
    local id = combo:getOptionData(combo.selected)
    if id then self:load(id) end
end

function Panel:refreshList()
    self.zoneCombo:clear()
    -- only the zones of the chosen purpose (owner, 2026-12-31)
    local ids, purpose = {}, self:purpose()
    for id, z in pairs(self.zones) do if z.purpose == purpose then ids[#ids + 1] = id end end
    self.zoneCombo:addOptionWithData(#ids > 0 and "Select a saved zone..." or "None of this kind yet", nil)
    local function number(id) return tonumber(id:match("%d+$")) or 0 end
    table.sort(ids, function(a, b) return number(a) < number(b) end)
    local sel = 1
    for _, id in ipairs(ids) do
        self.zoneCombo:addOptionWithData(self.zones[id].name .. " (" .. id .. ")", id)
        if id == self.selectedId then sel = #self.zoneCombo.options end
    end
    self.zoneCombo.selected = sel
    self:showInfo()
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

-- A zone's gravestones or Mimics: a full square is on the map, a hollow one appears when somebody comes near; the floor when it isn't 0.
local function drawSpots(map, z)
    for _, s in pairs(z.spots or {}) do
        local x, y = map.mapAPI:worldToUIX(s.x + 0.5, s.y + 0.5), map.mapAPI:worldToUIY(s.x + 0.5, s.y + 0.5)
        if not s.w then map:drawRect(x - 4, y - 4, 8, 8, 0.95, 0.1, 0.35, 0.45) end
        map:drawRectBorder(x - 4, y - 4, 8, 8, 1, 0, 0, 0)
        if s.z ~= 0 then map:drawText(tostring(math.floor(s.z)), x + 7, y - 8, 0, 0, 0, 1, UIFont.Small) end
    end
end

local function drawZones(map)
    if not panel or panel.map ~= map or not panel:isVisible() then return end
    for id, z in pairs(panel.zones) do
        local p = T.zonePurpose(z.purpose)
        drawRectOnMap(map, z, p and p.color or { 0.8, 0.8, 0.8 }, panel.selectedId == id, false)
        drawSpots(map, z)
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
    if panel and panel.map == map then
        panel:setVisible(true)
    else
        panel = Panel:new(map)
        panel:initialise()
        map:addChild(panel)
    end
    T.toServer("zoneList", {})
end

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
            self.fmgTitDClick = nil
            return true
        end
        self.fmgTitDClick = true
        return origDown(self, x, y)
    end

    ISWorldMap.onMouseUp = function(self, x, y)
        if self.fmgTitDPicking and panel and panel.map == self then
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
                panel:setStatus(string.format("Rectangle %d,%d to %d,%d (%d x %d tiles). Name it and Save.",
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
        panel:refreshList()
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

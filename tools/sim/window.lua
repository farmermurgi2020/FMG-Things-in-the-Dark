-- The mod's own windows, without the game: the Zone Manager and the protection after an Angel's grab. Run by tools/sim/run.sh (part "window").
-- PART "draw-<name>" prints the draw calls of one state instead; tools/sim/window.sh paints them as a picture.
local realPrint, logs, checks, fails = print, {}, 0, 0
print = function(s) logs[#logs + 1] = tostring(s) end
local function check(ok, what) checks = checks + 1 if not ok then fails = fails + 1 realPrint("  FAIL " .. what) end end

local NOW, FONT = 1000000, PART == "draw-large" and 3 or 1
local PX = ({ 16, 19, 26 })[FONT]
isServer = function() return false end
isClient = function() return false end
getTimestampMs = function() return NOW end
ZombRand = function(a, b) return b and a or 0 end
ZombRandFloat = function(a) return a end
Events = setmetatable({}, { __index = function(t, k) local e = { Add = function(f) t["_" .. k] = f end } rawset(t, k, e) return e end })
UIFont = { Small = 1, Medium = 2, Large = 3 }
IsoFlagType, CharacterStat = {}, { HUNGER = 1, THIRST = 2 }
SandboxVars = { FMGThingsInTheDark = { ProtectSeconds = 5 } }
getSandboxOptions = function() return { getOptionByName = function() return nil end } end
getCore = function() return { getOptionFontSizeReal = function() return FONT end, getScreenWidth = function() return 1920 end, getScreenHeight = function() return 1080 end, getZoom = function() return 2 end } end
local function high(f) return f * 4 + PX - 2 end
getTextManager = function() return { getFontHeight = function(_, f) return high(f) end, MeasureStringX = function(_, f, s) return math.floor(#s * high(f) * 0.38) end } end
getTexture = function(p) return { path = p } end
local me = { x = 100, y = 100, outline = false }
function me:getX() return self.x end function me:getY() return self.y end function me:isDead() return self.dead == true end
function me:setOutlineHighlight(on) self.outline = on end function me:setOutlineHighlightCol(r, g, b) self.col = r + g + b end
function me:setZombiesDontAttack(on) self.safe = on end function me:getEmitter() return nil end
function me:isBumped() return self.down == 1 end function me:isOnFloor() return self.down == 2 end function me:isKnockedDown() return false end
function me:getCurrentActionContextStateName() return self.down == 3 and "getup" or "idle" end
isoToScreenX, isoToScreenY = function(_, x) return x * 10 end, function(_, _, y) return y * 5 end
setmetatable(me, { __index = function() return function() end end })
local other = setmetatable({ outline = false }, { __index = me })
getSpecificPlayer = function(n) return n == 0 and me or nil end
getPlayerByOnlineID = function(id) return id == 7 and other or nil end

-- the game's window classes, as far as the mod uses them
local draws, offX, offY = {}, 0, 0
local mouse = { x = -1, y = -1 }
local function out(...) draws[#draws + 1] = table.concat({ ... }, "\t") end
ISUIElement = {}
ISUIElement.__index = ISUIElement
function ISUIElement:derive(name) local c = { Type = name } c.__index = c return setmetatable(c, { __index = self }) end
function ISUIElement:new(x, y, w, h) return setmetatable({ x = x, y = y, width = w, height = h, children = {}, shown = true }, self) end
function ISUIElement:initialise() end
function ISUIElement:instantiate() if self.javaObject == nil then self.javaObject = { setConsumeMouseEvents = function() end } if self.createChildren then self:createChildren() end end end
function ISUIElement:addToUIManager() self:instantiate() self.up = true end
function ISUIElement:removeFromUIManager() self.up = false end
function ISUIElement:setAlwaysOnTop() end
function ISUIElement:bringToTop() self.raised = (self.raised or 0) + 1 end
function ISUIElement:setVisible(v) self.shown = v end
function ISUIElement:isVisible() return self.shown end
ISUIElement.getIsVisible = ISUIElement.isVisible
function ISUIElement:addChild(c) c.parent = self self.children[#self.children + 1] = c end
function ISUIElement:setX(v) self.x = v end function ISUIElement:setY(v) self.y = v end function ISUIElement:getX() return self.x end function ISUIElement:getY() return self.y end
function ISUIElement:setWidth(v) self.width = v end function ISUIElement:setHeight(v) self.height = v end
function ISUIElement:getMouseX() return mouse.x end function ISUIElement:getMouseY() return mouse.y end
function ISUIElement:drawRect(x, y, w, h, a, r, g, b) out("rect", x + offX, y + offY, w, h, a, r, g, b) end
function ISUIElement:drawRectBorder(x, y, w, h, a, r, g, b) out("border", x + offX, y + offY, w, h, a, r, g, b) end
local function words(how) return function(_, s, x, y, r, g, b, a, font) out(how, x + offX, y + offY, high(font), 0, a, r, g, b, s) end end
ISUIElement.drawText, ISUIElement.drawTextCentre, ISUIElement.drawTextRight = words("left"), words("centre"), words("right")
function ISUIElement:drawTextureScaled(t, x, y, w, h, a) out("image", x + offX, y + offY, w, h, a, 1, 1, 1, t.path) end
function ISUIElement:setStencilRect(x, y, w, h) out("clip", x + offX, y + offY, w, h) end
function ISUIElement:clearStencilRect() out("unclip", 0, 0, 0, 0) end
function ISUIElement:drawPolygon() end
function ISUIElement:onMouseDown() self.moving = true end
function ISUIElement:onMouseUp() self.moving = false end
ISUIElement.onMouseUpOutside = ISUIElement.onMouseUp
ISPanel = ISUIElement:derive("ISPanel")
ISTextEntryBox = ISPanel:derive("ISTextEntryBox")
function ISTextEntryBox:new(t, x, y, w, h) local o = ISPanel.new(self, x, y, w, h) o.t = t return o end
function ISTextEntryBox:setText(t) assert(self.javaObject, "not instantiated") self.t = t end
function ISTextEntryBox:getText() return self.t end
function ISTextEntryBox:setOnlyNumbers() end
function ISTextEntryBox:draw()
    local b, l = self.backgroundColor, self.borderColor
    self:drawRect(self.x, self.y, self.width, self.height, 1, b.r, b.g, b.b) self:drawRectBorder(self.x, self.y, self.width, self.height, 1, l.r, l.g, l.b)
    self:drawText(self.t, self.x + 5, self.y + (self.height - high(1)) / 2, 1, 1, 1, 1, 1)
end
local menu = {}
ISContextMenu = { get = function() return { addOption = function(_, label, target, fn) menu = { label = label, go = function() fn(target) end } end } end }
ISWorldMap = ISPanel:derive("ISWorldMap")
local closed, under = 0, 0
ISWorldMap.onMouseMove, ISWorldMap.prerender = function() end, function() end
ISWorldMap.onMouseDown, ISWorldMap.onMouseUp = function() under = under + 1 return true end, function() return true end
ISWorldMap.onRightMouseUp = function() ISContextMenu.get() end
ISWorldMap.close = function(self) closed = closed + 1 self:setVisible(false) self:removeFromUIManager() end
require = function() end

runFile("shared/FMGThingsInTheDark.lua")
runFile("shared/FMGThingsInTheDarkTiming.lua")
FMGThingsInTheDark.MimicProbe = {}
runFile("shared/FMGThingsInTheDarkMimicProbeZones.lua")
runFile("client/FMGThingsInTheDarkGrabFX.lua")
runFile("client/FMGThingsInTheDarkKit.lua")
runFile("client/FMGThingsInTheDarkZoneManager.lua")
local T = FMGThingsInTheDark
local C, K = T.Client, T.Client.Kit
local S = K.S
local sent = {}
T.toServer = function(c, a) sent[#sent + 1] = { c = c, a = a } end
local function last() return sent[#sent] or {} end

local map = ISWorldMap:new(0, 0, 1920, 1080)
map.mapAPI = { worldToUIX = function(_, x) return (x - 12000) * 2 + 700 end, worldToUIY = function(_, _, y) return (y - 7000) * 2 + 60 end,
    uiToWorldX = function(_, x) return (x - 700) / 2 + 12000 end, uiToWorldY = function(_, _, y) return (y - 60) / 2 + 7000 end }
map.javaObject = { DrawLine = function(_, _, x1, y1, x2, y2, w, r, g, b, a) out("line", x1, y1, x2, y2, a, r, g, b, w) end }
function map:drawPolygon(_, x1, y1, _, _, x3, y3, _, _, r, g, b, a) out("rect", x1, y1, x3 - x1, y3 - y1, a, r, g, b) end
Events._OnGameStart()
map:onRightMouseUp(5, 5)
check(menu.label == "Things In The Dark Zone Manager", "the map's menu has the option")
menu.go()
local w = C.ZoneManager.current()
local ZONES = {
    ASZ1 = { name = "Muldraugh cemetery", purpose = "angelSpawn", x1 = 12030, y1 = 7040, x2 = 12130, y2 = 7120, by = "Ann", saved = "2027-01-01", editor = "Bob", settings = { basement = 25, max = 4 },
        spots = { { x = 12050, y = 7060, z = 0 }, { x = 12090, y = 7100, z = -1, w = true } } },
    ASZ10 = { name = "West Point, the old church and its big field", purpose = "angelSpawn", x1 = 12200, y1 = 7300, x2 = 12215, y2 = 7310 }, ASZ2 = { name = "Louisville", purpose = "angelSpawn", x1 = 12300, y1 = 7300, x2 = 12330, y2 = 7330 },
    MSZ1 = { name = "Hotel", purpose = "mimicSpawn", x1 = 12180, y1 = 7050, x2 = 12300, y2 = 7150, settings = { chance = 100, max = 2, copies = 1 }, note = "Mimics are out only from 22:00 to 04:00.",
        by = "Ann", saved = "2027-01-01", editor = "Ann", spots = { { x = 12200, y = 7070, z = 1 }, { x = 12260, y = 7120, z = 2, w = true } } },
}
local function frame()
    draws = {}
    map:prerender()
    offX, offY = w.x, w.y
    w:prerender()
    for _, c in ipairs(w.children) do if c.shown then c:draw() end end
    w:render()
    offX, offY = 0, 0
end
local function said(text) for _, d in ipairs(draws) do if string.find(d, text, 1, true) then return true end end return false end
-- clicks the middle of the button, tab or row with that text
local function click(text)
    frame()
    for _, d in ipairs(draws) do
        local how, x, y, _, _, _, _, _, _, s = string.match(d, "^(%a+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t(.*)$")
        if s == text and (how == "left" or how == "centre") then
            w:onMouseDown(tonumber(x) - w.x + 2, tonumber(y) - w.y + 4) w:onMouseUp(0, 0)
            frame()
            return true
        end
    end
    check(false, "nothing to click: " .. text)
end
if string.sub(PART or "", 1, 5) == "draw-" then
    C.ZoneManager.onCommand("zones", { zones = ZONES })
    if PART == "draw-new" then click("Angel Spawn") elseif PART == "draw-pick" then click("Draw on the map") else click(PART == "draw-angel" and "Angel Spawn" or "Mimic Spawn") w:load(PART == "draw-angel" and "ASZ1" or "MSZ1") end
    if PART == "draw-new" then mouse = { x = 420, y = 190 } end
    frame()
    for _, d in ipairs(draws) do realPrint("DRAW\t" .. d) end
    return 0
end

check(last().c == "zoneList" and w.up and w.parent == nil and w.raised == 1, "the window lies above the map, not in it")
frame() check(said("None of this kind yet") and said("not drawn yet"), "an empty list")
C.ZoneManager.onCommand("zones", { zones = {} }) check(string.find(w.status, "No zones yet"), "no zones: it says so")
C.ZoneManager.onCommand("zones", { zones = ZONES })
-- kinds and the list
check(#w:listOf("angelSpawn") == 3 and w:listOf("angelSpawn")[2] == "ASZ2" and w:listOf("angelSpawn")[3] == "ASZ10", "one kind only, in order")
click("Angel Spawn") check(w.kind == "angelSpawn" and w.nameEntry:getText() == "Angel spawn zone" and said("Maximum gravestones"), "a tab: its name and settings")
click("Muldraugh cemetery")
check(w.selectedId == "ASZ1" and w.nameEntry:getText() == "Muldraugh cemetery" and w.entries["angelSpawn.max"]:getText() == "4" and w.entries["angelSpawn.basement"]:getText() == "25", "a click on a row opens that zone")
check(said("1 on the map") and said("1 waiting") and said("Created by Ann") and said("Last saved 2027-01-01 by Bob") and said("101 x 81 tiles, from 12030,7040"), "with its Angels, and by whom")
check(w.entries["angelSpawn.max"].shown and not w.entries["mimicSpawn.max"].shown, "only its own boxes show")
w:load("ASZ2") frame() check(said("Created by (not recorded)") and said("0 waiting"), "an old one: not recorded")
-- saving
w:load("ASZ1") w.entries["angelSpawn.max"]:setText("21") local n = #sent click("Save changes") check(#sent == n and string.find(w.status, "from 0 to 20"), "a wrong number isn't sent")
w.entries["angelSpawn.max"]:setText("7") w.nameEntry:setText("New name") click("Save changes")
check(last().c == "zoneSave" and last().a.id == "ASZ1" and last().a.settings.max == 7 and last().a.settings.basement == 25 and last().a.name == "New name" and last().a.x2 == 12130, "saved with what was typed")
check(w.status == "Saving...", "it says it is saving")
C.ZoneManager.onCommand("zoneResult", { ok = true, id = "ASZ1", message = "Saved." }) C.ZoneManager.onCommand("zones", { zones = ZONES }) check(w.status == "Saved.", "the answer stays when the list comes")
local realSend = T.toServer T.toServer = function() w:setStatus("Saved test.") end w:onSave() check(w.status == "Saved test.", "single player: the answer inside the call stays") T.toServer = realSend
-- deleting asks once more
n = #sent click("Delete") check(#sent == n and said("Yes, delete it"), "delete asks first") click("Yes, delete it") check(last().c == "zoneDelete" and last().a.id == "ASZ1", "then it goes")
n = #sent click("Delete") w:load("ASZ2") frame() check(#sent == n and said("Delete"), "another zone: asked anew") 
-- another kind with a saved zone open starts a new one; a name you typed stays
click("Mimic Spawn") check(w.selectedId == nil and w.corner1 == nil and w.nameEntry:getText() == "Mimic spawn zone", "another kind: a new zone")
w.nameEntry:setText("Mine") w.corner1, w.corner2 = { x = 5, y = 6 }, { x = 1, y = 2 } click("Mimic Haunt") check(w.nameEntry:getText() == "Mine" and w.corner1 ~= nil, "a name you typed and the drawn area stay")
-- the switch
click("Mimic Spawn") click("Hotel")
check(w.ticks["mimicSpawn.copies"] == true, "a tick is read from the zone")
for _, q in ipairs(w.hits) do if q.arg == "mimicSpawn.copies" then w:onMouseDown((q.x + 3) * S, (q.y + 3) * S) break end end
click("Save changes") check(last().a.settings.copies == 0 and last().a.settings.chance == 100, "the switch goes off and is saved")
-- drawing on the map: only a strip, and a way back
local full = w.height
click("Draw it again") check(map.fmgTitDPicking == true and w.height < full / 3 and said("Cancel") and not w.nameEntry.shown, "while drawing only a strip stays")
click("Cancel") check(not map.fmgTitDPicking and w.corner1.x == 12180 and w.height == full and w.nameEntry.shown, "cancel: the old area is back")
click("Draw it again") map:onMouseUp(640, 90) check(w.corner1 == nil and map.fmgTitDPicking, "the button's own release over the map is no corner (NT2)")
map:onMouseDown(800, 160) map:onMouseUp(800, 160) check(w.corner1 ~= nil and w.corner2 == nil, "the first click: one corner only") map:onMouseUp(5, 5) check(w.corner2 == nil, "a release without a press counts for nothing")
map:onMouseDown(900, 260) map:onMouseUp(900, 260)
check(w.corner1.x == 12050 and w.corner2.x == 12100 and w.corner2.y == 7100 and not map.fmgTitDPicking, "two clicks draw it") frame() check(said("51 x 51 tiles"), "and the window shows it")
-- the map: a click on a zone opens it; the window comes up again above whatever another mod raised
local up = w.raised map:onMouseDown(770, 150) check(w.raised == up + 1 and under == 1, "a click on the map raises the window again")
map:onMouseUp(770, 150) check(w.selectedId == "ASZ1" and w.kind == "angelSpawn", "and opens the zone under it")
-- faces: framed on the map, see-through while it waits
frame() local framed, faint = 0, 0
for _, d in ipairs(draws) do if string.find(d, "fmg_titd_zones/", 1, true) then if string.find(d, "\t0.55\t", 1, true) then faint = faint + 1 else framed = framed + 1 end end end
check(framed == 3 and faint == 3, "a face for every Angel and Mimic and two in the window: " .. framed .. ", " .. faint)
-- moving it, and closing
w:onMouseDown(300 * S, 15 * S) check(not w.moving, "a tab isn't a handle") w:onMouseDown(300 * S, 400 * S) check(not w.moving, "nor the middle")
w:onMouseDown(3, 3) check(w.moving, "the bar moves it") w:onMouseUp(3, 3)
w.x = 400 map:close() check(closed == 1 and not w.up and not w.shown, "the map closes the window with it")
map:setVisible(true) menu.go() check(w.up and w.shown and w.x == 400, "open again, where it was")
map:setVisible(false) frame() check(not w.up, "a map closed some other way: the window goes too") map:setVisible(true) menu.go()
for _, q in ipairs(w.hits) do if q.fn == C.ZoneManager.Panel.onClose then w:onMouseDown((q.x + 5) * S, (q.y + 5) * S) break end end check(not w.up and map.shown, "its own cross leaves the map open")

-- Protected after the landing (owner, 2027-01-01) ---------------------------------------------------------
local G = C.Grab
local function tick(ms) for _ = 1, ms / 50 do NOW = NOW + 50 Events._OnTick() end end
local function badge() draws = {} G.badge:render() return draws end
T.cfg = function(k) return SandboxVars.FMGThingsInTheDark[k] or 0 end
CharacterStat, T.raiseStat = {}, function() end
ISTimedActionQueue = nil
G.start() tick(1000) G.landed = true tick(5000)
check(G.phase == nil and me.safe == true and G.badge ~= nil and me.outline == true and me.col == 3, "landed: a white outline")
badge() check(#draws == 0, "no number before the first step")
for down = 1, 3 do me.down = down me.x = me.x + 0.9 tick(500) check(G.left() == nil, "falling, lying, getting up: it doesn't count yet, " .. down) end me.down = nil
tick(20000) check(me.outline and G.left() == nil, "however long you stand there")
me.x = me.x + 1 tick(50) check(G.left() > 4900, "the first step starts it") badge() check(#draws == 1 and said("\t1\t0\t0\t5s") and said("left\t" .. me.x * 10 + 15 .. "\t" .. me.y * 5 - 10), "a red 5 beside you, nothing else: " .. tostring(draws[1]))
tick(3000) badge() check(said("\t2s") and me.outline, "3 seconds later: 2")
local on, off = 0, 0 tick(600) for _ = 1, 20 do tick(50) if me.outline then on = on + 1 else off = off + 1 end end check(on > 4 and off > 4, "the last moments blink: " .. on .. ", " .. off)
tick(500) check(G.protect == nil and G.badge == nil and me.outline == false and me.safe == false and last().c == "protectEnd", "over: no outline, no countdown, zombies see you")
G.start() tick(1000) G.landed = true tick(5000) me.down = 2 tick(21000) me.x = me.x + 1 tick(50) check(G.left() ~= nil, "the game never says you are up: after 20 s a step counts anyway") me.down = nil me.dead = true tick(100) check(G.badge == nil and me.outline == false, "dead: nothing stays") me.dead = nil
G.other(7, true) tick(100) check(other.outline == true, "another player's outline shows") G.other(7, false) tick(100) check(other.outline == false, "and goes")

for _, l in ipairs(logs) do if string.find(l, "error") or string.find(l, "failed") or string.find(l, "closed after") then check(false, "log: " .. l) end end
realPrint(checks .. " checks, " .. fails .. " failed")
return fails

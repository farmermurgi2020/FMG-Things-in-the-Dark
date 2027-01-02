-- FMG Things in the Dark: what the caught player sees and hears.
-- Glitch (0.8 s) -> the Angel GIF on a bad black-and-white TV under see-through static (at least 5 s, until the landing is good) -> prone at the new spot, sounds
-- fade out. Electronic glitch 1-4 and jumpscare roar 1-4 loop in random order meanwhile. Then zombies
-- ignore the player while they stand still, and for 5 s after they start moving. Meanwhile they have a white outline, which every player sees,
-- and a countdown beside them that starts with the first step once they are on their feet again (owner, 2027-01-01).
if isServer() then return end

require "ISUI/ISUIElement"

local T = FMGThingsInTheDark
T.Client = T.Client or {}
local C = T.Client
local G = {}
C.Grab = G

G.GLITCH_MS = 800
G.STATIC_MS = 5000
G.GIVE_UP_MS = 30000
G.FADE_MS = 3000
G.LAND_WAIT_MS = 6000
G.VOLUME = 0.9

-- Overlay -------------------------------------------------------------------------------------------
local Overlay = ISUIElement:derive("FMGTitDGrabOverlay")

function Overlay:new()
    local core = getCore()
    local o = ISUIElement.new(self, 0, 0, core:getScreenWidth(), core:getScreenHeight())
    o.anchorRight, o.anchorBottom = true, true
    return o
end

local GLITCH_COLOURS = { { 1, 0, 0.2 }, { 0, 1, 1 }, { 1, 1, 1 }, { 0, 0, 0 }, { 0.3, 0.3, 1 } }

-- RM-11 (owner, 2026-12-20): the owner's Weeping Angel GIF plays behind the static like a black-and-white TV with a
-- bad signal: rows jump sideways, tears, vertical slips, scanlines, see-through static on top. The game can't play a
-- GIF, so its 17 frames ship as greyscale PNGs (media/textures/FMGTitD/angel_00..16.png, 500x300). The GIF holds 4
-- poses 10 s each with short flicker frames between; the static lasts about 5 s, so each pose is held POSE_MS and the
-- GIF's own flicker frames lead to the next: weeping -> arms out -> face close -> scream (lands as the screen ends).
G.TEX_W, G.TEX_H = 500, 300
G.POSE_MS = 1100
G.FLICK_MS = 60
G.ANGEL_ALPHA = 0.85
local SEQ, SEQ_MS = {}, 0
local function seq(f, flick)
    local ms = flick and G.FLICK_MS or G.POSE_MS
    SEQ[#SEQ + 1] = { f = f, ms = ms, flick = flick }
    SEQ_MS = SEQ_MS + ms
end
seq(0)
for f = 1, 4 do seq(f, true) end
seq(5)
for f = 6, 9 do seq(f, true) end
seq(10)
for f = 11, 13 do seq(f, true) end
seq(14)
for f = 15, 16 do seq(f, true) end   -- flicker back to the first pose if the static runs long (landing not ready)

local function frameAt(ms)
    ms = math.max(0, ms) % SEQ_MS
    for _, e in ipairs(SEQ) do
        if ms < e.ms then return e end
        ms = ms - e.ms
    end
    return SEQ[1]
end

G.tex = {}
local function angelTex(f)
    local tex = G.tex[f]
    if tex == nil then
        tex = getTexture(string.format("media/textures/FMGTitD/angel_%02d.png", f)) or false
        G.tex[f] = tex
        if not tex then T.log("grab screen: Angel frame " .. f .. " is missing (media/textures/FMGTitD)") end
    end
    return tex or nil
end

-- Tears (a band of rows shoved sideways) and vertical slips come and go on their own timers.
local function updateSignal(now)
    if G.tear and now >= G.tear.untilMs then G.tear = nil end
    if now >= (G.nextTear or 0) then
        local y0 = ZombRand(G.TEX_H - 20)
        G.tear = { y0 = y0, y1 = y0 + ZombRand(10, 80), dx = (ZombRand(2) == 0 and -1 or 1) * ZombRand(15, 90),
            untilMs = now + ZombRand(60, 180) }
        G.nextTear = now + ZombRand(250, 900)
    end
    if G.slip and now >= G.slip.untilMs then G.slip = nil end
    if now >= (G.nextSlip or 0) then
        G.slip = { dy = (ZombRand(2) == 0 and -1 or 1) * ZombRand(20, 70), untilMs = now + ZombRand(80, 150) }
        G.nextSlip = now + ZombRand(1500, 3000)
    end
end

-- One frame, scaled to cover the screen, drawn in strips of rows that each jitter sideways.
local function drawAngel(self, w, h, e, alpha)
    local tex = angelTex(e.f)
    if tex == nil then return end
    local tw, th = G.TEX_W, G.TEX_H
    local s = math.max(w / tw, h / th)
    local dw, dh = tw * s, th * s
    local ox, oy = (w - dw) / 2, (h - dh) / 2
    if G.slip then oy = oy + G.slip.dy end
    local bright = ZombRandFloat(0.8, 1.0)
    local strip = 6
    for sy = 0, th - 1, strip do
        local sh = math.min(strip, th - sy)
        local dx = (ZombRand(5) - 2) * s * 0.5
        if G.tear and sy >= G.tear.y0 and sy < G.tear.y1 then dx = dx + G.tear.dx end
        if e.flick and ZombRand(4) == 0 then dx = dx + ZombRand(121) - 60 end
        self:drawSubTexture(tex, 0, sy, tw, sh, ox + dx, oy + sy * s, dw, sh * s, alpha, bright, bright, bright)
    end
end

function Overlay:render()
    local w, h = self.width, self.height
    local now = T.now()
    local t = now - (G.t0 or 0)
    updateSignal(now)
    if G.phase == "glitch" then
        local k = math.min(1, t / G.GLITCH_MS)
        for _ = 1, math.floor(8 + 50 * k) do
            local c = GLITCH_COLOURS[ZombRand(#GLITCH_COLOURS) + 1]
            local y = ZombRand(h)
            local bh = ZombRand(2, 10 + math.floor(40 * k))
            local x = ZombRand(-math.floor(w * 0.2), math.floor(w * 0.2))
            self:drawRect(x, y, w, bh, 0.25 + 0.6 * k, c[1], c[2], c[3])
        end
        if k > 0.5 then
            self:drawRect(0, 0, w, h, (k - 0.5) * 1.6, 0.06, 0.06, 0.06)
            -- the first pose fades up through the glitch
            drawAngel(self, w, h, { f = 0, flick = true }, (k - 0.5) * 1.2)
        end
    elseif G.phase == "static" then
        self:drawRect(0, 0, w, h, 1, 0, 0, 0)
        local e = frameAt(t - G.GLITCH_MS)
        drawAngel(self, w, h, e, G.ANGEL_ALPHA)
        -- see-through static and scanlines over the picture
        local row = 4
        for y = 0, h, row do
            local g = ZombRandFloat(0.08, 0.55)
            self:drawRect(0, y, w, row, 0.3, g, g, g)
            self:drawRect(0, y, w, 1, 0.35, 0, 0, 0)
            for _ = 1, 2 do
                local b = ZombRandFloat(0.5, 1.0)
                self:drawRect(ZombRand(w), y, ZombRand(20, 260), row, 0.5, b, b, b)
            end
        end
        -- a slow rolling band, like a badly tuned set; a faint flash on the flicker frames
        local band = (t / 6) % (h + 120) - 120
        self:drawRect(0, band, w, 60, 0.2, 1, 1, 1)
        if e.flick then self:drawRect(0, 0, w, h, 0.12, 1, 1, 1) end
    end
end

local function showOverlay()
    if G.overlay then return end
    local o = Overlay:new()
    o:initialise()
    o:addToUIManager()
    o:setAlwaysOnTop(true)
    G.overlay = o
end

local function hideOverlay()
    if G.overlay then
        G.overlay:removeFromUIManager()
        G.overlay = nil
    end
end

-- Sound loop ------------------------------------------------------------------------------------------
local function soundTick(player)
    if not G.soundOn then return end
    local em = player:getEmitter()
    if em == nil then return end
    local vol = G.VOLUME
    if G.fadeT0 then
        vol = G.VOLUME * (1 - (T.now() - G.fadeT0) / G.FADE_MS)
        if vol <= 0 then
            if G.ref and G.ref ~= 0 then em:stopSound(G.ref) end
            G.ref, G.soundOn, G.fadeT0 = nil, false, nil
            return
        end
    end
    if G.ref == nil or G.ref == 0 or not em:isPlaying(G.ref) then
        local list = T.Angel.grabSounds
        G.ref = em:playSoundImpl(list[ZombRand(#list) + 1], nil)
    end
    if G.ref and G.ref ~= 0 then em:setVolume(G.ref, math.max(0, vol)) end
end

-- Landing ------------------------------------------------------------------------------------------------
local function goodSquare(sq)
    if sq == nil then return false, "not loaded" end
    if sq:getProperties():has(IsoFlagType.water) then return false, "water" end
    if sq:getFloor() == nil then return false, "no floor" end
    if not sq:isFree(false) then return false, "blocked" end
    return true, "ok"
end

local function knockProne(player)
    pcall(function()
        player:setBumpType("stagger")
        player:setBumpFall(true)
        player:setBumpFallType("pushedFront")
    end)
end

function G.start()
    local player = getSpecificPlayer(0)
    if player == nil then return end
    G.t0, G.phase, G.landed, G.target, G.fadeT0 = T.now(), "glitch", false, nil, nil
    G.soundOn, G.ref = true, nil
    G.stopProtected(player)
    G.tear, G.slip, G.nextTear, G.nextSlip = nil, nil, nil, nil
    for f = 0, 16 do angelTex(f) end   -- load every frame now, not mid-screen
    showOverlay()
end

-- In multiplayer only the player's own game can move them: a server teleport doesn't reach it, so the landing square
-- never loaded and every spot was refused as "not loaded" (hosted test, 2026-12-20: the grab screen never ended).
-- Move here, the way vanilla's own teleports do (getPlayer():teleportTo, client/DebugUIs/DebugContextMenu.lua).
local function moveSelf(player, x, y, z)
    if ISTimedActionQueue ~= nil then pcall(function() ISTimedActionQueue.clear(player) end) end
    local cx, cy = x + 0.5, y + 0.5
    player:teleportTo(cx, cy, z)
    pcall(function()
        player:setX(cx)
        player:setY(cy)
        player:setLastX(cx)
        player:setLastY(cy)
    end)
end

function G.land(args)
    if G.phase == nil then return end
    local player = getSpecificPlayer(0)
    if player and isClient() then moveSelf(player, args.x, args.y, args.z or 0) end
    G.target = { x = args.x, y = args.y, z = args.z or 0, try = args.try, last = args.last, t0 = T.now() }
end

-- Protected -------------------------------------------------------------------------------------------
-- The outline is the game's own (as vanilla's client/DebugUIs/ISDebugAnimationTextUI.lua sets it on a character); set again every tick, as the
-- game clears it when something else was outlined. It blinks for the last 1.5 s.
G.BLINK_MS = 1500
G.others = {}            -- online id -> true: other players who are protected now
local function outline(p, on, left)
    if on and left and left < G.BLINK_MS and math.floor(left / 150) % 2 == 1 then on = false end
    if on then p:setOutlineHighlightCol(1, 1, 1, 1) end
    p:setOutlineHighlight(on)
end
function G.other(id, on)
    if type(id) ~= "number" then return end
    if on then G.others[id] = true return end
    G.others[id] = nil
    local p = getPlayerByOnlineID(id)
    if p then outline(p, false) end
end

-- Ms left, nil when the player hasn't moved yet.
function G.left()
    local p = G.protect
    if p == nil or p.movingAt == nil then return nil end
    return math.max(0, T.cfg("ProtectSeconds") * 1000 - (T.now() - p.movingAt))
end

-- Looks like the login protection of the Safe User Login mod (owner, 2027-01-01): a red number beside the character, nothing before it counts.
local Badge = ISUIElement:derive("FMGTitDProtectedBadge")
function Badge:new()
    local o = ISUIElement.new(self, 0, 0, 1, 1)
    return o
end
function Badge:render()
    local left, me = G.left(), getSpecificPlayer(0)
    if left == nil or me == nil then return end
    local x, y, z, zoom = me:getX(), me:getY(), me:getZ(), getCore():getZoom(0)
    self:drawText(math.ceil(left / 1000) .. "s", isoToScreenX(0, x, y, z) + 30 / zoom, isoToScreenY(0, x, y, z) - 20 / zoom, 1, 0, 0, 1, UIFont.Large)
end

local function stopProtected(player)
    G.protect = nil
    if player then outline(player, false) end
    if G.badge then
        G.badge:removeFromUIManager()
        G.badge = nil
    end
end

G.stopProtected = stopProtected

local function startProtected(player)
    G.protect = { x = player:getX(), y = player:getY(), movingAt = nil, t0 = T.now() }
    if G.badge == nil then
        G.badge = Badge:new()
        G.badge:initialise()
        G.badge:addToUIManager()
        G.badge.javaObject:setConsumeMouseEvents(false)
    end
end

local function finish(player)
    hideOverlay()
    G.phase = nil
    G.fadeT0 = T.now()
    knockProne(player)
    T.raiseStat(player, CharacterStat.HUNGER, T.cfg("HungerLevel"))
    T.raiseStat(player, CharacterStat.THIRST, T.cfg("ThirstLevel"))
    player:setZombiesDontAttack(true)
    startProtected(player)
end

local function checkLanding(player)
    local tg = G.target
    if tg == nil or T.now() - tg.t0 < 300 then return end
    local cell = getCell()
    local sq = cell and cell:getGridSquare(tg.x, tg.y, tg.z) or nil
    if sq == nil and T.now() - tg.t0 < G.LAND_WAIT_MS then return end
    local ok, why = goodSquare(sq)
    if tg.last then ok = true end
    G.target = nil
    G.landed = ok
    T.toServer("grabResult", { ok = ok, why = why, try = tg.try })
end

-- Still falling, lying there or getting up: the fall alone slides them more than half a tile (test NT4).
G.DOWN_MOST_MS = 20000          -- should the game never say that they are up
local function isDown(player)
    if T.now() - G.protect.t0 > G.DOWN_MOST_MS then return false end
    local s = string.lower(tostring(player:getCurrentActionContextStateName()))
    return player:isBumped() or player:isOnFloor() or player:isKnockedDown() or s == "bumped" or s == "onground" or string.find(s, "getup", 1, true) ~= nil
end

local function protectTick(player)
    local p = G.protect
    if p == nil then return end
    if player:isDead() then return stopProtected(player) end
    outline(player, true, G.left())
    if p.movingAt == nil then
        if isDown(player) then p.x, p.y = player:getX(), player:getY()
        elseif T.dist(player:getX(), player:getY(), p.x, p.y) > 0.5 then p.movingAt = T.now() end
        return
    end
    if T.now() - p.movingAt >= T.cfg("ProtectSeconds") * 1000 then
        stopProtected(player)
        player:setZombiesDontAttack(false)
        T.toServer("protectEnd", {})
    end
end

Events.OnTick.Add(function()
    for id in pairs(G.others) do
        local p = getPlayerByOnlineID(id)
        if p and not p:isDead() then outline(p, true) end
    end
    if G.phase == nil and not G.soundOn and G.protect == nil then return end
    local player = getSpecificPlayer(0)
    if player == nil then return end
    local ok, err = pcall(function()
        local t = T.now() - G.t0
        if G.phase == "glitch" and t >= G.GLITCH_MS then G.phase = "static" end
        if G.phase == "static" then
            checkLanding(player)
            if (G.landed and t >= G.STATIC_MS) or t >= G.GIVE_UP_MS then finish(player) end
        end
        soundTick(player)
        protectTick(player)
    end)
    if not ok then T.log("grab FX error: " .. tostring(err)) end
end)

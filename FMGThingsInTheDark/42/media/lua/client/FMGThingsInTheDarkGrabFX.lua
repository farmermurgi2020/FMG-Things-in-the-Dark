-- FMG Things in the Dark: what the caught player sees and hears.
-- Glitch (0.8 s) -> full static (at least 5 s, until the landing is good) -> prone at the new spot, sounds
-- fade out. Electronic glitch 1-4 and jumpscare roar 1-4 loop in random order meanwhile. Then zombies
-- ignore the player while they stand still, and for 5 s after they start moving.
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

function Overlay:render()
    local w, h = self.width, self.height
    local t = T.now() - (G.t0 or 0)
    if G.phase == "glitch" then
        local k = math.min(1, t / G.GLITCH_MS)
        for _ = 1, math.floor(8 + 50 * k) do
            local c = GLITCH_COLOURS[ZombRand(#GLITCH_COLOURS) + 1]
            local y = ZombRand(h)
            local bh = ZombRand(2, 10 + math.floor(40 * k))
            local x = ZombRand(-math.floor(w * 0.2), math.floor(w * 0.2))
            self:drawRect(x, y, w, bh, 0.25 + 0.6 * k, c[1], c[2], c[3])
        end
        if k > 0.5 then self:drawRect(0, 0, w, h, (k - 0.5) * 1.6, 0.06, 0.06, 0.06) end
    elseif G.phase == "static" then
        self:drawRect(0, 0, w, h, 1, 0.07, 0.07, 0.07)
        local row = 4
        for y = 0, h, row do
            local g = ZombRandFloat(0.08, 0.55)
            self:drawRect(0, y, w, row, 1, g, g, g)
            for _ = 1, 2 do
                local b = ZombRandFloat(0.5, 1.0)
                self:drawRect(ZombRand(w), y, ZombRand(20, 260), row, 1, b, b, b)
            end
        end
        -- a slow rolling band, like a badly tuned set
        local band = (t / 6) % (h + 120) - 120
        self:drawRect(0, band, w, 60, 0.25, 1, 1, 1)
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
    G.protect = nil
    showOverlay()
end

function G.land(args)
    if G.phase == nil then return end
    G.target = { x = args.x, y = args.y, z = args.z or 0, try = args.try, last = args.last, t0 = T.now() }
end

local function finish(player)
    hideOverlay()
    G.phase = nil
    G.fadeT0 = T.now()
    knockProne(player)
    T.raiseStat(player, CharacterStat.HUNGER, T.cfg("HungerLevel"))
    T.raiseStat(player, CharacterStat.THIRST, T.cfg("ThirstLevel"))
    player:setZombiesDontAttack(true)
    G.protect = { x = player:getX(), y = player:getY(), movingAt = nil }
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

local function protectTick(player)
    local p = G.protect
    if p == nil then return end
    if p.movingAt == nil then
        if T.dist(player:getX(), player:getY(), p.x, p.y) > 0.5 then p.movingAt = T.now() end
        return
    end
    if T.now() - p.movingAt >= T.cfg("ProtectSeconds") * 1000 then
        G.protect = nil
        player:setZombiesDontAttack(false)
        T.toServer("protectEnd", {})
    end
end

Events.OnTick.Add(function()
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

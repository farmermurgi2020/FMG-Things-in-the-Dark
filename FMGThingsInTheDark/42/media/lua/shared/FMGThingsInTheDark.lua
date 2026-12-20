-- FMG Things in the Dark: shared constants, settings, helpers and the "can't pick up / can't destroy" rules.
-- Loads first on both sides. Design: docs/DESIGN.md, build plan: docs/BUILD-PLAN.md.

FMGThingsInTheDark = FMGThingsInTheDark or {}
local T = FMGThingsInTheDark

T.MODULE = "FMGThingsInTheDark"
T.KEY = "FMGThingsInTheDark"        -- global ModData key (never rename: saves depend on it)
T.DATA_VERSION = 1
T.CELL = 256                        -- squares per map cell in B42

-- Weeping Angel tiles ---------------------------------------------------------------------------
-- Vanilla Angelic Gravestone, one tile per facing (the game spells it "cemetary").
T.Angel = {
    graveByFacing = {
        S = "location_community_cemetary_01_11",
        E = "location_community_cemetary_01_12",
        N = "location_community_cemetary_01_13",
        W = "location_community_cemetary_01_14",
    },
    -- Batch 1 stand-ins until the new tiles exist (BUILD-PLAN §3): the calm statue reuses the gravestone,
    -- the menacing statue is vanilla's Female Statue, and the empty pedestal is an empty square.
    statueByFacing = {
        S = "location_community_cemetary_01_11",
        E = "location_community_cemetary_01_12",
        N = "location_community_cemetary_01_13",
        W = "location_community_cemetary_01_14",
    },
    menaceByFacing = {
        S = "location_entertainment_gallery_02_52",
        E = "location_entertainment_gallery_02_52",
        N = "location_entertainment_gallery_02_52",
        W = "location_entertainment_gallery_02_52",
    },
    pedestalByFacing = nil,
    cues = {
        wake = "FMGTitD_AngelScream",
        step = { "FMGTitD_AngelLostSoul", "FMGTitD_AngelDuel" },
        close = "FMGTitD_AngelSinister",
    },
    grabSounds = {
        "FMGTitD_GrabGlitch1", "FMGTitD_GrabGlitch2", "FMGTitD_GrabGlitch3", "FMGTitD_GrabGlitch4",
        "FMGTitD_GrabRoar1", "FMGTitD_GrabRoar2", "FMGTitD_GrabRoar3", "FMGTitD_GrabRoar4",
    },
}

T.Angel.graveSet = {}
T.Angel.facingOfGrave = {}
for facing, sprite in pairs(T.Angel.graveByFacing) do
    T.Angel.graveSet[sprite] = true
    T.Angel.facingOfGrave[sprite] = facing
end
T.Angel.pieceSprites = {}
for _, list in ipairs({ T.Angel.statueByFacing, T.Angel.menaceByFacing }) do
    for _, sprite in pairs(list) do T.Angel.pieceSprites[sprite] = true end
end

-- Settings (sandbox, with defaults) ---------------------------------------------------------------
local DEFAULTS = {
    Enabled = true,
    GraceSeconds = 30,
    StepTiles = 5,
    CloseTiles = 5,
    ProtectSeconds = 5,
    HungerLevel = 0.45,   -- "Very Hungry" moodle
    ThirstLevel = 0.70,   -- "Parched": the game's thirst moodle one step below "Dying of Thirst"
    DeactivateTiles = 200, -- nobody who counts within this range: the Angel goes home (owner, 2026-12-19)
    DebugLog = false,
}

function T.cfg(name)
    local sv = SandboxVars and SandboxVars.FMGThingsInTheDark
    local v = sv and sv[name]
    if v == nil then return DEFAULTS[name] end
    return v
end

function T.log(msg)
    print("[" .. T.MODULE .. "] " .. tostring(msg))
end

function T.dbg(msg)
    if T.cfg("DebugLog") then T.log(msg) end
end

function T.now()
    return getTimestampMs()
end

-- Helpers ---------------------------------------------------------------------------------------
function T.spriteName(obj)
    if obj == nil or obj.getSprite == nil then return nil end
    local spr = obj:getSprite()
    if spr == nil then return nil end
    local name = spr:getName()
    if name ~= nil then return name end
    -- a nameless copy of a sprite (made by 0.1.4 and earlier): read the name of its picture instead
    local ok, tex = pcall(function() return spr:getTextureForFrame(0, IsoDirections.N) end)
    return ok and tex and tex:getName() or nil
end

function T.isGrave(obj)
    local name = T.spriteName(obj)
    return name ~= nil and T.Angel.graveSet[name] == true and not T.isPiece(obj)
end

-- A "piece" is an object this mod put down for a separated Angel (statue, menacing statue, pedestal).
function T.isPiece(obj)
    if obj == nil or obj.getModData == nil then return false end
    local md = obj:getModData()
    return md ~= nil and md.fmgTitD == "piece"
end

function T.squareHasPiece(square)
    if square == nil then return false end
    local objects = square:getObjects()
    for i = 0, objects:size() - 1 do
        if T.isPiece(objects:get(i)) then return true end
    end
    return false
end

function T.isMirror(obj)
    local spr = obj ~= nil and obj.getSprite ~= nil and obj:getSprite() or nil
    if spr == nil then return false end
    local props = spr:getProperties()
    if props == nil then return false end
    if props:has("IsMirror") then return true end
    local name = props:get("CustomName")
    return name ~= nil and string.find(string.lower(name), "mirror", 1, true) ~= nil
end

local function squareHasMirror(square)
    if square == nil then return false end
    local objects = square:getObjects()
    for i = 0, objects:size() - 1 do
        if T.isMirror(objects:get(i)) then return true end
    end
    return false
end

-- Trapped: a mirror on each of the 4 neighbouring squares (north, east, south, west).
function T.isTrapped(x, y, z)
    local cell = getCell()
    if cell == nil then return false end
    return squareHasMirror(cell:getGridSquare(x, y - 1, z))
        and squareHasMirror(cell:getGridSquare(x + 1, y, z))
        and squareHasMirror(cell:getGridSquare(x, y + 1, z))
        and squareHasMirror(cell:getGridSquare(x - 1, y, z))
end

-- Facing from (x, y) towards (tx, ty), as tile facings N/E/S/W (south = +y, east = +x).
function T.facingTowards(x, y, tx, ty)
    local dx, dy = tx - x, ty - y
    if math.abs(dx) > math.abs(dy) then
        return dx > 0 and "E" or "W"
    end
    return dy > 0 and "S" or "N"
end

function T.dist(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

-- Players this side knows about: everyone online on a server, the local players otherwise.
function T.players()
    local list = {}
    if isServer() then
        local online = getOnlinePlayers()
        if online then
            for i = 0, online:size() - 1 do list[#list + 1] = online:get(i) end
        end
    else
        for i = 0, 3 do
            local p = getSpecificPlayer(i)
            if p then list[#list + 1] = p end
        end
    end
    return list
end

-- Does this player count for the Angels (waking, being hunted, keeping one awake)? Owner, 2026-12-19: an admin only
-- with god mode, invisibility and ghost mode all off; never an animal (IsoAnimal is a kind of IsoPlayer); never the dead.
-- Everyone still hears the cues.
function T.counts(p)
    if p == nil or p:isDead() then return false end
    if instanceof(p, "IsoAnimal") then return false end
    if p:isInvisible() or p:isGodMod() then return false end
    if p.isGhostMode and p:isGhostMode() then return false end
    return true
end

function T.hunters()
    local list = {}
    for _, p in ipairs(T.players()) do
        if T.counts(p) then list[#list + 1] = p end
    end
    return list
end

function T.playerKey(player)
    local name = player and player.getUsername and player:getUsername() or nil
    if name == nil or name == "" then name = "local" .. tostring(player and player:getPlayerNum() or 0) end
    return name
end

function T.findPlayer(key)
    for _, p in ipairs(T.players()) do
        if T.playerKey(p) == key then return p end
    end
    return nil
end

-- Raise a stat to a level (never lowers it: a starving player stays starving).
function T.raiseStat(player, stat, level)
    if player == nil or stat == nil then return end
    local stats = player:getStats()
    local max = stat.getMaximumValue and stat:getMaximumValue() or 1
    local want = level * max
    if stats:get(stat) < want then stats:set(stat, want) end
end

-- Messages: client <-> server. In single player both sides run here, so call the handler directly.
function T.toServer(command, args)
    if isClient() then
        sendClientCommand(getSpecificPlayer(0), T.MODULE, command, args or {})
    elseif T.Server and T.Server.onCommand then
        T.Server.onCommand(getSpecificPlayer(0), command, args or {})
    end
end

function T.toClient(player, command, args)
    if isServer() then
        sendServerCommand(player, T.MODULE, command, args or {})
    elseif T.Client and T.Client.onCommand then
        T.Client.onCommand(command, args or {})
    end
end

-- Protection: separated pieces can't be picked up, rotated, disassembled or destroyed; the intact
-- gravestone can be picked up (vanilla shovel) but not disassembled or destroyed. Installed at
-- OnGameBoot so the vanilla classes exist; runs on both sides (the server re-checks timed actions).
local function protectedFromDestroy(obj)
    return T.isPiece(obj) or T.isGrave(obj)
end

-- Each class is hooked at the first event where it exists (server/ files load after shared/). The mark is kept on the
-- class itself: single player loads server/ Lua again when a save starts, which brings back unhooked classes (test
-- WA20, 2026-12-19: the sledgehammer still destroyed a whole gravestone).
local hooked = {}

local function installHooks()
    if ISMoveableSpriteProps and not ISMoveableSpriteProps.fmgTitDHooked then
        ISMoveableSpriteProps.fmgTitDHooked = true
        hooked.moveable = true
        local origPick = ISMoveableSpriteProps.canPickUpMoveable
        ISMoveableSpriteProps.canPickUpMoveable = function(self, character, square, object)
            if T.isPiece(object) or T.squareHasPiece(square) then return false end
            return origPick(self, character, square, object)
        end

        local origRotate = ISMoveableSpriteProps.canRotateMoveable
        ISMoveableSpriteProps.canRotateMoveable = function(self, square, object, origProps)
            if T.isPiece(object) or T.squareHasPiece(square) then return false end
            return origRotate(self, square, object, origProps)
        end

        local origScrap = ISMoveableSpriteProps.canScrapObject
        ISMoveableSpriteProps.canScrapObject = function(self, character)
            local result, chance, perk = origScrap(self, character)
            if type(result) == "table" and protectedFromDestroy(self.object) then result.canScrap = false end
            return result, chance, perk
        end
    end

    if ISDestroyCursor and not ISDestroyCursor.fmgTitDHooked then
        ISDestroyCursor.fmgTitDHooked = true
        hooked.cursor = true
        local origCan = ISDestroyCursor.canDestroy
        ISDestroyCursor.canDestroy = function(self, object)
            if protectedFromDestroy(object) then return false end
            return origCan(self, object)
        end
    end

    if ISDestroyStuffAction and not ISDestroyStuffAction.fmgTitDHooked then
        ISDestroyStuffAction.fmgTitDHooked = true
        hooked.destroy = true
        local origValid = ISDestroyStuffAction.isValid
        ISDestroyStuffAction.isValid = function(self)
            if protectedFromDestroy(self.item) then return false end
            return origValid(self)
        end
    end

    if hooked.moveable and hooked.cursor and hooked.destroy and not hooked.logged then
        hooked.logged = true
        T.log("protection hooks installed")
    end
end

Events.OnGameBoot.Add(installHooks)
Events.OnInitWorld.Add(installHooks)
Events.OnGameStart.Add(installHooks)
Events.OnLoad.Add(installHooks)
if Events.OnServerStarted then Events.OnServerStarted.Add(installHooks) end
if Events.OnServerStarted then Events.OnServerStarted.Add(installHooks) end

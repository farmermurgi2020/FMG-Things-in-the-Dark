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
    -- The mod's own tiles (RM-8; tools/make-tiles.js builds the sheet from the approved 2D sprites). Statue looks by
    -- distance to its target (owner, 2026-12-21): calm; "reach" half the time within ReachTiles; one of the menacing
    -- poses at random within CloseTiles.
    lookByFacing = {
        calm   = { S = "fmg_titd_angel_01_0",  E = "fmg_titd_angel_01_1",  N = "fmg_titd_angel_01_2",  W = "fmg_titd_angel_01_3" },
        reach  = { S = "fmg_titd_angel_01_4",  E = "fmg_titd_angel_01_5",  N = "fmg_titd_angel_01_6",  W = "fmg_titd_angel_01_7" },
        lunge  = { S = "fmg_titd_angel_01_12", E = "fmg_titd_angel_01_13", N = "fmg_titd_angel_01_14", W = "fmg_titd_angel_01_15" },
        kneel  = { S = "fmg_titd_angel_01_16", E = "fmg_titd_angel_01_17", N = "fmg_titd_angel_01_18", W = "fmg_titd_angel_01_19" },
        grab   = { S = "fmg_titd_angel_01_20", E = "fmg_titd_angel_01_21", N = "fmg_titd_angel_01_22", W = "fmg_titd_angel_01_23" },
        rising = { S = "fmg_titd_angel_01_24", E = "fmg_titd_angel_01_25", N = "fmg_titd_angel_01_26", W = "fmg_titd_angel_01_27" },
    },
    menaceLooks = { "lunge", "kneel", "grab", "rising" },
    pedestalByFacing = {
        S = "fmg_titd_angel_01_8",
        E = "fmg_titd_angel_01_9",
        N = "fmg_titd_angel_01_10",
        W = "fmg_titd_angel_01_11",
    },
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
T.Angel.statueByFacing = T.Angel.lookByFacing.calm
for _, list in pairs(T.Angel.lookByFacing) do
    for _, sprite in pairs(list) do T.Angel.pieceSprites[sprite] = true end
end
for _, sprite in pairs(T.Angel.pedestalByFacing) do T.Angel.pieceSprites[sprite] = true end

-- Settings (sandbox, with defaults) ---------------------------------------------------------------
local DEFAULTS = {
    Enabled = true,
    GraceSeconds = 30,
    StepTiles = 5,
    CloseTiles = 5,        -- within this range: the sinister chord, and a menacing pose at random (owner, 2026-12-21)
    ReachTiles = 15,       -- within this range (beyond CloseTiles): the "reach" statue ReachChance % of the time
    ReachChance = 50,
    ProtectSeconds = 5,
    HungerLevel = 0.45,   -- "Very Hungry" moodle
    ThirstLevel = 0.70,   -- "Parched": the game's thirst moodle one step below "Dying of Thirst"
    DeactivateTiles = 200, -- nobody who counts within this range: the Angel waits, then goes home (owner, 2026-12-19/20)
    ReturnDays = 1,        -- in-game days alone (nobody within DeactivateTiles) before it goes home, 1-7 (owner, 2026-12-20, RM-12)
    SprintTiles = 30,      -- farther than this from its target it sprints, closer it walks (owner, 2026-12-20)
    WalkSpeed = 1.5,       -- tiles per second while it walks (owner, 2026-12-20: the server moves it, no zombie)
    SprintSpeed = 4,       -- tiles per second while it sprints
    TrackTiles = 100,      -- a player within this range is followed even where the map isn't loaded (owner, 2026-12-20)
    TrackSpeed = 4,        -- tiles per second while it moves where the map isn't loaded
    TrapDays = 1,          -- a mirror-trapped Angel breaks free after this many in-game days; 0 = never (owner, 2026-12-20)
    AngelTrap = true,      -- two menacing or reaching Angels face to face hold each other (owner, 2026-12-25, RM-17)
    AngelTrapDays = 1,     -- they break free after this many in-game days; 0 = never
    FearTiles = 5,         -- an awake Angel within this range: full panic, and stress builds up; 0 = off (owner, 2026-12-25, RM-23)
    FearStress = 50,       -- percent of the stress bar per real minute near it
    Mimics = true,         -- on / off, as Enabled is for the Angels (owner, 2026-12-27)
    MimicKeepAway = true,  -- other zombies stay out of it while a Mimic is near its victim (owner, 2026-12-27)
    MimicStartDay = 3,     -- first day a Mimic can knock at a player's door (owner, 2026-12-27, RM-25)
    MimicHealth = 10,      -- its health, in zombies' worth (about 2 each)
    MimicDelay = 0.5,      -- seconds its shots come after yours (owner, 2026-12-26)
    MimicDamageTiles = 10, -- its victim can hurt it only this near (owner, 2026-12-26)
    MimicWaitMin = 1,      -- real minutes out of a vehicle until the next Mimic sets out, random between these two (owner, 2026-12-28)
    MimicWaitMax = 3,
    MimicStruggle = 1,     -- the choke: 1 easy, 2 normal, 3 hard (owner, 2026-12-27)
    MimicNightChance = 10, -- % per night for each player inside a building; 0 = nobody new is picked
    AngelTrapXp = 20,      -- % of its level's XP for each item in hand or worn when an Angel is trapped (FMG-RNGesus; owner, 2026-12-26)
    MimicKillXp = 75,      -- the same for killing your own Mimic
    MimicSkillXp = 2,      -- "Fought off Death": skill XP multiplier, 1-16
    MimicItemXp = 2,       -- the same for FMG-RNGesus items
    MimicFlames = true,    -- black flames on the ground beside the Mimic (owner, 2026-12-27)
    DebugLog = false,
}

-- The game's own settings panel changes only its list of options in single player; SandboxVars gets the new values at the next start
-- (owner, 2026-12-27, test FL2). So the list is asked first.
local fullName = {}
function T.cfg(name)
    if fullName[name] == nil then fullName[name] = "FMGThingsInTheDark." .. name end
    local all = getSandboxOptions and getSandboxOptions()
    local option = all and all:getOptionByName(fullName[name])
    if option then return option:getValue() end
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

-- The empty pedestal left at home while the Angel is out (RM-8). Pieces without a kind are statues.
function T.isPedestal(obj)
    return T.isPiece(obj) and obj:getModData().fmgTitDKind == "pedestal"
end

function T.squareHasPiece(square)
    if square == nil then return false end
    local objects = square:getObjects()
    for i = 0, objects:size() - 1 do
        if T.isPiece(objects:get(i)) then return true end
    end
    return false
end

local function spriteIsMirror(spr)
    if spr == nil then return false end
    local props = spr:getProperties()
    if props == nil then return false end
    if props:has("IsMirror") then return true end
    local name = props:get("CustomName")
    return name ~= nil and string.find(string.lower(name), "mirror", 1, true) ~= nil
end

-- Calls fn(sprite) for a tile's own picture and every picture attached to it. Wall mirrors (Tall, Large, Small, Wooden
-- Framed: walls_decoration_01, MoveType WallObject) are pictures attached to the wall tile, not objects of their own
-- (test WA52: a Tall Mirror never counted). Vanilla checks them the same way (ISInventoryPaneContextMenu, makeup mirror).
local function eachSprite(obj, fn)
    if obj == nil or obj.getSprite == nil then return end
    fn(obj:getSprite())
    local attached = obj.getAttachedAnimSprite ~= nil and obj:getAttachedAnimSprite() or nil
    if attached then
        for i = 0, attached:size() - 1 do
            local inst = attached:get(i)
            if inst then fn(inst:getParentSprite()) end
        end
    end
end

-- What a picture is as a mirror: { facing = "N"/"E"/"S"/"W" or nil, wall = true when it hangs on the wall behind it }, or
-- false. Every vanilla mirror tile carries Facing, the way its glass looks (all 54 in 42.23). Worked out once per name.
local mirrorBySprite = {}
local function mirrorInfo(spr)
    if spr == nil then return false end
    local name = spr:getName()
    local info = name and mirrorBySprite[name]
    if info == nil then
        info = false
        if spriteIsMirror(spr) then
            local props = spr:getProperties()
            local facing = props:has("Facing") and props:get("Facing") or nil
            if facing ~= "N" and facing ~= "E" and facing ~= "S" and facing ~= "W" then facing = nil end
            info = { facing = facing, wall = facing ~= nil and props:get("MoveType") == "WallObject" }
        end
        if name then mirrorBySprite[name] = info end
    end
    return info
end

-- The mirrors on a square (list of mirrorInfo), or nil.
function T.squareMirrors(square)
    if square == nil then return nil end
    local list = nil
    local objects = square:getObjects()
    for i = 0, objects:size() - 1 do
        eachSprite(objects:get(i), function(spr)
            local m = mirrorInfo(spr)
            if m then
                list = list or {}
                list[#list + 1] = m
            end
        end)
    end
    return list
end

-- The same by position, remembered for a second or two and shared by all Angels: reading the squares round each of them
-- on every brain tick cost up to 0.69 s with eight at the church (0.5.3). Entries run out at different times.
T.MIRROR_KEEP_MS = 1500
local near, nearCount = {}, 0
function T.forgetMirrors() near, nearCount = {}, 0 end
local function mirrorsAt(cell, x, y, z, now)
    local k = ((z + 40) * 100000 + x) * 100000 + y
    local e = near[k]
    if e == nil or now >= e.untilMs then
        if e == nil then
            nearCount = nearCount + 1
            if nearCount > 20000 then near, nearCount = {}, 1 end
        end
        e = { list = T.squareMirrors(cell:getGridSquare(x, y, z)) or false, untilMs = now + T.MIRROR_KEEP_MS + (x * 7 + y * 13) % 10 * 100 }
        near[k] = e
    end
    return e.list
end

function T.squareHasMirror(square)
    return T.squareMirrors(square) ~= nil
end

-- Trapped by a mirror (owner's drawing, 2026-12-25, RM-16; replaces "within 1 tile, or within 35 degrees of its line up
-- to 5 tiles", which also caught an Angel standing exactly beside a mirror): the Angel must stand where it could see
-- itself, in front of the glass, in an area that widens with the distance:
--   1-2 tiles in front: 1 tile to each side; 3-4 tiles: 2; 5 tiles: 3.
-- Never from behind, and the mirror must be in front of the Angel (not behind its back). No wall or closed door between
-- them (glass windows don't block).
T.MIRROR_SIGHT = 5
T.FACING_STEP = { N = { 0, -1 }, S = { 0, 1 }, E = { 1, 0 }, W = { -1, 0 } }
T.OPPOSITE = { N = "S", S = "N", E = "W", W = "E" }

-- An Angel (dx, dy) tiles from mirror m, looking along (fx, fy) (nil: any way). Returns whether it is held, and why.
function T.mirrorHolds(m, dx, dy, fx, fy)
    local facing = m.facing
    if facing == nil then       -- a mirror that doesn't say (another mod's): it shows itself to every side
        facing = math.abs(dx) > math.abs(dy) and (dx > 0 and "E" or "W") or (dy > 0 and "S" or "N")
    end
    local s = T.FACING_STEP[facing]
    -- a wall mirror hangs on the far edge of its own tile, so standing on that tile is already 1 tile in front of it
    local ahead = dx * s[1] + dy * s[2] + (m.wall and 1 or 0)
    local side = math.abs(dx * s[2]) + math.abs(dy * s[1])
    if ahead < 1 then return false, "behind or level with it (it faces " .. facing .. ")" end
    if ahead > T.MIRROR_SIGHT then return false, "too far (" .. ahead .. " tiles in front)" end
    local wide = math.floor((ahead + 1) / 2)
    if side > wide then return false, ahead .. " in front, " .. side .. " to the side (at most " .. wide .. ")" end
    if fx then
        local mx, my = -dx, -dy
        if m.wall then mx, my = mx - s[1] * 0.5, my - s[2] * 0.5 end
        if mx * fx + my * fy <= 0 then return false, "the Angel has its back to it" end
    end
    return true, ahead .. " in front, " .. side .. " to the side"
end

-- The same for a list of mirrors on square (mx, my): does one of them hold an Angel at (x, y)? Also which.
local function covers(list, mx, my, x, y, fx, fy)
    local why = nil
    for _, m in ipairs(list or {}) do
        local ok, text = T.mirrorHolds(m, x - mx, y - my, fx, fy)
        if ok then return true, text, m end
        why = why or text
    end
    return false, why
end

function T.mirrorCovers(square, x, y, fx, fy)
    return covers(T.squareMirrors(square), square:getX(), square:getY(), x, y, fx, fy)
end

function T.clearLine(cell, x, y, z, tx, ty)
    local steps = math.max(math.abs(tx - x), math.abs(ty - y))
    local prev = cell:getGridSquare(x, y, z)
    if prev == nil then return false end
    for i = 1, steps do
        local cx = x + math.floor((tx - x) * i / steps + 0.5)
        local cy = y + math.floor((ty - y) * i / steps + 0.5)
        local cur = cell:getGridSquare(cx, cy, z)
        if cur == nil then return false end
        if cur ~= prev and (prev:isWallTo(cur) or prev:isDoorBlockedTo(cur)) then return false end
        prev = cur
    end
    return true
end

local function lookVector(x, y, lookX, lookY)
    if lookX == nil then return nil end
    local fx, fy = lookX - (x + 0.5), lookY - (y + 0.5)
    if fx == 0 and fy == 0 then return nil end
    return fx, fy
end

-- For the debug log: every mirror within MIRROR_SIGHT of (x, y, z) and why it does or doesn't trap (test WA52: a Tall
-- Mirror didn't trap and the log said nothing). Returns a list of { x, y, why }.
function T.mirrorReport(x, y, z, lookX, lookY)
    local cell = getCell()
    local out = {}
    if cell == nil then return out end
    local fx, fy = lookVector(x, y, lookX, lookY)
    local r, now = T.MIRROR_SIGHT, T.now()
    for dx = -r, r do
        for dy = -r, r do
            local list = mirrorsAt(cell, x + dx, y + dy, z, now)
            if list then
                local ok, why = covers(list, x + dx, y + dy, x, y, fx, fy)
                if not T.clearLine(cell, x, y, z, x + dx, y + dy) then why = "blocked (wall or closed door between)"
                elseif ok then why = why .. ": traps" end
                out[#out + 1] = { x = x + dx, y = y + dy, why = why }
            end
        end
    end
    return out
end

-- (x, y, z): the Angel's square. (lookX, lookY): the point it looks toward, or nil (then any way).
-- skipKey: "x,y,z" of a mirror to ignore (one that already held this Angel for its full time).
-- Returns true, the mirror's square, where it stands to it (text), and the way that mirror faces.
function T.isTrapped(x, y, z, lookX, lookY, skipKey)
    local cell = getCell()
    if cell == nil then return false end
    local fx, fy = lookVector(x, y, lookX, lookY)
    local r, now = T.MIRROR_SIGHT, T.now()
    local flen = fx and math.sqrt(fx * fx + fy * fy) or 0
    for dx = -r, r do
        for dy = -r, r do
            -- tiles behind its back can't matter (a wall mirror hangs half a tile further, hence the margin)
            local list = (fx == nil or dx * fx + dy * fy > -0.75 * flen) and mirrorsAt(cell, x + dx, y + dy, z, now) or nil
            if list and not (skipKey and skipKey == (x + dx) .. "," .. (y + dy) .. "," .. z) then
                local ok, why, m = covers(list, x + dx, y + dy, x, y, fx, fy)
                if ok and T.clearLine(cell, x, y, z, x + dx, y + dy) then
                    return true, x + dx, y + dy, why, m.facing
                end
            end
        end
    end
    return false
end

-- Zone purposes for the Zone Manager (ids are saved: never rename one). Colour: map rectangle (r, g, b).
-- code: what a zone's own id starts with, ASZ1 (owner, 2026-12-31). spots, icon: what stands in it, and its face in media/ui/fmg_titd_zones.
T.ZONE_PURPOSES = {
    { id = "angelDrop", code = "ADoZ", label = "Angel Drop off Zone", name = "Drop-off zone", color = { 0.62, 0.22, 0.86 } },
    -- settings: whole numbers, saved with the zone under their id (never rename one either); tick = a box, 0 or 1
    { id = "angelSpawn", code = "ASZ", label = "Angel Spawn Zone", name = "Angel spawn zone", spots = "Gravestones", icon = "angel", color = { 0.25, 0.75, 0.85 }, settings = {
        { id = "basement", label = "Chance of a basement room (%)", min = 0, max = 100, default = 50,
            tip = "The rest stand at ground level. A zone without basement rooms uses ground level only." },
        { id = "max", label = "Maximum gravestones", min = 0, max = 20, default = 3,
            tip = "For the whole zone. One is added at every restart until there are this many. The map's own gravestones don't count." },
    } },
}
function T.zonePurpose(id)
    for _, p in ipairs(T.ZONE_PURPOSES) do
        if p.id == id then return p end
    end
    return nil
end

-- A zone's value for one of its purpose's settings.
function T.zoneSetting(zone, id)
    local p = T.zonePurpose(zone.purpose)
    for _, s in ipairs(p and p.settings or {}) do
        if s.id == id then
            local v = zone.settings and zone.settings[id]
            if v == nil then return s.default end
            return v
        end
    end
    return nil
end

-- The point a sleeping gravestone looks toward (its facing), for T.isTrapped.
function T.lookPoint(x, y, facing)
    local s = T.FACING_STEP[facing or "S"] or T.FACING_STEP.S
    return x + 0.5 + s[1] * 3, y + 0.5 + s[2] * 3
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
        -- the server's own last word (owner, 2026-12-31: no player may destroy one, admins included)
        local origComplete = ISDestroyStuffAction.complete
        ISDestroyStuffAction.complete = function(self)
            if protectedFromDestroy(self.item) then return false end
            return origComplete(self)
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

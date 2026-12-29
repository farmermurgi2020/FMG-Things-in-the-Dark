-- FMG Things in the Dark: MIMIC RISK TEST, readings for the log (RM-33; owner, 2026-12-29). TEST CODE, remove before an upload.
-- The owner plays, Claude reads the logs afterwards: twice a second where the player and the Mimic are and what it is doing (the player's game
-- knows that first), and panic, stress, health and stage (the server's). Only with debug logging on, while a Mimic, a stage or fear is about and
-- a minute longer. A reading like the one before is written again only every 5 s. Whatever counts to the tile is logged where it happens.
local T = FMGThingsInTheDark
local P = T.MimicProbe
local R = { MS = 500, SAME = 5000, AFTER = 60000 }
P.recorder = R

local last = {}
local function write(name, text, now)
    local l = last[name]
    if l and l.text == text and now - l.at < R.SAME then return end
    last[name] = { text = text, at = now }
    P.log(name .. " " .. text)
end
local function spot(x, y, z) return string.format("%.1f,%.1f,%.1f", x, y, z) end

-- The player's own game.
local busyAt = nil
function R.player(now)
    local me = getSpecificPlayer(0)
    if me == nil then return end
    local list, mad = P.readings(), P.madLevel and P.madLevel() or 0
    if #list > 0 or mad > 0 then busyAt = now end
    if busyAt == nil or now - busyAt > R.AFTER then return end
    local sq = me:getCurrentSquare()
    write("read-you", string.format("at=%s face=%.1f,%.1f %s%s mad=%.2f stage=%s dead=%s modes=%s", spot(me:getX(), me:getY(), me:getZ()), me:getForwardDirectionX(),
        me:getForwardDirectionY(), sq and sq:isOutside() and "outdoors" or "indoors", me:getVehicle() and " car" or "", mad, tostring(P.hauntStage), tostring(me:isDead()),
        P.cheats(me) or "none"), now)
    for _, one in ipairs(list) do
        local m = one[2]
        write("read-it", string.format("of=%s %s/%s move=%s at=%s d=%.1f hp=%.1f %s%s", one[1], m.form, tostring(m.mode), m.move, spot(m.x, m.y, m.z),
            T.dist(m.x, m.y, me:getX(), me:getY()), m.hp or -1, m.rush, m.air and " on-the-wall" or ""), now)
    end
end

-- The server (also single player).
local NAMES = { "Mimics", "MimicKeepAway", "MimicStartDay", "MimicNightChance", "MimicHealth", "MimicDelay", "MimicDamageTiles", "MimicWaitMin", "MimicWaitMax", "MimicStruggle" }
local seenAt = {}
function R.server(now)
    local haunt, fear = P.savedProbe().haunt or {}, T.Server and T.Server.Fear and T.Server.Fear.afraid or {}
    local any = false
    for _, p in ipairs(T.players()) do
        local key = T.playerKey(p)
        local m, h = P.mimicOf(key), haunt[key]
        if m or fear[key] or (h and h.stage) then seenAt[key] = now end
        if seenAt[key] and now - seenAt[key] <= R.AFTER then
            any = true
            local s = p:getStats()
            write("read-server", string.format("%s panic=%.0f stress=%.2f health=%.0f stage=%s%s", key, s:get(CharacterStat.PANIC), s:get(CharacterStat.STRESS),
                p:getBodyDamage():getOverallBodyHealth(), tostring(h and h.stage), m and string.format(" its=%s/%s hp=%.1f kicks=%d%s", m.form, tostring(m.mode), m.hp, m.kicks or 0,
                m.dying and " dying" or "") or " its=none"), now)
        end
    end
    if not any then return end
    write("read-clock", string.format("hour=%.0f", math.floor(getGameTime():getWorldAgeHours())), now)
    local set = {}
    for _, n in ipairs(NAMES) do set[#set + 1] = n .. "=" .. tostring(T.cfg(n)) end
    set = table.concat(set, " ")
    if set ~= R.set then R.set = set P.log("read-settings " .. set) end
end

local lastMs, failed = 0, nil
Events.OnTick.Add(function()
    local now = T.now()
    if now - lastMs < R.MS or not T.cfg("DebugLog") then return end
    lastMs = now
    for _, what in ipairs({ not isServer() and "player" or "", not isClient() and "server" or "" }) do
        if R[what] then
            local ok, err = pcall(R[what], now)
            if not ok and err ~= failed then
                failed = err
                P.log("error: readings: " .. tostring(err))
            end
        end
    end
end)

-- FMG Things in the Dark: MIMIC, the haunting: stages 0 and 1 (RM-25, docs/MIMIC.md section 2). Server, also single player. Still in the
-- test files, see FMGThingsInTheDarkMimicProbe.lua.
-- One visit a night at most, between 22:00 and 04:00, to a player who is inside a building:
--   no stage: the night's chance decides; 3 slow knocks at an outside door or window, three times over. Opened (by anyone): stage 0.
--   stage 0: every night, at an outside door without a window in it; it stands behind that door. Opened: stage 1.
-- 2 in-game days without that: back one stage, counted only while the player is in the game and alive.
-- Saved per player name: { stage, quiet = hours since the last step, night = the last night looked at, due = hour of its visit,
-- rest = no new Mimic before this hour, mad = M.A.D. until this hour }
if isClient() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
P.HAUNT = { FROM = 15, TO = 21,              -- hours after 7:00, when the game counts a new day: 22:00 to 04:00
    BACK = 48, MAD = 24, REACH = 20, ROUNDS = 3, EVERY = 20000, OVER = 70000, TIRED = 0.1 }
local H = P.HAUNT
local visits, lastHour, lastLook, lastTell = {}, {}, 0, 0      -- visits[player] = { kind, door, rounds, at, ends }

local function list() local d = P.savedProbe() d.haunt = d.haunt or {} return d.haunt end
local function record(key) list()[key] = list()[key] or { quiet = 0 } return list()[key] end
local function hours() return getGameTime():getWorldAgeHours() end

local function tell(p)
    local r = list()[T.playerKey(p)] or {}
    P.toClient(p, "haunt", { stage = r.stage or -1, mad = r.mad ~= nil and hours() < r.mad })
end

local function setStage(key, stage, why)
    local r = record(key)
    r.stage, r.quiet = stage, 0
    P.log("haunting of " .. key .. ": " .. (stage and "stage " .. stage or "over") .. " (" .. why .. ")")
    local p = T.findPlayer(key)
    if p then tell(p) end
end

-- Doors and windows ----------------------------------------------------------------------------------
-- The two squares it stands between.
local function sides(o)
    local a = o:getSquare()
    if a == nil then return nil end
    local north = o:isNorth()
    return a, getCell():getGridSquare(a:getX() - (north and 0 or 1), a:getY() - (north and 1 or 0), a:getZ())
end

-- Which side is outside: the one in no building; where a player built the house the game knows no building, there the one under open sky.
local function outer(o)
    local a, b = sides(o)
    if a == nil or b == nil then return nil end
    local ha, hb = a:getBuilding(), b:getBuilding()
    if ha == nil and hb == nil then
        if a:isOutside() == b:isOutside() then return nil end
        return a:isOutside() and a or b, nil
    end
    if ha ~= nil and hb ~= nil then return nil end
    return ha == nil and a or b, ha or hb
end

function P.isDoor(o) return instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor()) end

function P.isInside(p)
    local sq = p:getCurrentSquare()
    return sq ~= nil and p:getVehicle() == nil and (sq:getBuilding() ~= nil or not sq:isOutside())
end

-- The nearest one it can knock at. kind 1: a door or window; kind 2: a door you can't see through, or any when there is no such door.
function P.knockSpot(p, kind)
    local px, py, pz = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    local home = p:getCurrentSquare() and p:getCurrentSquare():getBuilding() or nil
    local best, bestD = nil, 1e9
    for _, z in ipairs(pz == 0 and { 0 } or { pz, 0 }) do
        for x = px - H.REACH, px + H.REACH do
            for y = py - H.REACH, py + H.REACH do
                local sq = getCell():getGridSquare(x, y, z)
                local objects = sq and sq:getObjects()
                for i = 0, (objects and objects:size() or 0) - 1 do
                    local o = objects:get(i)
                    local door = P.isDoor(o)
                    local window = kind == 1 and instanceof(o, "IsoWindow") and not o:isSmashed() and not o:isPermaLocked()
                    if (door or window) and not o:IsOpen() and not o:isBarricaded() then
                        local out, house = outer(o)
                        if out and house == home and (kind == 1 or out:isFree(false)) then
                            local d = T.dist(x, y, px, py) + (z == pz and 0 or 10)
                            if kind == 2 and o:getSprite() and o:getSprite():getProperties():has("doorTrans") then d = d + 1000 end
                            if d < bestD then
                                local a, b = sides(o)
                                best, bestD = { o = o, x = x, y = y, z = z, north = o:isNorth(), window = window or nil, out = out, inn = out == a and b or a }, d
                            end
                        end
                    end
                end
            end
        end
    end
    return best
end

-- Open, broken in or taken away. nil: its area isn't loaded.
local function opened(d)
    if getCell():getGridSquare(d.x, d.y, d.z) == nil then return nil end
    return d.o:getObjectIndex() == -1 or d.o:IsOpen() or (d.window and d.o:isSmashed()) or false
end

-- A visit --------------------------------------------------------------------------------------------
-- Returns whether it came, else why not.
local function begin(p, kind, now)
    local key = T.playerKey(p)
    if visits[key] then return false, "it is at the door already" end
    if not P.isInside(p) then return false, "not inside a building" end
    local d = P.knockSpot(p, kind)
    if d == nil then return false, "no shut outside door" .. (kind == 1 and " or window" or "") .. " within " .. H.REACH .. " tiles" end
    if kind == 2 and not P.lurkAt(p, d.out, d.inn) then return false, "a Mimic is out already" end
    visits[key] = { kind = kind, door = d, rounds = 0, at = now, ends = now + H.OVER }
    P.log(string.format("visit %d to %s: a %s at %d,%d,%d", kind, key, d.window and "window" or "door", d.x, d.y, d.z))
    return true
end

-- Changing a table while going through it isn't safe in the game's Lua.
local function keysOf(t) local keys = {} for k in pairs(t) do keys[#keys + 1] = k end return keys end

local function finish(key, why)
    local v = visits[key]
    visits[key] = nil
    P.log("visit to " .. key .. " over: " .. why)
    if v and v.kind == 2 then P.unlurk(key) end
end

P.visitOver = finish

local function answer(key, p, v)
    local d = v.door
    if v.kind == 1 then
        setStage(key, 0, "opened")
        P.tellAll("boo", { x = d.out:getX() + 0.5, y = d.out:getY() + 0.5, z = d.z, victim = key })
        if not p:hasTrait(CharacterTrait.DESENSITIZED) then T.raiseStat(p, CharacterStat.PANIC, 1) end
        return finish(key, "opened")
    end
    setStage(key, 1, "opened")
    visits[key] = nil
    P.lurkOpen()
end

local function visit(key, v, now)
    local p = T.findPlayer(key)
    if p == nil or p:isDead() then return finish(key, "the player is gone") end
    local open = opened(v.door)
    if open == nil then return finish(key, "its area unloaded") end
    if open then return answer(key, p, v) end
    if now >= v.ends then return finish(key, "nobody opened") end
    if v.rounds < H.ROUNDS and now >= v.at then
        v.rounds, v.at = v.rounds + 1, v.at + H.EVERY
        if p:isAsleep() then p:getStats():add(CharacterStat.FATIGUE, H.TIRED) end
        P.toClient(p, "knock", { x = v.door.x, y = v.door.y, z = v.door.z, window = v.door.window, north = v.door.north, whisper = v.kind == 1, haunt = true })
    end
end

-- It saw its victim, or was shot at (FMGThingsInTheDarkMimicProbeLurk.lua reports it).
function P.lurkSeen(p)
    if not p:hasTrait(CharacterTrait.DESENSITIZED) then T.raiseStat(p, CharacterStat.PANIC, 1) end
    T.raiseStat(p, CharacterStat.STRESS, 1)
end

function P.lurkShot(p)
    local r = record(T.playerKey(p))
    if r.mad and hours() < r.mad then return end
    r.mad = hours() + H.MAD
    P.log("shot at it: M.A.D. for " .. H.MAD .. " in-game hours")
    tell(p)
end

-- The clock ------------------------------------------------------------------------------------------
local function chance(r, day)
    if r.stage == 0 then return 100 end
    if r.stage ~= nil or day < T.cfg("MimicStartDay") or (r.rest and hours() < r.rest) then return 0 end
    return T.cfg("MimicNightChance")
end

local function look(p, now)
    local key, at = T.playerKey(p), hours()
    local r = record(key)
    local passed = lastHour[key] and math.max(0, at - lastHour[key]) or 0
    lastHour[key] = at
    if r.mad and at >= r.mad then r.mad = nil tell(p) end
    if r.stage then
        r.quiet = r.quiet + passed
        if r.quiet >= H.BACK and visits[key] == nil then
            local left = r.stage > 0 and r.stage - 1 or nil
            setStage(key, left, "2 days without a step")
        end
    end
    local night, hour = math.floor(at / 24), at % 24
    if hour < H.FROM or hour >= H.TO then return end
    if r.night ~= night then
        if not T.counts(p) or not P.isInside(p) then return end      -- the night's chance is taken when the player is in a building
        r.night, r.due = night, nil
        local share = chance(r, night + 1)
        if ZombRand(100) < share then
            r.due = at + (H.TO - hour) * 0.8 * ZombRand(100) / 100
            P.log(string.format("%s: it comes tonight, in %.1f hours (chance %d%%)", key, r.due - at, share))
        elseif share > 0 then P.log(key .. ": not tonight (chance " .. share .. "%)") end
    end
    if r.due == nil or at < r.due or not T.counts(p) then return end
    if r.stage == 1 then r.due = nil return end
    if begin(p, r.stage == 0 and 2 or 1, now) then r.due = nil else r.due = at + 0.1 end      -- tried again until the night is over
end

function P.hauntTick(now)
    if not T.cfg("Mimics") then
        for _, key in ipairs(keysOf(visits)) do finish(key, "Mimics are switched off") end
        return
    end
    for _, key in ipairs(keysOf(visits)) do visit(key, visits[key], now) end
    if now - lastLook < 500 then return end
    lastLook = now
    local here = {}
    for _, p in ipairs(T.players()) do
        if not p:isDead() then here[T.playerKey(p)] = true look(p, now) end
    end
    for _, key in ipairs(keysOf(lastHour)) do if not here[key] then lastHour[key] = nil end end
    if now - lastTell < 5000 then return end
    lastTell = now
    for _, p in ipairs(T.players()) do if list()[T.playerKey(p)] then tell(p) end end
end

-- The test menu --------------------------------------------------------------------------------------
function P.hauntMenu(p, args)
    local key = T.playerKey(p)
    local r = record(key)
    local text = nil
    if args.stage ~= nil then
        if visits[key] then finish(key, "menu") end
        setStage(key, (args.stage == 0 or args.stage == 1) and args.stage or nil, "menu")
        r.night, r.due, r.rest, r.mad = nil, nil, nil, nil
        tell(p)
    elseif args.visit == 1 or args.visit == 2 then
        local ok, why = begin(p, args.visit, T.now())
        if not ok then text = "It can't come: " .. why end
    elseif args.skip == true then
        if r.stage == nil then text = "No stage to wait out" else r.quiet = r.quiet + 24 end
    end
    if text == nil and args.visit == nil then
        local at = hours()
        text = string.format("Day %d, %s. %s", math.floor(at / 24) + 1, r.stage and string.format("stage %d, %.0f of %d hours without a step", r.stage, r.quiet, H.BACK) or "no stage",
            r.due and string.format("It comes in %.1f hours.", math.max(0, r.due - at)) or "No visit planned.")
    end
    if text then P.toClient(p, "hauntsay", { t = text }) end
end

local failed = nil
Events.OnTick.Add(function()
    local ok, err = pcall(P.hauntTick, T.now())
    if not ok and err ~= failed then
        failed = err
        P.log("error: " .. tostring(err))
    end
end)

-- FMG Things in the Dark: MIMIC, the haunting: stages 0 and 1 (RM-25, docs/MIMIC.md section 2). Server, also single player. Still in the
-- test files, see FMGThingsInTheDarkMimicProbe.lua.
-- One visit a night at most, between 22:00 and 04:00, to a player who is inside a building:
--   no stage: the night's chance decides; 3 slow knocks at an outside door you can't see through, three times over. Opened (by anyone): stage 0.
--   stage 0: every night, at such a door again; it stands behind that door. Opened, or anyone sees it there: stage 1.
-- Whoever sees somebody's Mimic, at a door, as a copy or in its true form (never a taken body), gets stage 1 unless they are there or further
-- already (owner, 2026-12-28). "Fought off Death" keeps all of it away.
-- 2 in-game days without the next step: back one stage. They count from the moment the stage begins, while the player is in the game and alive.
-- Stage 1: the mirrors wail and see from 22:00 to 04:00 only, from the next night on (owner, 2026-12-28).
-- Saved per player name: { stage, quiet = hours since the last step, night = the last night looked at, due = hour of its visit,
-- wake = the mirrors are quiet before this hour, -1 = awake by day too (test menu) }
if isClient() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
P.HAUNT = { FROM = 15, TO = 21,              -- hours after 7:00, when the game counts a new day: 22:00 to 04:00
    BACK = 48, TRAIL = 8, REACH = 20, ROUNDS = 3, EVERY = 20000, OVER = 70000, TIRED = 0.1, HEARD = 40 }
local H = P.HAUNT
local visits, lastHour, lastLook, lastTell = {}, {}, 0, 0      -- visits[player] = { kind, door, rounds, at, ends }

local function list() local d = P.savedProbe() d.haunt = d.haunt or {} return d.haunt end
local function record(key) list()[key] = list()[key] or { quiet = 0 } return list()[key] end
local function hours() return getGameTime():getWorldAgeHours() end

local function tell(p)
    local r = list()[T.playerKey(p)] or {}
    P.toClient(p, "haunt", { stage = r.stage or -1, wail = P.mirrorsAwake(r) })
end

function P.mirrorsAwake(r)
    if r.stage ~= 1 then return false end
    return hours() >= (r.wake or 0) and P.isNight()
end
function P.isNight() local at = hours() % 24 return at >= H.FROM and at < H.TO end
-- The next 22:00 that isn't in the night going on now.
local function nextNight()
    local at = hours()
    local night = math.floor(at / 24) * 24 + H.FROM
    return at < night and night or night + 24
end

local function setStage(key, stage, why)
    local r = record(key)
    r.wake = stage == 1 and why ~= "menu" and (r.stage or -1) < 1 and nextNight() or nil       -- from the menu: tonight's already count (test S21)
    if stage == 2 then r.away, r.hid = nil, nil end
    r.stage, r.quiet = stage, 0
    if stage ~= 2 then P.huntOff(key, why) end
    P.log("haunting of " .. key .. ": " .. (stage and "stage " .. stage or "over") .. " (" .. why .. ")")
    local p = T.findPlayer(key)
    if p then tell(p) end
end

P.setStage, P.hauntOf, P.hauntHours = setStage, record, hours
function P.visiting(key) return visits[key] ~= nil end

-- May the first visit come to that player here? Only inside a Mimic Haunt Zone (owner, 2026-12-31); anywhere while there is none.
function P.mayBegin(p)
    local inside, any = T.Server.Zones.inside(P.HAUNT_ZONE, p:getX(), p:getY())
    return inside or not any
end

-- The first visit's chance there: the haunt zone's own instead of the sandbox setting (owner, 2026-12-31), the highest where zones overlap.
local function firstChance(p)
    local best, x, y = nil, math.floor(p:getX()), math.floor(p:getY())
    for _, z in pairs(T.Server.getData().zones) do
        if z.purpose == P.HAUNT_ZONE and x >= z.x1 and x <= z.x2 and y >= z.y1 and y <= z.y2 then best = math.max(best or 0, T.zoneSetting(z, "chance")) end
    end
    return best or T.cfg("MimicNightChance")
end

-- A haunt zone was drawn or changed: whoever wasn't picked tonight can be, so it works at once.
function P.nightAnew() for _, r in pairs(list()) do if r.stage == nil and r.due == nil then r.night = nil end end end

-- Doors ----------------------------------------------------------------------------------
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


function P.isInside(p)
    local sq = p:getCurrentSquare()
    return sq ~= nil and p:getVehicle() == nil and (sq:getBuilding() ~= nil or not sq:isOutside())
end

-- The nearest one it can knock at: a shut outside door without a window in it, garage doors too, never a window (owner, 2026-12-27).
function P.knockSpot(p)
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
                    if P.isDoor(o) and not o:IsOpen() and not o:isBarricaded() and not (o:getSprite() and o:getSprite():getProperties():has("doorTrans")) then
                        local out, house = outer(o)
                        if out and house == home and out:isFree(false) then
                            local d = T.dist(x, y, px, py) + (z == pz and 0 or 10)
                            if d < bestD then
                                local a, b = sides(o)
                                best, bestD = { o = o, x = x, y = y, z = z, north = o:isNorth(), out = out, inn = out == a and b or a }, d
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
    return d.o:getObjectIndex() == -1 or d.o:IsOpen() or false
end

-- A visit --------------------------------------------------------------------------------------------
-- Returns whether it came, else why not.
local function begin(p, kind, now)
    local key = T.playerKey(p)
    if visits[key] then return false, "it is at the door already" end
    if not P.isInside(p) then return false, "not inside a building" end
    local d = P.knockSpot(p)
    if d == nil then return false, "no shut outside door without a window in it within " .. H.REACH .. " tiles" end
    if kind == 2 and not P.lurkAt(p, d.out, d.inn) then return false, "a Mimic is out already" end
    visits[key] = { kind = kind, door = d, rounds = 0, at = now, ends = now + H.OVER }
    P.log(string.format("visit %d to %s: the door at %d,%d,%d", kind, key, d.x, d.y, d.z))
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
        if list()[key] == nil or list()[key].stage == nil then setStage(key, 0, "opened") end
        -- something runs off from the door: only its smoke and its shadow are seen
        local x, y = d.out:getX() + 0.5, d.out:getY() + 0.5
        P.tellAll("boo", { x = x, y = y, z = d.z, victim = key, fx = d.inn:getX() + 0.5, fy = d.inn:getY() + 0.5, way = P.awayWay(getCell(), x, y, d.z, d.inn:getX() + 0.5, d.inn:getY() + 0.5, H.TRAIL) })
        if not p:hasTrait(CharacterTrait.DESENSITIZED) then T.raiseStat(p, CharacterStat.PANIC, 1) end
        if p:isGodMod() then P.toClient(p, "hauntsay", { t = "God mode is on: the game takes the panic away at once." }) end      -- test HA12
        return finish(key, "opened")
    end
    setStage(key, 1, "opened")
    visits[key] = nil
    P.lurkOpen(key)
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
        -- everybody near hears both visits (owner, 2026-12-27; was only the victim); only the victim is woken
        for _, q in ipairs(T.players()) do
            if q == p or T.dist(q:getX(), q:getY(), v.door.x, v.door.y) < H.HEARD then
                P.toClient(q, "knock", { x = v.door.x, y = v.door.y, z = v.door.z, north = v.door.north, low = v.kind == 1, haunt = q == p })
            end
        end
    end
end

-- Seen, by whoever it is. Before anybody opened the door: it laughs and runs all the same (owner, 2026-12-27, test HA3). Whoever sees it on
-- this visit, before or after, gets stage 1 too, with its panic and stress (owner, 2026-12-27).
function P.lurkNoticed(p, key, who, open)
    local m = P.mimicOf(key)
    if m and m.lurk and m.lurk.zone then return P.zoneSeen(p, m) end          -- one of a spawn zone (FMGThingsInTheDarkMimicProbeZones.lua)
    if who ~= key and T.counts(p) and not P.buffed(who) then
        P.sighted(p, key)
        P.lurkSeen(p)
    end
    if open or visits[key] == nil or visits[key].kind ~= 2 then return end
    visits[key] = nil
    setStage(key, 1, "seen by " .. who)
    P.lurkOpen(key, { x = p:getX(), y = p:getY() })
end

-- Somebody else than its victim has seen the Mimic, a copy or not: stage 1, whatever they had below that (owner, 2026-12-28).
-- anybody: it was nobody's yet, so the one it is held for counts too.
function P.sighted(p, victim, anybody)
    local key = T.playerKey(p)
    local r = record(key)
    if key == victim and not anybody or (r.stage or 0) >= 1 or not T.counts(p) then return end
    if P.buffed(key) then return P.log(key .. " saw the Mimic of " .. victim .. ": Fought off Death, nothing happens") end
    if visits[key] then P.visitOver(key, "it has seen the other one's") end
    r.due = nil
    setStage(key, 1, anybody and "saw the Mimic of a spawn zone" or "saw the Mimic of " .. victim)
end

-- Its victim sees it (FMGThingsInTheDarkMimicProbeLurk.lua reports it).
function P.lurkSeen(p)
    if not p:hasTrait(CharacterTrait.DESENSITIZED) then T.raiseStat(p, CharacterStat.PANIC, 1) end
    T.raiseStat(p, CharacterStat.STRESS, 1)
end

-- The clock ------------------------------------------------------------------------------------------
local function chance(p, key, r, day)
    if P.buffed(key) then return 0 end
    if r.stage == 0 then return 100 end
    if r.stage ~= nil or day < T.cfg("MimicStartDay") then return 0 end
    return firstChance(p)
end

local function look(p, now)
    local key, at = T.playerKey(p), hours()
    local r = record(key)
    local passed = lastHour[key] and math.max(0, at - lastHour[key]) or 0
    lastHour[key] = at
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
        if r.stage == nil and not P.mayBegin(p) then return end      -- and in the haunt zone, whenever that is this night
        r.due = nil
        local share = chance(p, key, r, night + 1)
        if share == 0 then return end                                 -- the night isn't used up: a zone or setting changed now still counts
        r.night = night
        if ZombRand(100) < share then
            r.due = at + (H.TO - hour) * 0.8 * ZombRand(100) / 100
            P.log(string.format("%s: it comes tonight, in %.1f hours (chance %d%%)", key, r.due - at, share))
        else P.log(key .. ": not tonight (chance " .. share .. "%)") end
    end
    if r.due == nil or at < r.due or not T.counts(p) then return end
    if (r.stage or 0) >= 1 or P.buffed(key) then r.due = nil return end
    if r.stage == nil and not P.mayBegin(p) then r.due = at + 0.1 return end          -- left the zone: it waits there until the night is over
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
        P.buffOff(p, "Fought off Death taken away for the test.")      -- for "no stage" too: it stayed, and no Mimic came (test ZS3)
        setStage(key, (args.stage == 0 or args.stage == 1 or args.stage == 2) and args.stage or nil, "menu")
        r.night, r.due = nil, nil
        tell(p)
    elseif args.visit == 1 or args.visit == 2 then
        P.buffOff(p, "Fought off Death taken away for the test.")
        local ok, why = begin(p, args.visit, T.now())
        if not ok then text = "It can't come: " .. why end
    elseif args.skip == true then
        if r.stage == nil then text = "No stage to wait out" else r.quiet, r.wake = r.quiet + 24, r.wake and r.wake - 24 end
    end
    if args.away == true then if r.away then r.away = 0 else text = "It isn't waiting for that: get into a vehicle for a minute first." end end
    if text == nil and args.visit == nil then
        local at = hours()
        local day, hour, share = math.floor(at / 24) + 1, at % 24, chance(p, key, r, math.floor(at / 24) + 1)
        local plan
        if r.stage == 2 then plan = P.huntPlan(p, r)
        elseif not T.counts(p) then plan = "It never comes while god mode, invisible or ghost mode is on."        -- tests HA8, HA9: it just said "no visit"
        elseif P.buffed(key) then
            local _, left = P.buffed(key)
            plan = "Fought off Death: no Mimic can touch you" .. (left and string.format(" for %.1f days.", left / 24) or ".")
        elseif r.due then plan = string.format("It comes in %.1f hours.", math.max(0, r.due - at))
        elseif r.stage == 1 and not P.mirrorsAwake(r) then plan = string.format("The mirrors are quiet for %.1f more hours, until 22:00.", math.max(r.wake or 0, hour < H.FROM and at - hour + H.FROM or at - hour + 24 + H.FROM) - at)
        elseif r.stage == 1 then plan = "No visits at this stage. Keep out of every mirror's view."
        elseif r.stage == nil and not P.mayBegin(p) then plan = "You are outside every Mimic Haunt Zone: no first visit here."
        elseif r.night == day - 1 then plan = "Not again tonight."
        elseif share == 0 then plan = day < T.cfg("MimicStartDay") and "It starts on day " .. T.cfg("MimicStartDay") .. "." or "The chance is 0%."
        elseif hour < H.FROM or hour >= H.TO then plan = "Tonight's chance: " .. share .. "%, decided at 22:00."
        else plan = "Chance " .. share .. "%, as soon as you are inside a building." end
        text = string.format("Day %d, %02d:%02d, %s. %s", day, math.floor((hour + 7) % 24), math.floor(hour * 60 % 60), r.stage and string.format("stage %d, %.0f of %d hours without a step", r.stage, r.quiet, H.BACK) or "no stage", plan)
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

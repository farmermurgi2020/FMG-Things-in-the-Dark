-- FMG Things in the Dark: MIMIC RISK TEST, server part (also single player). TEST CODE, see the shared file.
-- Owns the one test Mimic: spawns and removes it, keeps its health, decides which damage counts, hurts the victim.
if isClient() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
local M = nil            -- { zed, victim, hp, delay, copying }
local lastState, lastFireNote = 0, 0

local function allowed(player)
    if not isServer() then return true end
    return player ~= nil and player:getAccessLevel() == "admin"
end

local function tellAll(command, args, except)
    for _, p in ipairs(T.players()) do
        if p ~= except then P.toClient(p, command, args) end
    end
end

local function note(text, bad)
    P.log(text)
    tellAll("note", { t = text, bad = bad == true })
end

local function remove(why)
    if M == nil then return end
    local zed = M.zed
    M = nil
    P.zed, P.id = nil, nil
    if zed and not zed:isDead() then
        zed:removeFromWorld()
        zed:removeFromSquare()
    end
    P.log("removed (" .. why .. ")")
    tellAll("gone", { why = why })
end

local function freeSquare(x, y, z)
    for r = 0, 3 do
        for dx = -r, r do
            for dy = -r, r do
                if math.max(math.abs(dx), math.abs(dy)) == r then
                    local sq = getCell():getGridSquare(x + dx, y + dy, z)
                    if sq and sq:isFree(false) and not sq:HasStairs() then return sq end
                end
            end
        end
    end
    return nil
end

local function state(now)
    lastState = now
    tellAll("state", { id = M.zed:getOnlineID(), victim = M.victim, hp = M.hp, delay = M.delay, copying = M.copying })
end

local function spawn(player, args)
    if not (P.num(args.x, 0, 100000) and P.num(args.y, 0, 100000)) then return end
    if T.dist(args.x, args.y, player:getX(), player:getY()) > 40 then return end
    remove("a new one was asked for")
    local sq = freeSquare(math.floor(args.x), math.floor(args.y), math.floor(player:getZ()))
    if sq == nil then return note("no free square there", true) end
    local list = addZombiesInOutfit(sq:getX(), sq:getY(), sq:getZ(), 1, nil, player:isFemale() and 100 or 0)
    local zed = list and list:size() > 0 and list:get(0) or nil
    if zed == nil then return note("the game gave no zombie", true) end
    P.hold(zed)
    zed:setHealth(P.BODY_HP)
    M = { zed = zed, victim = T.playerKey(player), hp = P.HP, delay = 0.5, copying = true }
    P.zed = zed
    P.log(string.format("spawned at %d,%d,%d for %s", sq:getX(), sq:getY(), sq:getZ(), M.victim))
    state(T.now())
end

-- Only the victim's own hits count, on the same floor and within 10 tiles. The distance is the one the victim's game
-- saw at that moment; the server's copy of both lags a little, so it only checks that the claim is believable.
local function hit(player, args)
    if not (P.num(args.d, 0, 1000) and P.num(args.dmg, 0, 1000)) then return end
    local who = T.playerKey(player)
    local where = string.format("%s, %.1f tiles", args.w == "fire" and "fire" or who, args.d)
    if args.w ~= "fire" and who ~= M.victim then return note(where .. ": NO damage (not its victim)") end
    if args.floor ~= true then return note(where .. ": NO damage (another floor)") end
    if args.d > P.DAMAGE_TILES then return note(where .. ": NO damage (too far)") end
    local victim = T.findPlayer(M.victim)
    if victim == nil or T.dist(victim:getX(), victim:getY(), M.zed:getX(), M.zed:getY()) > P.DAMAGE_TILES + 4 then
        return note(where .. ": NO damage (the server has them farther apart)", true)
    end
    local dmg = math.min(args.dmg, 5)
    M.hp = M.hp - dmg
    note(string.format("%s: -%.2f, %.1f of %d left", where, dmg, math.max(0, M.hp), P.HP))
    if M.hp <= 0 then
        note("KILLED by its victim")
        remove("killed")
    end
end

-- Not the head, neck or hands: a test shouldn't kill at once.
local PARTS = { 4, 5, 6, 7, 11, 12, 13, 14 }
local function shot(player, args)
    if T.playerKey(player) ~= M.victim or args.hit ~= true then return end
    if T.dist(player:getX(), player:getY(), M.zed:getX(), M.zed:getY()) > 60 then return end
    if player:isGodMod() then return note("its shot hit you, but god mode is on") end
    local weapon = player:getPrimaryHandItem()
    if not instanceof(weapon, "HandWeapon") or not weapon:isRanged() then return note("its shot hit, but you hold no gun", true) end
    local body = player:getBodyDamage()
    local before = body:getOverallBodyHealth()
    body:DamageFromWeapon(weapon, PARTS[ZombRand(#PARTS) + 1])
    if isServer() then sendDamage(player) end
    M.wound = { who = player, before = before, at = T.now() + 1000 }     -- the game works out the new health a little later
    note("its shot hit " .. M.victim .. " (" .. tostring(args.why) .. ")")
end

function P.onServer(player, command, args)
    if player == nil then return end
    if command == "spawn" or command == "remove" or command == "set" then
        if not allowed(player) then return P.log(command .. " refused: " .. T.playerKey(player) .. " is not an admin") end
    end
    if command == "spawn" then return spawn(player, args) end
    if M == nil then return end
    if command == "remove" then remove("menu")
    elseif command == "set" then
        if P.num(args.delay, 0, 3) then M.delay = args.delay end
        if type(args.copying) == "boolean" then M.copying = args.copying end
        P.log("delay " .. M.delay .. " s, copying " .. tostring(M.copying))
        state(T.now())
    elseif command == "hit" then hit(player, args)
    elseif command == "shot" then shot(player, args)
    elseif command == "pose" and T.playerKey(player) == M.victim then
        if P.num(args.x, 0, 100000) and P.num(args.y, 0, 100000) and P.num(args.dx, -1.01, 1.01) and P.num(args.dy, -1.01, 1.01) and type(args.k) == "string" then
            tellAll("pose", args, player)
        end
    end
end

Events.OnClientCommand.Add(function(module, command, player, args)
    if module == P.MODULE then P.onServer(player, command, args or {}) end
end)

Events.OnTick.Add(function()
    if M == nil then return end
    local now = T.now()
    if M.zed:isDead() then
        note("FAIL: the game itself killed it", true)
        return remove("died for real")
    end
    if not P.alive(M.zed) then return remove("its area unloaded") end
    P.hold(M.zed)
    if isServer() then M.zed:setHealth(P.BODY_HP) end    -- single player: the client part reads the fire damage first
    if M.wound and now >= M.wound.at then
        note(string.format("your health: %.0f before that shot, %.0f now", M.wound.before, M.wound.who:getBodyDamage():getOverallBodyHealth()))
        M.wound = nil
    end
    if now - lastState >= 500 then state(now) end
end)

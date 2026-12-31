-- FMG Things in the Dark: zones drawn by admins in the Zone Manager (server side; also runs in single player).
-- Owner, 2026-12-20: admins draw named rectangles on the world map, each with a purpose. First purpose: "Angel Drop
-- off Zone": a grabbed player lands inside one of these (anywhere on the map while there are none).
-- Saved in the mod's ModData (data.zones). Every change is checked here: admin only, valid name, purpose and corners.
if isClient() then return end

local T = FMGThingsInTheDark
T.Server = T.Server or {}
local S = T.Server
local Z = {}
S.Zones = Z

Z.MAX_ZONES = 100
Z.MAX_NAME = 40
Z.MIN_SIDE = 3          -- tiles; a landing spot needs some room
Z.MAX_SIDE = 4000
Z.RATE_MS = 300         -- one change per player this often
local lastChange = {}
-- What else a purpose does: kinds[purpose] = { spots(id), tidy(), saved(id, zone) = text }. Filled by the files that own them.
S.zoneKinds = S.zoneKinds or {}
S.zoneKinds[S.Spawn.PURPOSE] = { spots = S.Spawn.spots, tidy = S.Spawn.tidy,
    saved = function() return " Gravestones are added at the next restart, one each time." end }
local function tidy() for _, kind in pairs(S.zoneKinds) do if kind.tidy then kind.tidy() end end end

-- Single player: the one player owns the game. Multiplayer: the admin role (as FMG Vehicle Zoning).
function Z.isAdmin(player)
    if not isClient() and not isServer() then return true end
    return player ~= nil and player:getAccessLevel() == "admin"
end

local function zones()
    local data = S.getData()
    data.zones = data.zones or {}
    data.nextZoneId = data.nextZoneId or 0
    return data.zones, data
end

local function isInt(v)
    return type(v) == "number" and v == v and v == math.floor(v) and math.abs(v) < 1000000
end

local function cleanName(v)
    if type(v) ~= "string" then return nil end
    local name = v:gsub("^%s+", ""):gsub("%s+$", "")
    if #name == 0 or #name > Z.MAX_NAME or name:find("%c") then return nil end
    return name
end

-- The purpose's own settings, as whole numbers within their limits. Returns nil and a message when one is wrong.
local function cleanSettings(purpose, given)
    local out = nil
    given = type(given) == "table" and given or {}
    for _, s in ipairs(T.zonePurpose(purpose).settings or {}) do
        local v = given[s.id]
        if v == nil then v = s.default end
        if not isInt(v) or v < s.min or v > s.max then
            return nil, s.label .. ": a whole number from " .. s.min .. " to " .. s.max .. "."
        end
        out = out or {}
        out[s.id] = v
    end
    return out
end

local function send(player, ok, message, id)
    T.toClient(player, "zoneResult", { ok = ok, message = message, id = id })
end

local function sendList(player)
    local list = {}
    for id, z in pairs(zones()) do
        list[id] = { name = z.name, purpose = z.purpose, x1 = z.x1, y1 = z.y1, x2 = z.x2, y2 = z.y2, settings = z.settings }
        local kind = S.zoneKinds[z.purpose]
        if kind and kind.spots then list[id].spots = kind.spots(id) end
    end
    T.toClient(player, "zones", { zones = list })
end

function Z.onCommand(player, command, args)
    if command ~= "zoneList" and command ~= "zoneSave" and command ~= "zoneDelete" then return false end
    if not Z.isAdmin(player) then
        T.log("zone command refused: " .. T.playerKey(player) .. " is not an admin")
        return true
    end
    if command == "zoneList" then
        sendList(player)
        return true
    end
    local key, now = T.playerKey(player), T.now()
    if lastChange[key] and now - lastChange[key] < Z.RATE_MS then
        send(player, false, "Too fast; try again.")
        return true
    end
    lastChange[key] = now
    local list, data = zones()

    if command == "zoneDelete" then
        local z = type(args.id) == "string" and list[args.id] or nil
        if z == nil then
            send(player, false, "No such zone.")
        else
            list[args.id] = nil
            tidy()
            T.log("zone " .. args.id .. " \"" .. z.name .. "\" deleted by " .. key)
            send(player, true, "Deleted " .. z.name .. ".")
        end
        sendList(player)
        return true
    end

    -- zoneSave: new (no id) or update (id)
    local name = cleanName(args.name)
    if name == nil then
        send(player, false, "Give the zone a name (1 to " .. Z.MAX_NAME .. " characters).")
        return true
    end
    if T.zonePurpose(args.purpose) == nil then
        send(player, false, "Pick a purpose.")
        return true
    end
    local settings, wrong = cleanSettings(args.purpose, args.settings)
    if wrong then
        send(player, false, wrong)
        return true
    end
    if not (isInt(args.x1) and isInt(args.y1) and isInt(args.x2) and isInt(args.y2)) then
        send(player, false, "Pick both corners on the map first.")
        return true
    end
    local x1, x2 = math.min(args.x1, args.x2), math.max(args.x1, args.x2)
    local y1, y2 = math.min(args.y1, args.y2), math.max(args.y1, args.y2)
    local w, h = x2 - x1 + 1, y2 - y1 + 1
    if w < Z.MIN_SIDE or h < Z.MIN_SIDE or w > Z.MAX_SIDE or h > Z.MAX_SIDE then
        send(player, false, "Each side must be " .. Z.MIN_SIDE .. " to " .. Z.MAX_SIDE .. " tiles (this one is " .. w .. " x " .. h .. ").")
        return true
    end
    local id = args.id
    if id ~= nil and (type(id) ~= "string" or list[id] == nil) then
        send(player, false, "That zone no longer exists; press New and save again.")
        sendList(player)
        return true
    end
    if id == nil then
        local count = 0
        for _ in pairs(list) do count = count + 1 end
        if count >= Z.MAX_ZONES then
            send(player, false, "Zone limit reached (" .. Z.MAX_ZONES .. ").")
            return true
        end
        data.nextZoneId = data.nextZoneId + 1
        id = "Z" .. data.nextZoneId
    end
    list[id] = { name = name, purpose = args.purpose, x1 = x1, y1 = y1, x2 = x2, y2 = y2, settings = settings }
    tidy()
    local kind = S.zoneKinds[args.purpose]
    T.log("zone " .. id .. " \"" .. name .. "\" (" .. args.purpose .. ") saved by " .. key .. ": "
        .. x1 .. "," .. y1 .. " to " .. x2 .. "," .. y2)
    send(player, true, "Saved " .. name .. " (" .. w .. " x " .. h .. " tiles)."
        .. (kind and kind.saved and kind.saved(id, list[id]) or ""), id)
    sendList(player)
    return true
end

-- Is that spot inside a zone of this purpose, on any floor? Second answer: whether there is any such zone at all.
function Z.inside(purpose, x, y)
    local any = false
    x, y = math.floor(x), math.floor(y)
    for _, z in pairs(zones()) do
        if z.purpose == purpose then
            any = true
            if x >= z.x1 and x <= z.x2 and y >= z.y1 and y <= z.y2 then return true, true end
        end
    end
    return false, any
end

-- A random square inside a random zone of this purpose, bigger zones picked more often; nil when there is none.
function Z.randomSpot(purpose)
    local total, pool = 0, {}
    for _, z in pairs(zones()) do
        if z.purpose == purpose then
            local area = (z.x2 - z.x1 + 1) * (z.y2 - z.y1 + 1)
            total = total + area
            pool[#pool + 1] = { z = z, upTo = total }
        end
    end
    if total == 0 then return nil end
    local roll = ZombRand(total)
    for _, e in ipairs(pool) do
        if roll < e.upTo then
            local z = e.z
            return z.x1 + ZombRand(z.x2 - z.x1 + 1), z.y1 + ZombRand(z.y2 - z.y1 + 1), z.name
        end
    end
    return nil
end

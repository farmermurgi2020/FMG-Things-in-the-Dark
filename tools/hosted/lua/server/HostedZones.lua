-- TEST ONLY (RM-33). The server's side of the zone scenes (client/HostedZones.lua): what each zone has, where the player can stand, moving a gravestone.
if not isServer() then return end
local H = FMGHosted
local T = FMGThingsInTheDark
local S, A = T.Server, T.Server.Angel
local function square(x, y, z) return getCell():getGridSquare(x, y, z) end

-- One line for each zone: how many are on the map (full squares) and waiting (hollow ones), and where.
local function tellZones(label, p)
    local out = {}
    for id, z in pairs(S.getData().zones or {}) do
        local kind = S.zoneKinds[z.purpose]
        local spots = kind and kind.spots and kind.spots(id) or {}
        local full, waits, text = 0, 0, ""
        for _, s in ipairs(spots) do
            if s.w then waits = waits + 1 else full = full + 1 end
            text = text .. s.x .. "," .. s.y .. "," .. s.z .. ";"
        end
        H.emit("zone", { label = label, part = H.login(), id = id, name = z.name, full = full, waits = waits, spots = text == "" and "-" or text })
        out[z.name] = { id = id, spots = spots }
    end
    if p then sendServerCommand(p, "FMGHosted", "zones", { label = label, zones = out }) end
end
Events.OnServerStarted.Add(function()
    local ok, err = pcall(tellZones, "start")
    if not ok then H.emit("error", { text = "zones: " .. tostring(err) }) end
end)
function H.commands.zones(p, a) tellZones(a.label, p) end

-- A free square to stand on. near: on that floor, 3 to 5 tiles off with nothing between, else as far as there is room; out: outdoors on the ground, 6 to 20 tiles off.
function H.commands.spot(p, a)
    local best, bd = nil, nil
    if a.kind == "near" then
        for dx = -5, 5 do for dy = -5, 5 do
            local sq, d = square(a.x + dx, a.y + dy, a.z), math.sqrt(dx * dx + dy * dy)
            if sq and d >= 1.5 and d <= 5.5 and sq:isFree(false) and not sq:HasStairs() and T.clearLine(getCell(), a.x + dx, a.y + dy, a.z, a.x, a.y) then
                local off = math.abs(d - 3.5)
                if bd == nil or off < bd then best, bd = sq, off end
            end
        end end
    else
        for dx = -20, 20 do for dy = -20, 20 do
            local sq, d = square(a.x + dx, a.y + dy, 0), math.sqrt(dx * dx + dy * dy)
            if sq and d >= 6 and d <= 20 and sq:isFree(false) and sq:isOutside() and (bd == nil or d < bd) then best, bd = sq, d end
        end end
    end
    local r = { tag = a.tag, ok = best ~= nil }
    if best then r.x, r.y, r.z = best:getX(), best:getY(), best:getZ() end
    H.emit("spot", r)
    sendServerCommand(p, "FMGHosted", "spot", r)
end

-- What stands there: a gravestone, an Angel on the mod's list, Angels out near it.
function H.commands.look(p, a)
    local listed, out = false, 0
    for _, one in pairs(S.getData().angels) do
        if one.hx == a.x and one.hy == a.y and one.hz == a.z then listed = true end
        if one.state == "out" and one.px and H.dist(one.px, one.py, a.x, a.y) < 60 then out = out + 1 end
    end
    H.emit("look", { label = a.label, loaded = square(a.x, a.y, a.z) ~= nil, grave = A.graveAt(a.x, a.y, a.z), listed = listed, out = out })
end

-- Up and down again with the game's own code for moving things, as the player's action runs it on the server (ISMoveablesAction.complete). Without a shovel.
local item, props = nil, nil
function H.commands.pickup(p, a)
    local list = square(a.x, a.y, a.z):getObjects()
    for i = 0, list:size() - 1 do
        local o = list:get(i)
        if T.isGrave(o) then
            local had = {}
            local items = p:getInventory():getItems()
            for j = 0, items:size() - 1 do had[items:get(j)] = true end
            props = ISMoveableSpriteProps.fromObject(o)
            props:pickUpMoveable(p, square(a.x, a.y, a.z), true, true)
            for j = 0, items:size() - 1 do if not had[items:get(j)] then item = items:get(j) end end
            break
        end
    end
    H.emit("pickup", { got = item ~= nil, grave = A.graveAt(a.x, a.y, a.z) })
end
function H.commands.putdown(p, a)
    if item then
        props:placeMoveableInternal(p, square(a.x, a.y, a.z), item, item:getWorldSprite())
        p:getInventory():Remove(item)
        sendRemoveItemFromContainer(p:getInventory(), item)
        item = nil
    end
    H.emit("putdown", { x = a.x, y = a.y, z = a.z, grave = A.graveAt(a.x, a.y, a.z) })
end

-- The Angel whose home is there, in every reading: a = waking or its state, az = its floor, ad = how far from the player.
local home = nil
function H.commands.watch(p, a) home = a end
local before = H.onServerSample
function H.onServerSample(p)
    local s = before(p)
    if home == nil then return s end
    s.a = "none"
    for _, one in pairs(S.getData().angels) do
        if one.hx == home.x and one.hy == home.y and one.hz == home.z then
            local x, y, z = A.position(one)
            local r = A.run[one.id]
            s.a, s.az, s.ad = one.state == "dormant" and r and r.countdownMs and "waking" or one.state, z, H.dist(x, y, p:getX(), p:getY())
        end
    end
    return s
end

-- Where the gravestone was put down, for the part after the map reset: kept in a file, the server's memory is gone by then.
local put = H.commands.putdown
function H.commands.putdown(p, a)
    put(p, a)
    local f = getFileWriter("FMGHostedMoved.txt", true, false)
    f:write(a.x .. "\n" .. a.y .. "\n")
    f:close()
end
function H.commands.moved(p)
    local f = getFileReader("FMGHostedMoved.txt", false)
    if f == nil then return end
    local x, y = tonumber(f:readLine()), tonumber(f:readLine())
    f:close()
    if x and y then sendServerCommand(p, "FMGHosted", "moved", { x = x, y = y, z = 0 }) end
end

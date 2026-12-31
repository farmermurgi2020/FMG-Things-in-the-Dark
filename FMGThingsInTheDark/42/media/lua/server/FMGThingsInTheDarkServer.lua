-- FMG Things in the Dark: server core (also runs in single player): saved data, messages, the tick.
if isClient() then return end

local T = FMGThingsInTheDark
T.Server = T.Server or {}
local S = T.Server

S.TICK_MS = 250
S.PUSH_MS = 250
local lastTick, lastPush = 0, 0
local pending = {}   -- work that arrived before the saved data was ready

-- Saved data ---------------------------------------------------------------------------------------
function S.getData()
    if S.data then return S.data end
    local data = ModData.getOrCreate(T.KEY)
    if data.version ~= nil and data.version > T.DATA_VERSION then
        T.log("saved data is from a newer version (" .. tostring(data.version) .. "); Angels stay off")
        S.disabled = true
    end
    data.version = data.version or T.DATA_VERSION
    data.angels = data.angels or {}
    data.nextId = data.nextId or 0
    data.zones = data.zones or {}            -- Zone Manager rectangles (server/FMGThingsInTheDarkZones.lua)
    data.nextZoneId = data.nextZoneId or 0
    -- Owner, 2026-12-20 (RM-12): an Angel that was out stays out after a load. Its walker is never saved (OnSave turns
    -- it into a statue), so it starts again as its saved statue where it last stood ("pending" until that square loads).
    -- Only an Angel already on its way home ("restore") keeps going home. Until 0.3.0 every "out" Angel was sent home here.
    local count = 0
    for _ in pairs(data.angels) do count = count + 1 end
    S.data = data
    T.log("data ready: " .. count .. " Angels known")
    return data
end

function S.whenReady(fn)
    if S.data then return fn() end
    pending[#pending + 1] = fn
end

local function onInitGlobalModData()
    S.getData()
    for _, fn in ipairs(pending) do
        local ok, err = pcall(fn)
        if not ok then T.log("queued work failed: " .. tostring(err)) end
    end
    pending = {}
end

-- Messages from clients ---------------------------------------------------------------------------
function S.onCommand(player, command, args)
    -- nothing is read or created before the saved data has loaded (OnInitGlobalModData)
    if player == nil or type(args) ~= "table" or S.data == nil then return end
    if command == "seen" then
        if type(args.ids) ~= "table" then return end
        if not T.counts(player) then return end   -- invisible / god mode / ghost mode admins never wake or freeze one
        local key = T.playerKey(player)
        local n = 0
        for _, id in pairs(args.ids) do
            n = n + 1
            if n > 32 then break end
            if type(id) == "number" and id == id then S.Angel.markSeen(id, key) end
        end
    elseif command == "grabResult" then
        if type(args.try) == "number" then S.Grab.onResult(player, args) end
    elseif command == "protectEnd" then
        S.Grab.onProtectEnd(player)
    elseif command == "angelDelete" then
        if not S.Zones.isAdmin(player) then
            T.log("delete refused: " .. T.playerKey(player) .. " is not an admin")
            return
        end
        for _, k in ipairs({ "x", "y", "z", "id" }) do
            local v = args[k]
            if not (v == nil and k == "id") and (type(v) ~= "number" or v ~= math.floor(v)) then return end
        end
        local ok = S.Angel.delete(args.x, args.y, args.z, args.id, T.playerKey(player))
        T.toClient(player, "adminNote", { text = ok and "Weeping Angel deleted" or "It isn't there any more" })
    elseif S.Zones then
        S.Zones.onCommand(player, command, args)
    end
end

Events.OnClientCommand.Add(function(module, command, player, args)
    if module ~= T.MODULE then return end
    local pt = T.Timing.start()
    -- the game sends an empty table as nothing at all (GameClient.sendClientCommand): "protectEnd" and "zoneList" were
    -- thrown away on every hosted server, so arrival protection never ended and no Angel hunted that player again
    S.onCommand(player, command, args or {})
    T.Timing.stop("messages", pt)
end)

-- Tick ---------------------------------------------------------------------------------------------
local function onTick()
    if S.data == nil or S.disabled or not T.cfg("Enabled") then return end
    local now = T.now()
    if now - lastTick >= S.TICK_MS then
        lastTick = now
        local pt = T.Timing.start()
        local ok, err = pcall(S.Angel.tick, now)
        T.Timing.stop("Angel tick", pt)
        if not ok then T.log("angel tick error: " .. tostring(err)) end
        ok, err = pcall(S.Grab.tick, now)
        if not ok then T.log("grab tick error: " .. tostring(err)) end
        ok, err = pcall(S.Spawn.tick, now)
        if not ok then T.log("spawn zone tick error: " .. tostring(err)) end
        ok, err = pcall(S.Fear.tick, now)
        if not ok then T.log("fear tick error: " .. tostring(err)) end
    end
    local pt = T.Timing.start()
    local ok, err = pcall(S.Angel.runSearches)
    T.Timing.stop("route search", pt)
    if not ok then T.log("route search error: " .. tostring(err)) end
    if now - lastPush >= S.PUSH_MS then
        lastPush = now
        for _, p in ipairs(T.players()) do
            local list = S.Angel.positionsFor(p)
            local key = T.playerKey(p)
            S.lastPushEmpty = S.lastPushEmpty or {}
            -- skip repeated empty lists
            if #list > 0 or not S.lastPushEmpty[key] then
                T.toClient(p, "angels", { list = list })
            end
            S.lastPushEmpty[key] = (#list == 0)
        end
    end
end

Events.OnInitGlobalModData.Add(onInitGlobalModData)
Events.OnTick.Add(onTick)

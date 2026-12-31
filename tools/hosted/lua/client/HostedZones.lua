-- TEST ONLY (RM-33). The zones, over six parts of one run (tools/hosted/zones.js says which test needs which): drawn, then four server restarts, then
-- one without the saved map. Every zone is far enough from the others that a Mimic of one never stirs because of another.
local H = FMGHosted
local T = FMGThingsInTheDark
local me, act, tell, god = H.me, H.act, H.tell, H.god
local function send(command, args) T.MimicProbe.toServer(command, args or {}) end
local AREAS = {
    graves = { purpose = "angelSpawn", x1 = 10550, y1 = 10000, x2 = 11100, y2 = 10450, settings = { basement = 100, max = 2 } },
    ground = { purpose = "angelSpawn", x1 = 10600, y1 = 10520, x2 = 10720, y2 = 10640, settings = { basement = 0, max = 1 } },
    mimics = { purpose = "mimicSpawn", x1 = 10550, y1 = 9400, x2 = 11100, y2 = 9900, settings = { chance = 100, max = 2, copies = 0 } },
}
local OUTSIDE = { x = 10760, y = 10580 }          -- about there the moved gravestone goes: outside every zone

local zones, spots = nil, {}
Events.OnServerCommand.Add(function(module, command, args)
    if module ~= "FMGHosted" then return end
    if command == "zones" then zones = args elseif command == "spot" then spots[args.tag] = args end
end)
local function here(s) if s then me():teleportTo(s.x + 0.5, s.y + 0.5, s.z or 0) end end
local function face(s) me():faceLocation(s.x, s.y) end

-- Phases that come up again
local function count(n)
    return { n = n, s = 15, start = function() zones = nil tell("zones", { label = n }) end, done = function() return zones ~= nil and zones.label == n end, why = "the server never said what the zones have" }
end
local function first(name, full)
    for _, s in ipairs(zones.zones[name] and zones.zones[name].spots or {}) do if (s.w ~= true) == full then return s end end
end
-- To the place of the zone's waiting gravestone, on the ground above it and too far off to hold it up; done once it is put down.
local at = {}
local function toGrave(n, name)
    local asked = 0
    return { n = n, s = 100, start = function()
        at[name] = first(name, false) or first(name, true)
        if at[name] == nil then return "the zone has no gravestone to go to" end
        me():teleportTo(at[name].x + 14.5, at[name].y + 0.5, 0)
        asked = getTimestampMs() + 4000
        zones = nil
    end, done = function()
        if zones then
            local s = first(name, true)
            if s then at[name] = s return true end
            local w = first(name, false)         -- it picked another place
            if w and H.dist(w.x, w.y, at[name].x, at[name].y) > 20 then at[name] = w me():teleportTo(w.x + 14.5, w.y + 0.5, 0) end
        end
        if getTimestampMs() >= asked then asked, zones = getTimestampMs() + 3000, nil tell("zones", { label = "wait" }) end
        return false
    end, why = "no gravestone was put down" }
end
local function ask(n, kind, tag, of)
    return { n = n, s = 10, start = function() spots[tag] = nil local s = of() tell("spot", { kind = kind, tag = tag, x = s.x, y = s.y, z = s.z }) end,
        done = function() return spots[tag] ~= nil and spots[tag].ok end, why = "no place to stand there" }
end
local function look(n, s, of) return { n = n, s = s, start = function() local o = of() tell("look", { label = n, x = o.x, y = o.y, z = o.z }) end } end

-- 1: drawn through the mod's own message, as the Zone Manager sends it
H.tests.ZDRAW = {}
for _, name in ipairs({ "graves", "ground", "mimics" }) do
    table.insert(H.tests.ZDRAW, { n = "draw_" .. name, s = 3, start = function()
        local a = AREAS[name]
        T.toServer("zoneSave", { name = name, purpose = a.purpose, x1 = a.x1, y1 = a.y1, x2 = a.x2, y2 = a.y2, settings = a.settings })
    end })
end
table.insert(H.tests.ZDRAW, count("drawn"))

-- 2: the first restart: one of each. The one on the ground: walk up to it, delete it as an admin, go far away and come back.
H.tests.ZFIRST = {
    count("first"),
    toGrave("ground", "ground"),
    ask("ground_out", "out", "start", function() return at.ground end),
    { n = "walk", s = 4, start = function() here(spots.start) end },
    { n = "walkto", s = 40, soft = true, start = function()
        local g = at.ground
        for _, d in ipairs({ { 0, 1 }, { 1, 0 }, { 0, -1 }, { -1, 0 } }) do
            local sq = getCell():getGridSquare(g.x + d[1], g.y + d[2], 0)
            if sq and sq:isFree(false) and not sq:isBlockedTo(getCell():getGridSquare(g.x, g.y, 0)) then return act(ISWalkToTimedAction:new(me(), sq)) end
        end
    end, done = function() return H.dist(me():getX(), me():getY(), at.ground.x + 0.5, at.ground.y + 0.5) < 1.7 end },
    { n = "arrived", s = 2, start = function() H.emit("arrived", { d = H.dist(me():getX(), me():getY(), at.ground.x + 0.5, at.ground.y + 0.5), z = at.ground.z }) end },
    look("standing", 2, function() return at.ground end),
    { n = "delete", s = 3, start = function() god(true) T.toServer("angelDelete", { x = at.ground.x, y = at.ground.y, z = at.ground.z }) end },
    look("deleted", 2, function() return at.ground end),
    { n = "away", s = 12, start = function() me():teleportTo(at.ground.x + 400.5, at.ground.y + 0.5, 0) end },
    { n = "back", s = 10, start = function() me():teleportTo(at.ground.x + 8.5, at.ground.y + 0.5, 0) end },
    look("returned", 3, function() return at.ground end),
    { n = "seen", s = 2, start = function()
        local sq, n = getCell():getGridSquare(at.ground.x, at.ground.y, 0), 0
        local list = sq and sq:getObjects()
        for i = 0, (list and list:size() or 0) - 1 do if T.isGrave(list:get(i)) or T.isPiece(list:get(i)) then n = n + 1 end end
        H.emit("seen", { loaded = sq ~= nil, stones = n })
        god(false)
    end },
    toGrave("basement1", "graves"),
    { n = "stay", s = 4 },
}

-- 3 is a restart nobody plays. 4: still at the maximum. The Mimic upstairs, first with god mode; then one gravestone of the zone is carried out of it.
local asked = 0
local function its() local r = T.MimicProbe.readings()[1] return r and r[2] or nil end
local function toMimic(on) return function() local m = first("mimics", false) or first("mimics", true) if m == nil then return "no Mimic waits in the zone" end at.mimic = m me():teleportTo(m.x + 0.5, m.y + 0.5 + on, 0) end end
H.tests.ZMEET = {
    { n = "nostage", s = 4, start = function() send("hauntmenu", { stage = -1 }) end },
    count("fourth"),
    { n = "below", s = 120, start = function() local why = toMimic(16)() asked, zones = getTimestampMs() + 4000, nil return why end, done = function()
        if its() then return true end
        local w = zones and first("mimics", false)            -- no room there: it got another place in the zone
        if w and H.dist(w.x, w.y, at.mimic.x, at.mimic.y) > 20 then at.mimic = w me():teleportTo(w.x + 0.5, w.y + 16.5, 0) end
        if getTimestampMs() >= asked then asked, zones = getTimestampMs() + 3000, nil tell("zones", { label = "mwait" }) end
        return false
    end, why = "the Mimic of the zone never appeared for the player" },
    { n = "settle", s = 4, start = function() local m = its() if m then at.mimic = { x = math.floor(m.x), y = math.floor(m.y), z = math.floor(m.z + 0.05) } end end },
    ask("room", "near", "room", function() return at.mimic end),
    { n = "godon", s = 2, start = function() god(true) end },
    { n = "godlook", s = 6, start = function() here(spots.room) face(at.mimic) end },
    { n = "meet", s = 5, start = function() god(false) face(at.mimic) end },
    { n = "runs", s = 40, soft = true, done = function() return its() == nil end },
    { n = "calmed", s = 3, start = function() send("remove") send("hauntmenu", { stage = -1 }) end },
    { n = "godagain", s = 2, start = function() god(true) end },
    count("again"),
    toGrave("basement2", "graves"),
    { n = "pickup", s = 4, start = function() tell("pickup", at.graves) end },
    count("lifted"),
    { n = "outside", s = 8, start = function() me():teleportTo(OUTSIDE.x + 0.5, OUTSIDE.y + 0.5, 0) end },
    ask("place", "out", "place", function() return { x = OUTSIDE.x, y = OUTSIDE.y, z = 0 } end),
    { n = "putdown", s = 4, start = function()
        local s = spots.place
        tell("putdown", { x = s.x, y = s.y, z = 0 })
    end },
    look("moved", 3, function() return spots.place end),
    count("carried"),
    { n = "saved", s = 14, start = function() god(false) me():teleportTo(OUTSIDE.x + 300.5, OUTSIDE.y + 0.5, 0) end },          -- its area is unloaded and saved
}

-- 5 is a restart nobody plays: the zone fills up again. 6: a restart without the saved map. Then an Angel of the zone in its basement, from beginning to end.
local moved = nil
Events.OnServerCommand.Add(function(module, command, args) if module == "FMGHosted" and command == "moved" then moved = args end end)
H.tests.ZRESET = {
    count("reset"),
    { n = "where", s = 10, start = function() tell("moved") end, done = function() return moved ~= nil end, why = "the server doesn't know where the moved gravestone was" },
    { n = "tomoved", s = 8, start = function() me():teleportTo(moved.x + 6.5, moved.y + 0.5, 0) end },
    { n = "watchmoved", s = 20, start = function() face(moved) tell("look", { label = "watchmoved", x = moved.x, y = moved.y, z = 0 }) end },
    look("aftermoved", 2, function() return moved end),
    toGrave("basement3", "graves"),
    ask("cellar", "near", "cellar", function() return at.graves end),
    ask("yard", "out", "yard", function() return at.graves end),
    { n = "sees", s = 20, soft = true, start = function() tell("watch", at.graves) here(spots.cellar) face(at.graves) end },
    { n = "hunted", s = 150, soft = true, start = function() here(spots.yard) end },
    { n = "tidy", s = 3, start = function() god(true) end },
    { n = "end", s = 2, start = function() god(false) end },
}

-- A night in a house outside the only Mimic Haunt Zone. Chance 100 in the zone and in the sandbox: without the zone the visit would come (HHA8).
local house = H.house
local knocked = 0
Events.OnServerCommand.Add(function(module, command) if module == "FMGTitDMimicProbe" and command == "knock" then knocked = knocked + 1 H.emit("nightknock", { n = knocked }) end end)
Events.OnServerCommand.Add(function(module, command, args) if module == "FMGTitDMimicProbe" and command == "hauntsay" and H.scene == "ZNIGHT" then H.emit("say", { text = args.t }) end end)
H.tests.ZNIGHT = {
    { n = "drawhaunt", s = 3, start = function()
        T.toServer("zoneSave", { name = "haunt", purpose = "mimicHaunt", x1 = 10550, y1 = 9000, x2 = 10650, y2 = 9100, settings = { chance = 100 } })
    end },
    { n = "nightstage", s = 4, start = function() send("hauntmenu", { stage = -1 }) H.option("FMGThingsInTheDark.MimicNightChance", 100) H.option("FMGThingsInTheDark.MimicStartDay", 1) end },
    house(),
    { n = "nightdoor", s = 3, start = function() H.toDoor() end },
    { n = "nightfall", s = 150, start = function() god(true) H.speed(200) end, done = function() local h = H.hour() return h >= 22 and h < 23.5 end, why = "the evening never came" },
    { n = "asks", s = 4, start = function() H.speed(1) god(false) send("hauntmenu") end },
    { n = "nightlong", s = 120, start = function() knocked = 0 H.speed(60) end, done = function() local h = H.hour() return h >= 4.2 and h < 12 end, why = "the morning never came" },
    { n = "morning", s = 4, start = function() H.speed(1) end },
}

-- How far the zone's Mimic is, waiting ones too, and the floors of both.
local before = H.onSample
function H.onSample(p)
    local s, m = before(p), its()
    s.it, s.itz, s.z = m and H.dist(m.x, m.y, p:getX(), p:getY()) or -1, m and m.z or -1, p:getZ()
    return s
end

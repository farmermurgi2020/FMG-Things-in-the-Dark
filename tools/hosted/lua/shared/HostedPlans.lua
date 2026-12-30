-- TEST ONLY (RM-33). The buildings of the hosted tests, in squares of the test site (0 to 31 each way, x to the east, y to the south, z = floor).
-- HostedKit.lua (server) puts them up from the game's own tiles; tools/hosted/plans.js asks the Mimic's own route search about them without the game.
-- A wall, door or window belongs to the square south ("N" = on its north edge) or east ("W" = on its west edge) of it.
FMGHosted = FMGHosted or {}
local H = FMGHosted
H.SITE = 32
H.PLANS = {}
local PL = H.PLANS
H.TILE = {
    wall = { N = "walls_exterior_house_01_1", W = "walls_exterior_house_01_0" }, frame = { N = "walls_exterior_house_01_9", W = "walls_exterior_house_01_8" },
    doorway = { N = "walls_exterior_house_01_11", W = "walls_exterior_house_01_10" }, door = { N = "fixtures_doors_01_1", W = "fixtures_doors_01_0" },
    window = { N = "fixtures_windows_01_1", W = "fixtures_windows_01_0" }, panel = { N = "walls_exterior_house_low_01_1", W = "walls_exterior_house_low_01_0" },
    low = { N = "carpentry_02_41", W = "carpentry_02_40" }, tall = { N = "fencing_01_8", W = "fencing_01_10" }, built = { N = "carpentry_02_81", W = "carpentry_02_80" },
    ladder = { N = "carpentry_02_85", W = "carpentry_02_84" }, stairs = { "carpentry_02_96", "carpentry_02_97", "carpentry_02_98" },
    floor = "carpentry_02_57", crate = "carpentry_01_19", counter = "fixtures_counters_01_1", fridge = "appliances_refrigeration_01_0", tree = "vegetation_trees_01_8",
    grave = { S = "location_community_cemetary_01_11", E = "location_community_cemetary_01_12", N = "location_community_cemetary_01_13", W = "location_community_cemetary_01_14" },
    mirror = "walls_decoration_01_5",
}

-- B = what puts things up: B.put(kind, x, y, z, { edge, sprite, tag, locked, boards, health, item }).
-- Walls round x1..x2, y1..y2 on floors z1..z2. not_ = edges left open or made otherwise: ["S:14:1"] = the south wall at x 14 on floor 1 ("E:12:0": the east one at y 12).
local function box(B, x1, y1, x2, y2, z1, z2, other)
    other = other or {}
    local function edge(side, along, z, x, y, e)
        local o = other[side .. ":" .. along .. ":" .. z] or other[side .. ":" .. z]
        if o == nil then B.put("wall", x, y, z, { edge = e }) elseif o ~= "open" then o(x, y, z, e) end
    end
    for z = z1, z2 do
        for x = x1, x2 do edge("N", x, z, x, y1, "N") edge("S", x, z, x, y2 + 1, "N") end
        for y = y1, y2 do edge("W", y, z, x1, y, "W") edge("E", y, z, x2 + 1, y, "W") end
    end
end
local function floors(B, x1, y1, x2, y2, z, hole)
    for x = x1, x2 do for y = y1, y2 do if not (hole and hole(x, y)) then B.put("floor", x, y, z) end end end
end
local function fill(B, kind, x1, y1, x2, y2, z) for x = x1, x2 do for y = y1, y2 do B.put(kind, x, y, z) end end end
local function door(B, more) return function(x, y, z, e) more = more or {} B.put("door", x, y, z, { edge = e, tag = more.tag, locked = more.locked, health = more.health }) end end
local function window(B, more) return function(x, y, z, e) more = more or {} B.put("window", x, y, z, { edge = e, tag = more.tag or "window", boards = more.boards }) end end
local function stairs(B, x, y, z) for i = 1, 3 do B.put("stairs", x, y + 1 - i, z, { sprite = H.TILE.stairs[i] }) end end          -- up to the north, y = the lowest step

function PL.field() end

-- Three squares wide, walls two floors high; every few squares a wall across it with something in its middle.
local function lane(B, y2) box(B, 10, 1, 12, y2, 0, 1) end
local function across(B, y, open)
    for z = 0, 1 do for x = 10, 12 do if x ~= 11 or (z == 1 and not open) then B.put("wall", x, y, z, { edge = "N" }) end end end
end
function PL.course(B)
    lane(B, 28)
    across(B, 5) B.put("fence", 11, 5, 0, { edge = "N", sprite = "low" })
    across(B, 9) B.put("door", 11, 9, 0, { edge = "N", tag = "door1", locked = true, health = 500 })
    across(B, 13) B.put("fridge", 11, 13, 0, { tag = "fridge1", item = "Base.Hammer" })
    across(B, 17) B.put("built", 11, 17, 0, { edge = "N", tag = "weak", health = 250 })
    across(B, 20) B.put("built", 11, 20, 0, { edge = "N", tag = "strong", health = 1000 })
    across(B, 24) B.put("door", 11, 24, 0, { edge = "N", tag = "door2", locked = true, health = 375 }) B.put("fridge", 11, 24, 0, { tag = "fridge2" })
end
function PL.copycourse(B)
    lane(B, 20)
    across(B, 7) B.put("door", 11, 7, 0, { edge = "N", tag = "door1", locked = true, health = 500 })
    across(B, 13) B.put("fridge", 11, 13, 0, { tag = "fridge1" })
end
function PL.thick(B)
    lane(B, 16)
    across(B, 8) B.put("built", 11, 8, 0, { edge = "N", tag = "strong", health = 4000 })
end
function PL.bodycourse(B)
    lane(B, 28)
    across(B, 6) B.put("door", 11, 6, 0, { edge = "N", tag = "door1", health = 500 })
    across(B, 10) B.put("door", 11, 10, 0, { edge = "N", tag = "door2", locked = true, health = 500 })
    across(B, 14) B.put("window", 11, 14, 0, { edge = "N", tag = "window" })
    across(B, 18) B.put("fence", 11, 18, 0, { edge = "N", sprite = "low" })
    across(B, 22, true) B.put("fence", 11, 22, 0, { edge = "N", sprite = "tall" })
end
-- Closed rooms of one floor.
function PL.twodoors(B) box(B, 10, 10, 15, 15, 0, 1, { ["S:11:0"] = door(B, { tag = "door1", locked = true, health = 4000 }), ["E:12:0"] = door(B, { tag = "door2", locked = true, health = 4000 }) }) end
function PL.openway(B) box(B, 10, 10, 15, 15, 0, 1, { ["S:11:0"] = "open", ["E:12:0"] = "open" }) B.put("fridge", 11, 15, 0, { tag = "fridge1" }) end
function PL.never(B)
    box(B, 10, 10, 15, 15, 0, 1, { ["S:11:0"] = "open", ["E:12:0"] = "open" })
    B.put("grave", 11, 15, 0, { sprite = "N", tag = "grave" }) B.put("tree", 15, 12, 0, { tag = "tree" })
end
function PL.look(B) box(B, 10, 10, 15, 15, 0, 1, { ["S:12:0"] = door(B, { tag = "door1", locked = true, health = 4000 }), ["S:13:0"] = window(B) }) end
function PL.shutin(B) box(B, 10, 10, 15, 15, 0, 1, { ["N:11:0"] = door(B, { tag = "door1", locked = true, health = 4000 }), ["S:13:0"] = window(B) }) end
function PL.panels(B)
    box(B, 10, 10, 15, 13, 0, 1, { ["S:12:0"] = "open" })
    for x = 10, 15 do B.put("panel", x, 10, 0, { edge = "N" }) end
end
function PL.counters(B)
    box(B, 10, 10, 15, 15, 0, 1, { ["S:11:0"] = "open" })
    fill(B, "counter", 10, 11, 10, 14, 0) fill(B, "counter", 13, 13, 14, 13, 0)
end
function PL.shelter(B) for x = 13, 17 do for z = 0, 1 do B.put("wall", x, 16, z, { edge = "N" }) end end end

-- Houses nobody can get into: a roof on walls, crates on the ground inside, or it would jump a one floor wall as if it were a fence.
local function tower(B, x1, y1, x2, y2, n, rail, ladder)
    box(B, x1, y1, x2, y2, 0, n - 1)
    floors(B, x1, y1, x2, y2, n)
    if n == 1 then fill(B, "crate", x1, y1, x2, y2, 0) end
    if rail then
        for x = x1, x2 do B.put("fence", x, y1, n, { edge = "N", sprite = "low" }) B.put("fence", x, y2 + 1, n, { edge = "N", sprite = "low" }) end
        for y = y1, y2 do B.put("fence", x1, y, n, { edge = "W", sprite = "low" }) B.put("fence", x2 + 1, y, n, { edge = "W", sprite = "low" }) end
    end
    if ladder then for z = 0, n - 1 do B.put("ladder", ladder, y2 + 1, z, { edge = "N" }) end end          -- on the south wall
end
function PL.roof(B) tower(B, 12, 12, 18, 18, 1) end
function PL.roofs(B) tower(B, 3, 3, 7, 7, 1) tower(B, 14, 3, 18, 7, 1, true) tower(B, 3, 14, 7, 18, 3) tower(B, 14, 14, 18, 18, 6) end
function PL.ladders(B) tower(B, 3, 6, 7, 10, 2, false, 5) tower(B, 18, 6, 22, 10, 2) end

-- A house of two floors: front door in the south near the stairs in the west, a window upstairs in the east.
function PL.house(B, a)
    box(B, 4, 8, 17, 14, 0, 2, { ["S:7:0"] = "open", ["S:15:1"] = not a.nowindow and window(B) or nil })
    floors(B, 4, 8, 17, 14, 1, function(x, y) return x == 5 and y >= 10 and y <= 12 end)
    stairs(B, 5, 12, 0)
    if a.fridge then B.put("fridge", 15, 14, 1, { tag = "fridge1" }) end
end
-- Stairs from floor to floor, windows in the east on the way up.
function PL.high(B)
    box(B, 10, 10, 15, 14, 0, 6, { ["S:13:0"] = "open", ["E:12:2"] = window(B), ["E:12:3"] = window(B) })
    for z = 0, 4 do
        local x = z % 2 == 0 and 10 or 12
        stairs(B, x, 13, z)
        floors(B, 10, 10, 15, 14, z + 1, function(fx, fy) return fx == x and fy >= 11 and fy <= 13 end)
    end
    fill(B, "crate", 16, 8, 17, 16, 0)
end
-- One closed room upstairs with a window in the south, nothing below it. n = its floor, block = what stands before the wall: "left", "right" (and under
-- the window), crawl = things in a row behind the window, porch = the lowest floor is open to the south.
function PL.facade(B, a)
    local n = a.n or 1
    local other = { ["S:14:" .. n] = window(B, { boards = a.boards }) }
    if a.porch then other["S:0"] = "open" end
    box(B, 8, 4, 20, 14, 0, n + 1, other)
    floors(B, 8, 4, 20, 14, n)
    if a.block then fill(B, "crate", a.block == "left" and 8 or 13, 15, a.block == "left" and 15 or 20, 15, 0) end
    for i = 1, a.crawl or 0 do B.put(i % 2 == 1 and "crate" or "counter", 14, 15 - i, n) end
end

-- Angels. The gravestones stand where the scene wants them (a.graves = "x,y,facing;...").
local function graves(B, a) for x, y, f in string.gmatch(a.graves or "", "(%d+),(%d+),(%a)") do B.put("grave", tonumber(x), tonumber(y), 0, { sprite = f, tag = "grave" }) end end
function PL.graves(B, a)
    graves(B, a)
    if a.roof then tower(B, 14, 4, 18, 8, 1) end
end
function PL.mirror(B, a)
    graves(B, a)
    for x = 8, 24 do for z = 0, 1 do B.put("wall", x, 12, z, { edge = "N" }) end end
    B.put("mirror", 16, 12, 0, { tag = "mirror" })
end

-- FMG Things in the Dark: MIMIC RISK TEST, "run to a point" (owner, 2026-12-29). You mark a square on any floor and watch from outside how its true form
-- gets there: the same search and the same moves as after you, only the marked square stands in for you. TEST CODE, remove before an upload.
if isServer() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
local marker, arrived = nil, false
P.point, P.pointOn = nil, false

-- What it runs at: the marked square with a player's questions answered, as long as it runs for that; else you.
function P.aim(mode, me)
    if P.pointOn and P.point and mode == "run" then return P.point end
    return me
end
function P.tellPoint(text)
    if not P.pointOn then return end
    P.log("to the point: " .. text)
    local me = getSpecificPlayer(0)
    if me then me:setHaloNote("Mimic: " .. text, 120, 200, 255, 400) end
end

local function unmark()
    if marker then marker:remove() marker = nil end
    P.point, P.pointOn = nil, false
end
function P.markPoint(sq)
    unmark()
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    P.point = {
        getX = function() return x + 0.5 end, getY = function() return y + 0.5 end, getZ = function() return z end,
        getCurrentSquare = function() return getCell():getGridSquare(x, y, z) end, getVehicle = function() return nil end,
        name = string.format("floor %d at %d,%d", z, x, y),
    }
    marker = getWorldMarkers():addGridSquareMarker(sq, 0.2, 0.7, 1, true, 0.6)
    P.log("point marked: " .. P.point.name)
end
function P.runToPoint(new)
    if P.point == nil then return end
    if new then P.spawnAhead(8, "true") end
    P.pointOn, arrived = true, false
    P.chaseAnew()
    P.toServer("set", { mode = "run" })
    P.tellPoint("runs to the point, " .. P.point.name)
end

-- A square to stand on, never one in the air.
local function good(sq) return sq ~= nil and sq:TreatAsSolidFloor() and P.footing(sq) end
-- All floors under the mouse, the highest first: from outside a click alone can't say which one is meant.
function P.pointFloors(playerNum)
    local list, mx, my = {}, getMouseX(), getMouseY()
    for z = 31, 0, -1 do
        local sq = getCell():getGridSquare(math.floor(screenToIsoX(playerNum, mx, my, z)), math.floor(screenToIsoY(playerNum, mx, my, z)), z)
        if good(sq) then list[#list + 1] = sq end
    end
    return list
end
function P.pointMenu(menu, playerNum, exists)
    local sub = ISContextMenu:getNew(menu)
    menu:addSubMenu(menu:addOption("Run to a point", nil, nil), sub)
    if P.point then
        if exists then sub:addOption("Run to the point (" .. P.point.name .. ")", false, P.runToPoint) end
        sub:addOption("A new one 8 tiles ahead of me runs to the point (" .. P.point.name .. ")", true, P.runToPoint)
    end
    local me = getSpecificPlayer(playerNum)
    local here = me and me:getCurrentSquare()
    if good(here) then sub:addOption("Mark the square I stand on, floor " .. here:getZ(), here, P.markPoint) end
    for _, sq in ipairs(P.pointFloors(playerNum)) do
        local room = sq.getRoom and sq:getRoom()
        sub:addOption("Mark here on floor " .. sq:getZ() .. (sq:getZ() == 0 and " (ground)" or "") .. (room and ", " .. tostring(room:getName()) or ", outdoors or roof"), sq, P.markPoint)
    end
    if P.point then sub:addOption("Remove the point", nil, unmark) end
end

-- On its way there the game would hide it wherever it thinks you can't see the square it is on, the air beside a wall for one: always drawn then.
Events.OnTick.Add(function()
    if not P.pointOn or P.point == nil then return end
    local me = getSpecificPlayer(0)
    local key = me and T.playerKey(me)
    for _, b in ipairs(P.trueBodies()) do
        if b[1] == key then
            local zed, x, y, z = b[2], b[3], b[4], b[5]
            zed:setAlphaAndTarget(0, 1)
            if not arrived and math.floor(z + 0.01) == P.point:getZ() and T.dist(x, y, P.point:getX(), P.point:getY()) < 2 then
                arrived = true
                P.tellPoint("it is at the point")
            end
        end
    end
end)

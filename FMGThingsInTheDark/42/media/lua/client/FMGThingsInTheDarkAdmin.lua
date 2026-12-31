-- FMG Things in the Dark: "Delete Weeping Angel" for admins (owner, 2026-12-31). No player can destroy a gravestone, statue
-- or pedestal, so admins right-click one instead of needing the Brush Tool. The server checks again and does the work.
if isServer() then return end

local T = FMGThingsInTheDark
T.Client = T.Client or {}

-- Multiplayer: the admin role. Single player: only in debug mode, so an ordinary game never shows which gravestone it is.
local function allowed()
    if isClient() then return getAccessLevel() == "admin" end
    return isDebugEnabled()
end

local function delete(e)
    T.toServer("angelDelete", e)
end

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldObjects, test)
    if test or not allowed() then return end
    local squares, done = {}, {}
    for _, clicked in ipairs(worldObjects) do
        local sq = clicked:getSquare()
        if sq and not squares[sq] then
            squares[sq] = true
            local objects = sq:getObjects()
            for i = 0, objects:size() - 1 do
                local obj = objects:get(i)
                local piece = T.isPiece(obj)
                if piece or T.isGrave(obj) then
                    local e = { x = sq:getX(), y = sq:getY(), z = sq:getZ(), id = piece and obj:getModData().fmgTitDAngel or nil }
                    -- a statue still on its pedestal is one Angel
                    local key = e.id or (e.x .. "," .. e.y .. "," .. e.z)
                    if not done[key] then
                        done[key] = true
                        context:addOption("Delete Weeping Angel", e, delete)
                    end
                end
            end
        end
    end
end)

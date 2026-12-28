-- TEST ONLY (RM-33). The server's side of this mod's scenes; FMGHostedCoreServer.lua (skill) calls it.
if not isServer() then return end
local H = FMGHosted

-- A house door a visit can come to, with room for the test: free squares in a line behind it (deep) and in front of it (far).
local function house(p)
    local P = FMGThingsInTheDark.MimicProbe
    local sq = p:getCurrentSquare()
    if sq == nil or sq:getBuilding() == nil then return { ok = false, why = "not in a building" } end
    local d = P.knockSpot(p)
    if d == nil then return { ok = false, why = "no door for a visit" } end
    if not instanceof(d.o, "IsoDoor") or IsoDoor.getDoubleDoorIndex(d.o) ~= -1 or IsoDoor.getGarageDoorIndex(d.o) ~= -1 then return { ok = false, why = "not a single house door" } end
    local dx, dy, z = d.inn:getX() - d.out:getX(), d.inn:getY() - d.out:getY(), d.z
    local function room(from, sx, sy)
        local n, at = 0, from
        while n < 3 do
            local to = getCell():getGridSquare(at:getX() + sx, at:getY() + sy, z)
            if to == nil or not to:isFree(false) or at:isBlockedTo(to) or at:isWallTo(to) or at:isDoorTo(to) or at:isWindowTo(to) then break end
            n, at = n + 1, to
        end
        return n
    end
    local deep, far = d.inn:isFree(false) and room(d.inn, dx, dy) or 0, room(d.out, -dx, -dy)
    if deep < 2 or far < 2 then return { ok = false, why = "no room, inside " .. deep .. ", outside " .. far } end
    H.watchDoor(d.o)
    return { ok = true, x = d.x, y = d.y, z = z, north = d.north, ix = d.inn:getX(), iy = d.inn:getY(), ox = d.out:getX(), oy = d.out:getY(), deep = deep, far = far }
end

function H.commands.house(p)
    local ok, r = pcall(house, p)
    if not ok then r = { ok = false, why = "error: " .. tostring(r) } end
    H.emit("house", r)
    sendServerCommand(p, "FMGHosted", "house", r)
end

-- A blow with a bat through the game's own damage code.
function H.commands.strike(p)
    local M = FMGThingsInTheDark.MimicProbe.mimicOut()
    if M == nil then return H.emit("strike", { there = false }) end
    local before, hp = M.zed:getHealth(), M.hp
    M.zed:Hit(instanceItem("Base.BaseballBat"), p, 2, false, 1)
    H.emit("strike", { there = true, lost = before - M.zed:getHealth(), hplost = hp - M.hp, dead = M.zed:isDead() })
end

function H.onServerSample(p)
    local T = FMGThingsInTheDark
    local key = T.playerKey(p)
    local M, out = T.MimicProbe.mimicOut()
    local r = T.MimicProbe.hauntOf(key)
    return { who = key, counts = T.counts(p), buff = T.MimicProbe.buffed(key) == true, mult = H.multiplier(p), out = out, md = M and H.dist(M.zed:getX(), M.zed:getY(), p:getX(), p:getY()) or -1,
        stage = r.stage or -1, quiet = r.quiet or 0, mimics = T.cfg("Mimics"), away = T.cfg("MimicKeepAway") }
end

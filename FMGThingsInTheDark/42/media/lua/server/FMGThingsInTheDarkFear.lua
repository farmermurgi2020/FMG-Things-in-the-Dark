-- FMG Things in the Dark: fear (server side; also runs in single player). Owner, 2026-12-25 (RM-23): an Angel within
-- FearTiles of a player puts them in full panic and builds up their stress; farther away the game calms them down again.
-- The server owns every player's panic and stress (IsoPlayer.calculateStats and BodyDamage.Update do nothing on a
-- player's own game in multiplayer) and sends them over, so setting them here is enough.
if isClient() then return end

local T = FMGThingsInTheDark
T.Server = T.Server or {}
local S = T.Server
local F = {}
S.Fear = F

F.afraid = {}          -- playerKey -> true while an Angel is near (for the debug log)
F.MAX_STEP_MS = 1000   -- a server pause never adds more stress than this much time
local lastMs = nil

-- Awake Angels only: a gravestone nobody has looked at yet is only a gravestone. From waking (its countdown) on, and
-- while hunting, frozen or trapped, it counts. Same floor only, as for the menacing poses.
local function awake(a)
    if a.state == "out" then return true end
    local r = S.Angel.run[a.id]
    return a.state == "dormant" and r ~= nil and r.countdownMs ~= nil
end

function F.angelNear(player, tiles)
    local px, py, pz = player:getX(), player:getY(), math.floor(player:getZ())
    for _, a in pairs(S.getData().angels) do
        if awake(a) then
            local x, y, z = S.Angel.position(a)
            if z == pz and T.dist(px, py, x + 0.5, y + 0.5) <= tiles then return a.id end
        end
    end
    return nil
end

function F.tick(now)
    local dt = math.min(now - (lastMs or now), F.MAX_STEP_MS)
    lastMs = now
    local tiles = T.cfg("FearTiles")
    if tiles <= 0 then return end
    for _, p in ipairs(T.hunters()) do
        local key = T.playerKey(p)
        local id = not (S.Grab and S.Grab.busy(key)) and F.angelNear(p, tiles) or nil
        if id then
            -- the game itself keeps Desensitized characters (Veterans) at zero panic; theirs would only flicker
            if not p:hasTrait(CharacterTrait.DESENSITIZED) then T.raiseStat(p, CharacterStat.PANIC, 1) end
            p:getStats():add(CharacterStat.STRESS, T.cfg("FearStress") / 100 * dt / 60000)
        end
        if (id ~= nil) ~= (F.afraid[key] == true) then
            F.afraid[key] = id ~= nil or nil
            T.dbg("fear: " .. key .. (id and (" is near Angel " .. id) or " is away from the Angels") .. string.format(" (panic %.0f, stress %.2f)",
                p:getStats():get(CharacterStat.PANIC), p:getStats():get(CharacterStat.STRESS)))
        end
    end
end

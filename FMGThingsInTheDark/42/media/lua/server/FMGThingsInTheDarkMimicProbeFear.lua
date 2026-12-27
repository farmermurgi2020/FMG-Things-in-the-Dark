-- FMG Things in the Dark: MIMIC RISK TEST, Fear of Reflections (owner; it did nothing until 2026-12-27). Server, also single player.
-- TEST CODE, remove before an upload.
-- After a death by the Mimic the player's next character has it for 5 in-game days: in view of a mirror, facing it, full panic. The
-- mirror's area is the Angel's: up to 5 tiles in front of the glass, no wall between. Bathroom cabinets count.
if isClient() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
P.FEAR_HOURS = 120
local lastLook, lastTell, scared = 0, 0, {}

local function list() local d = P.savedProbe() d.fear = d.fear or {} return d.fear end

function P.afraid(key)
    local ends = list()[key]
    return ends ~= nil and getGameTime():getWorldAgeHours() < ends
end

function P.setFear(player, on)
    local key = T.playerKey(player)
    list()[key] = on and getGameTime():getWorldAgeHours() + P.FEAR_HOURS or nil
    P.log("Fear of Reflections " .. (on and "on for 5 days" or "off") .. ": " .. key)
    P.toClient(player, "fear", { on = on == true })
end

function P.seesMirror(p)
    local x, y = p:getX(), p:getY()
    return T.isTrapped(math.floor(x), math.floor(y), math.floor(p:getZ()), math.floor(x) + 0.5 + 3 * p:getForwardDirectionX(), math.floor(y) + 0.5 + 3 * p:getForwardDirectionY())
end

function P.fearTick(now)
    if now - lastLook < 250 then return end
    lastLook = now
    for _, p in ipairs(T.hunters()) do           -- the living; nobody in god mode or invisible
        local key = T.playerKey(p)
        local sees = P.afraid(key) and P.seesMirror(p) or false
        if sees and not p:hasTrait(CharacterTrait.DESENSITIZED) then T.raiseStat(p, CharacterStat.PANIC, 1) end
        if sees ~= (scared[key] == true) then
            scared[key] = sees or nil
            P.log(key .. (sees and " looks at a mirror: panic" or " looks away from the mirror"))
        end
    end
    if now - lastTell < 5000 then return end
    lastTell = now
    for _, p in ipairs(T.players()) do
        local key = T.playerKey(p)
        if list()[key] ~= nil then
            if P.afraid(key) then P.toClient(p, "fear", { on = true }) else P.setFear(p, false) end
        end
    end
end

local failed = nil
Events.OnTick.Add(function()
    local ok, err = pcall(P.fearTick, T.now())
    if not ok and err ~= failed then
        failed = err
        P.log("error: " .. tostring(err))
    end
end)

-- FMG Things in the Dark, automated hosted tests (RM-33). TEST ONLY: lives in tools/hosted, never part of an upload.
-- Shared: log lines that tools/hosted/run.js reads. One line = "[FMGTitDHosted] side event key=value key=value".
FMGTitDHosted = FMGTitDHosted or {}
local H = FMGTitDHosted

function H.emit(event, values)
    local side = isServer() and "server" or "client"
    local line = "[FMGTitDHosted] " .. side .. " " .. event .. " t=" .. string.format("%.0f", getTimestampMs())
    for k, v in pairs(values or {}) do
        if type(v) == "number" then v = string.format("%.3f", v) end
        line = line .. " " .. k .. "=" .. string.gsub(tostring(v), "%s", "_")
    end
    print(line)
end

-- A stat as a share of its maximum, 0 to 1.
function H.stat(player, stat)
    local max = stat.getMaximumValue and stat:getMaximumValue() or 1
    return player:getStats():get(stat) / max
end
function H.panic(player) return H.stat(player, CharacterStat.PANIC) end

-- In-game days pass in minutes here: no hunger, thirst or tiredness, or they would hurt the player.
function H.care(player)
    for _, s in ipairs({ CharacterStat.HUNGER, CharacterStat.THIRST, CharacterStat.FATIGUE }) do player:getStats():set(s, 0) end
end

-- The ordinary zombies near the player: how many, how many within 10 tiles, how far the nearest is from the player and from the Mimic.
function H.crowd(player)
    local T = FMGThingsInTheDark
    local list, mimic, found = getCell():getZombieList(), nil, {}
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if T.MimicProbe.isMimic(z) then mimic = z elseif not z:isDead() then table.insert(found, z) end
    end
    local n, close, d, dm = 0, 0, 99, 99
    for _, z in ipairs(found) do
        local a = T.dist(z:getX(), z:getY(), player:getX(), player:getY())
        if a < 40 then
            n, d = n + 1, math.min(d, a)
            if mimic then dm = math.min(dm, T.dist(z:getX(), z:getY(), mimic:getX(), mimic:getY())) end
            if a < 10 then close = close + 1 end
        end
    end
    return { n = n, close = close, d = d, dm = dm }
end

-- The XP multiplier of one skill, as "Fought off Death" changes it for all of them.
function H.multiplier(player) return player:getXp():getMultiplier(Perks.Woodwork) end

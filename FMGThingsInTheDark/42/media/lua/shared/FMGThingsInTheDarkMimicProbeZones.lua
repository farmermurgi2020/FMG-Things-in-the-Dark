-- FMG Things in the Dark: MIMIC, its two zones for the Zone Manager (RM-31, owner 2026-12-31). Still in the test files, see
-- FMGThingsInTheDarkMimicProbe.lua: the purposes go away with them before an upload. Ids are saved: never rename one.
local T = FMGThingsInTheDark
local P = T.MimicProbe
P.HAUNT_ZONE, P.SPAWN_ZONE = "mimicHaunt", "mimicSpawn"

local function add(p)
    for i, q in ipairs(T.ZONE_PURPOSES) do if q.id == p.id then T.ZONE_PURPOSES[i] = p return end end
    T.ZONE_PURPOSES[#T.ZONE_PURPOSES + 1] = p
end
add({ id = P.HAUNT_ZONE, code = "MHZ", label = "Mimic Haunt Zone", name = "Mimic haunt zone", color = { 0.85, 0.15, 0.15 }, settings = {
        { id = "chance", label = "First visit, chance per night (%)", min = 0, max = 100, default = 10,
            tip = "For each player inside a building in this zone, 22:00 to 04:00. Counts here instead of the chance in the sandbox settings." },
    } })
add({ id = P.SPAWN_ZONE, code = "MSZ", label = "Mimic Spawn Zone", name = "Mimic spawn zone", color = { 0.95, 0.55, 0.1 },
    spots = "Mimics upstairs: %d standing there, %d waiting until somebody comes near.", settings = {
        { id = "chance", label = "Chance per restart (%)", min = 0, max = 100, default = 50,
            tip = "At every restart below the maximum: the chance that one Mimic is added." },
        { id = "max", label = "Maximum Mimics", min = 0, max = 20, default = 3,
            tip = "For the whole zone. One that somebody met no longer counts. Extra ones are removed." },
        { id = "copies", label = "Allow mimics to become copies", min = 0, max = 1, default = 0, tick = true,
            tip = "On: within 40 tiles it becomes a copy of the nearest player and hunts them. Off: whoever sees it gets stage 1, and it runs away." },
    } })

-- FMG Things in the Dark: MIMIC RISK TEST, its voice (RM-29). TEST CODE, remove before an upload.
-- Every game plays the sounds itself from the animation it shows, at the Mimic's place, so nothing is sent for them. Files and
-- sound script: tools/make-mimic-probe-sounds.js.
if isServer() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
P.VOICE_ON = true
P.QUIET = { VOL = 0.2, REACH = 10 }                 -- the copy: how loud, silent this many tiles away (owner, 2026-12-27)

-- How loud: its true form and the bodies it took in full, the copy only up close and quietly.
function P.loudOf(key, d, taken)
    if taken or string.sub(key, 1, 5) == "true_" or string.sub(key, 1, 3) == "mv_" then return 1 end
    return P.QUIET.VOL * math.max(0, 1 - d / P.QUIET.REACH)
end

-- Animation -> what goes round while it lasts, what plays once as it begins.
local SOUNDS = {
    mv_stand = { "Idle" }, true_walk = { "Idle" }, true_run = { "Run" }, true_flee = { "Run" }, mv_laugh = { "Laugh" }, mv_ending = { "Lose" }, mv_ending_in = { "Lose" }, mv_fencelow = { "Run" }, mv_fencetall = { "Run" },
    mv_copy_change = { nil, "Change" }, mv_change = {}, mv_windup = {}, mv_changeback = { nil, "ChangeBack" }, mv_copy_changeback = {},
    mv_strikehead = { "Idle" }, mv_swipeboth = { "Idle" }, mv_swipeleft = { "Idle" }, mv_swiperight = { "Idle" }, mv_headdoor_1_on = { "Idle" }, mv_headdoor_2_bang = { "Idle" }, mv_headdoor_3_off = { "Idle" },          -- at a door; the blow itself comes from the door
    mv_leap = { nil, "Leap" }, mv_knockdoor = { nil, "KnockLaugh" }, mv_dodgeleft = { nil, "Hurt" }, mv_dodgeright = { nil, "Hurt" },
    true_hitleft = { nil, "Hurt" }, true_hitright = { nil, "Hurt" }, true_fall = { nil, "Hurt" }, true_getup = { nil, "Change" }, true_death = { nil, "Death" },
}
local STARTS = { { "mv_choke_", { "Choke" } }, { "mv_weapon2h_", { "Choke" } }, { "mv_lose_", { "Lose" } }, { "mv_thrownoff_", { nil, "Kicked" } }, { "mv_land_", {} }, { "mv_climb", { "Run" } } }
function P.soundsOf(key)
    if SOUNDS[key] then return SOUNDS[key] end
    for _, s in ipairs(STARTS) do if string.sub(key, 1, #s[1]) == s[1] then return s[2] end end
    for _, quiet in ipairs({ "true_", "mv_", "pv_", "pin_" }) do if string.sub(key, 1, #quiet) == quiet then return nil end end
    -- the copy and the taken body: its own idle and running sounds, a grunt with each blow (owner, 2026-12-27; replaces the silent copy)
    if string.sub(key, 1, 6) == "attack" or string.sub(key, 1, 6) == "strike" or key == "husk_busy" or string.sub(key, 1, 4) == "hurt" then return { "Idle", "Hurt" } end
    if string.sub(key, 1, 4) == "run_" or string.sub(key, 1, 9) == "sneakrun_" or string.sub(key, 1, 7) == "sprint_" then return { "Run" } end
    return { "Idle" }
end

P.RUN_ON = 800                       -- ms its running sound goes on after it stopped
-- One mouth for each Mimic and one for each body it took: { loop, shots, fading, key = what it shows, heardAt, at = where }.
-- A voice: { name, e, ref, vol, out = fades out, ms = how fast }
local mouths, lastMs = {}, 0
local function mouth(id)
    if mouths[id] == nil then mouths[id] = { shots = {}, fading = {}, heardAt = 0, at = { 0, 0, 0 }, gruntAt = 0 } end
    return mouths[id]
end

-- The game has two calls with this name; with (name, nil) it takes the one that wants a map square and fails (1,217 errors in the
-- test of 2026-12-27). With three arguments there is only one.
local failedAt = {}
local function start(e, name)
    local ref = e:playSoundImpl("FMGTitDMimicProbe_" .. name, false, nil)
    if ref == nil or ref == 0 then
        if failedAt[name] == nil then P.log("sound " .. name .. " doesn't play") end
        failedAt[name] = T.now()
        return nil
    end
    failedAt[name] = nil
    return ref
end

local function begin(m, name, round, ms)
    local at = m.at
    if failedAt[name] and T.now() - failedAt[name] < 5000 then return nil end      -- not again every frame
    -- one emitter each: the Mimic's own is silenced all the time, and the game takes one back once it is empty
    local e = getWorld():getFreeEmitter(at[1], at[2], at[3])
    local v = { name = name, e = e, round = round, loud = m.loud or 1, vol = ms and 0 or 1, ms = ms or 1 }
    v.ref = start(e, name)
    if v.ref == nil then return nil end
    e:setVolume(v.ref, v.vol * v.loud)
    P.log("sound: " .. name .. (round and ", round and round" or ""))
    return v
end

local function fade(v, ms) v.out, v.ms = true, ms return v end

local function endLoop(m, ms)
    if m.loop then m.fading[#m.fading + 1] = fade(m.loop, ms) end
    m.loop = nil
end

local function grunt(m, now)
    if now - m.gruntAt < 500 then return end                    -- a blow and its hit come together
    m.gruntAt = now
    m.shots[#m.shots + 1] = begin(m, "Hurt")
end
function P.hurtSound(of) local m = mouth("mimic " .. of) if P.VOICE_ON and m.key then grunt(m, T.now()) end end

-- Told every frame what this game shows, and where. id: which body it took, nil = a Mimic; of: whose.
function P.voice(key, x, y, z, now, victim, id, of)
    if not P.VOICE_ON then return end
    local m = mouth(id or "mimic " .. tostring(of))
    m.at[1], m.at[2], m.at[3], m.heardAt = x, y, z, now
    local s, me = P.soundsOf(key), getSpecificPlayer(0)
    m.loud = P.loudOf(key, me and T.dist(x, y, me:getX(), me:getY()) or 0, id ~= nil)
    if key ~= m.key then
        m.key = key
        if s and s[2] == "Hurt" then grunt(m, now) elseif s and s[2] then m.shots[#m.shots + 1] = begin(m, s[2]) end
        if s == nil then for _, v in ipairs(m.shots) do fade(v, 1000) end end
    end
    local want = s and s[1] or nil
    -- it stops for a moment: the sound goes on, or it would begin again and again (test VD3)
    if m.loop and m.loop.name == "Run" and want == "Idle" then
        m.other = m.other or now
        if now - m.other < P.RUN_ON then want = m.loop.name end
    else m.other = nil end
    if m.loop and m.loop.name ~= want then endLoop(m, want and 250 or 400) end
    if want and m.loop == nil then
        m.loop = begin(m, want, true, 250)
        if m.loop then m.loop.victim = victim end
    end
end

-- It is gone while you looked away in the middle of its laugh: the laugh doesn't break off, it is heard to its end where it stood, left ms
-- (owner, 2026-12-28).
P.LAUGH_MS = 4542                                 -- how long one laugh is (the Laugh file)
local tails = 0
function P.laughOn(of, x, y, z, left)
    if not P.VOICE_ON then return end
    local id = "mimic " .. tostring(of)
    local m = mouth(id)
    mouths[id], tails = nil, tails + 1            -- a mouth of its own: the Mimic itself may be back before the laugh is over
    mouths["laugh " .. tails] = m
    m.at, m.key, m.loud, m.tail = { x, y, z or 0 }, nil, 1, { at = T.now(), ms = left }
    if m.loop and m.loop.name ~= "Laugh" then endLoop(m, 400) end
    if m.loop == nil then m.loop = begin(m, "Laugh", true, 100) end
    P.log("its laugh goes on without it")
end

-- The losing sound goes on for the one it killed until they leave the death screen (owner, 2026-12-26).
local function staysOn(m, now)
    local loop = m.loop
    if m.tail then return now - m.tail.at < m.tail.ms end
    if loop.name ~= "Lose" or not loop.victim then return false end
    local me = getSpecificPlayer(0)
    if me == nil or me:isDead() then loop.died = true return true end
    return not loop.died and now - m.heardAt < 2000      -- on a server the death takes a moment to arrive
end

-- Returns false when it is over.
local function update(m, v, ms)
    local at = m.at
    if not v.e:isPlaying(v.ref) then
        if not v.round or v.out then return false end
        v.e = getWorld():getFreeEmitter(at[1], at[2], at[3])            -- a loop that ended all the same: again
        v.ref = start(v.e, v.name)
        if v.ref == nil then return false end
    end
    v.vol = v.out and math.max(0, v.vol - ms / v.ms) or math.min(1, v.vol + ms / v.ms)
    if v.out and v.vol <= 0 then v.e:stopSoundLocal(v.ref) return false end
    v.e:setPos(at[1], at[2], at[3])
    if v.round and not v.out and m.key then v.loud = m.loud end
    v.e:setVolume(v.ref, v.vol * v.loud)
    return true
end

local function sweep(m, list, ms)
    for i = #list, 1, -1 do if not update(m, list[i], ms) then table.remove(list, i) end end
end

function P.voiceTick()
    local now = T.now()
    local ms = math.max(0, math.min(200, now - lastMs))
    lastMs = now
    local over = {}
    for id, m in pairs(mouths) do
        if m.key and now - m.heardAt > 300 then m.key = nil end           -- it is gone; what plays once plays out
        if m.key == nil and m.loop and not staysOn(m, now) then endLoop(m, m.loop.name == "Lose" and 1000 or 500) end
        if m.loop and not update(m, m.loop, ms) then m.loop = nil end
        sweep(m, m.shots, ms)
        sweep(m, m.fading, ms)
        if m.key == nil and m.loop == nil and #m.shots == 0 and #m.fading == 0 then over[#over + 1] = id end
    end
    for _, id in ipairs(over) do mouths[id] = nil end
end

-- Silence, at once or nearly.
function P.quiet(ms)
    for _, m in pairs(mouths) do
        if ms then endLoop(m, ms)
        else for _, list in ipairs({ { m.loop }, m.shots, m.fading }) do for _, v in ipairs(list) do if v.ref then v.e:stopSoundLocal(v.ref) end end end end
    end
    if not ms then mouths = {} end
end

local failed = nil
Events.OnTick.Add(function()
    local ok, err = pcall(P.voiceTick)
    if not ok and err ~= failed then
        failed = err
        P.log("error: " .. tostring(err))
    end
end)

-- Leaving the death screen (client/ISUI/ISPostDeathUI.lua): a new character, or out of the game.
local function hookDeathScreen()
    if ISPostDeathUI == nil or ISPostDeathUI.fmgMimicProbeHooked then return end
    ISPostDeathUI.fmgMimicProbeHooked = true
    for name, ms in pairs({ onRespawn = 700, onExit = false }) do
        local original = ISPostDeathUI[name]
        ISPostDeathUI[name] = function(self, ...)
            if not MainScreen.instance:isReallyVisible() then T.MimicProbe.quiet(ms or nil) end
            return original(self, ...)
        end
    end
end
Events.OnGameStart.Add(hookDeathScreen)

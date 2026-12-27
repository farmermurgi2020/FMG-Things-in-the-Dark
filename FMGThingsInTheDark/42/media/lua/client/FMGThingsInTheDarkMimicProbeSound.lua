-- FMG Things in the Dark: MIMIC RISK TEST, its voice (RM-29). TEST CODE, remove before an upload.
-- Every game plays the sounds itself from the animation it shows, at the Mimic's place, so nothing is sent for them. Files and
-- sound script: tools/make-mimic-probe-sounds.js.
if isServer() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
P.VOICE_ON = true

-- Animation -> what goes round while it lasts, what plays once as it begins.
local SOUNDS = {
    mv_stand = { "Idle" }, true_walk = { "Idle" }, true_run = { "Run" }, true_flee = { "Run" }, mv_laugh = { "Laugh" }, mv_ending = { "Lose" }, mv_ending_in = { "Lose" }, mv_fencelow = { "Run" }, mv_fencetall = { "Run" },
    mv_copy_change = { nil, "Change" }, mv_change = {}, mv_windup = {}, mv_changeback = { nil, "ChangeBack" }, mv_copy_changeback = {},
    mv_leap = { nil, "Leap" }, mv_knockdoor = { nil, "KnockLaugh" }, mv_dodgeleft = { nil, "Hurt" }, mv_dodgeright = { nil, "Hurt" },
    true_hitleft = { nil, "Hurt" }, true_hitright = { nil, "Hurt" }, true_fall = { nil, "Hurt" }, true_getup = { nil, "Change" }, true_death = { nil, "Death" },
}
local STARTS = { { "mv_choke_", { "Choke" } }, { "mv_weapon2h_", { "Choke" } }, { "mv_lose_", { "Lose" } }, { "mv_thrownoff_", { nil, "Kicked" } }, { "mv_land_", {} } }
function P.soundsOf(key)
    if SOUNDS[key] then return SOUNDS[key] end
    for _, s in ipairs(STARTS) do if string.sub(key, 1, #s[1]) == s[1] then return s[2] end end
    return nil                       -- a copy makes no sound of its own
end

local loop, shots = nil, {}          -- a voice: { name, e, ref, vol, out = fades out, ms = how fast }
local fading = {}
local lastKey, heardAt, lastMs, at = nil, 0, 0, { 0, 0, 0 }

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

local function begin(name, round, ms)
    if failedAt[name] and T.now() - failedAt[name] < 5000 then return nil end      -- not again every frame
    -- one emitter each: the Mimic's own is silenced all the time, and the game takes one back once it is empty
    local e = getWorld():getFreeEmitter(at[1], at[2], at[3])
    local v = { name = name, e = e, round = round, vol = ms and 0 or 1, ms = ms or 1 }
    v.ref = start(e, name)
    if v.ref == nil then return nil end
    e:setVolume(v.ref, v.vol)
    P.log("sound: " .. name .. (round and ", round and round" or ""))
    return v
end

local function fade(v, ms) v.out, v.ms = true, ms return v end

local function endLoop(ms)
    if loop then fading[#fading + 1] = fade(loop, ms) end
    loop = nil
end

function P.hurtSound() if P.VOICE_ON and lastKey then shots[#shots + 1] = begin("Hurt") end end

-- Told every frame what this game shows, and where.
function P.voice(key, x, y, z, now, victim)
    if not P.VOICE_ON then return end
    at[1], at[2], at[3], heardAt = x, y, z, now
    local s = P.soundsOf(key)
    if key ~= lastKey then
        lastKey = key
        if s and s[2] then shots[#shots + 1] = begin(s[2]) end
        if s == nil then for _, v in ipairs(shots) do fade(v, 1000) end end
    end
    local want = s and s[1] or nil
    if loop and loop.name ~= want then endLoop(want and 250 or 400) end
    if want and loop == nil then
        loop = begin(want, true, 250)
        if loop then loop.victim = victim end
    end
end

-- The losing sound goes on for the one it killed until they leave the death screen (owner, 2026-12-26).
local function staysOn(now)
    if loop == nil or loop.name ~= "Lose" or not loop.victim then return false end
    local me = getSpecificPlayer(0)
    if me == nil or me:isDead() then loop.died = true return true end
    return not loop.died and now - heardAt < 2000      -- on a server the death takes a moment to arrive
end

-- Returns false when it is over.
local function update(v, ms)
    if not v.e:isPlaying(v.ref) then
        if not v.round or v.out then return false end
        v.e = getWorld():getFreeEmitter(at[1], at[2], at[3])            -- a loop that ended all the same: again
        v.ref = start(v.e, v.name)
        if v.ref == nil then return false end
    end
    v.vol = v.out and math.max(0, v.vol - ms / v.ms) or math.min(1, v.vol + ms / v.ms)
    if v.out and v.vol <= 0 then v.e:stopSoundLocal(v.ref) return false end
    v.e:setPos(at[1], at[2], at[3])
    v.e:setVolume(v.ref, v.vol)
    return true
end

local function sweep(list, ms)
    for i = #list, 1, -1 do if not update(list[i], ms) then table.remove(list, i) end end
end

function P.voiceTick()
    local now = T.now()
    local ms = math.max(0, math.min(200, now - lastMs))
    lastMs = now
    if lastKey and now - heardAt > 300 then lastKey = nil end           -- it is gone; what plays once plays out
    if lastKey == nil and loop and not staysOn(now) then endLoop(loop.name == "Lose" and 1000 or 500) end
    if loop and not update(loop, ms) then loop = nil end
    sweep(shots, ms)
    sweep(fading, ms)
end

-- Silence, at once or nearly.
function P.quiet(ms)
    if ms then return endLoop(ms) end
    for _, list in ipairs({ { loop }, shots, fading }) do for _, v in ipairs(list) do if v.ref then v.e:stopSoundLocal(v.ref) end end end
    loop, shots, fading = nil, {}, {}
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

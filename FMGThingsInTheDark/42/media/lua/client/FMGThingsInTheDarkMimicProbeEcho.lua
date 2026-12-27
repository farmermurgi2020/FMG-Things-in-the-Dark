-- FMG Things in the Dark: MIMIC RISK TEST, the copy has your voice (owner, 2026-12-27). TEST CODE, remove before an upload.
-- A shout, a whisper, a jump: the game plays them from your character's own voice and pitch, and tells no mod. So this looks which of them
-- starts, and the copy makes the same one from where it stands. A grunt is still fading out when the next one begins, so looking missed
-- most of them (test VO1: 3 of more than 20); the game plays one with every blow, so the blow itself says which. Its quiet undertone
-- goes on beneath.
if isServer() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
-- as in vanilla's swing animations (PlayerVoiceSound in AnimSets/player/melee, shove, stomp); no grunt with guns and chainsaws
local BLOWS = { one = "MeleeAttack", two = "MeleeAttack", spear = "MeleeAttack", heavy = "MeleeAttackHeavy", knife = "MeleeStab", barehand = "MeleeShove" }
local CALLS = { "ShoutHey", "ShoutMegaphoneHey", "WhisperPsst", "WhisperHey", "WhisperMegaphonePsst", "WhisperMegaphoneHey", "LureCmon", "LureTsk",
    "JumpLow", "JumpHigh", "ClimbWindow", "Exercise" }
local on, waiting = {}, {}

local function started(emitter, voice, name)
    local now = emitter:isPlaying(voice .. name) == true
    local fresh = now and not on[name]
    on[name] = now
    return fresh
end

function P.echoReset() on, waiting = {}, {} end

-- Every frame while it copies. delay: how long after you, in ms.
function P.echoTick(me, now, delay)
    local emitter, voice = me:getEmitter(), me:getDescriptor():getVoicePrefix()
    for _, name in ipairs(CALLS) do
        if started(emitter, voice, name) then waiting[#waiting + 1] = { name = name, due = now + delay } end
    end
end

-- The grunt that goes with a blow: class = the kind of weapon, stomp = at somebody on the ground.
function P.gruntOf(class, ranged, stomp)
    if ranged then return nil end
    return stomp and "MeleeStomp" or BLOWS[class]
end

-- Hand to the mouth, as you do it (test VO1): which gesture goes with a call, nil = none. Two of each, or a second call right after the
-- first would stay on its last frame.
P.CALL_MS = 2292
local turn = 1
function P.gestureOf(name, sneaking)
    if string.sub(name, 1, 5) ~= "Shout" and string.sub(name, 1, 7) ~= "Whisper" then return nil end
    turn = 3 - turn
    return "act_call" .. (sneaking and "sneak" or "") .. turn
end

-- The next shout or whisper that is due.
function P.callDue(now)
    if waiting[1] and now >= waiting[1].due then return table.remove(waiting, 1).name end
    return nil
end

function P.voiceOf(me, name) return me:getDescriptor():getVoicePrefix() .. name, me:getVoicePitch() end

function P.sayAs(sound, pitch, x, y, z)
    if type(sound) ~= "string" or string.sub(sound, 1, 5) ~= "Voice" then return end
    local e = getWorld():getFreeEmitter(x, y, z)
    local ref = e:playSoundImpl(sound, false, nil)
    if ref == nil or ref == 0 then return P.log("your voice " .. sound .. " doesn't play") end
    e:setParameterValueByName(ref, "CharacterVoicePitch", tonumber(pitch) or 0)
    P.log("in your voice: " .. sound)
end

-- FMG Things in the Dark: MIMIC RISK TEST, the copy has your voice (owner, 2026-12-27). TEST CODE, remove before an upload.
-- The grunt of a swing, a shout, a whisper: the game plays them from your character's own voice and pitch, and tells no mod. So this
-- looks which of them starts, and the copy makes the same one from where it stands. Its quiet undertone goes on beneath.
if isServer() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
local BLOWS = { "MeleeAttack", "MeleeAttackHeavy", "MeleeShove", "MeleeStab", "MeleeStabOnGround", "MeleeStomp" }
local CALLS = { "ShoutHey", "ShoutMegaphoneHey", "WhisperPsst", "WhisperHey", "WhisperMegaphonePsst", "WhisperMegaphoneHey", "LureCmon", "LureTsk",
    "JumpLow", "JumpHigh", "ClimbWindow", "Exercise" }
local on, grunt, waiting = {}, nil, {}
P.GRUNT_MS = 1500                    -- a grunt and the blow it belongs to are never further apart

local function started(emitter, voice, name)
    local now = emitter:isPlaying(voice .. name) == true
    local fresh = now and not on[name]
    on[name] = now
    return fresh
end

function P.echoReset() on, grunt, waiting = {}, nil, {} end

-- Every frame while it copies. shots: your blows it still has to copy; delay: how long after you, in ms.
function P.echoTick(me, now, shots, delay)
    local emitter, voice = me:getEmitter(), me:getDescriptor():getVoicePrefix()
    for _, name in ipairs(BLOWS) do
        if started(emitter, voice, name) then
            local last = shots[#shots]
            if last and last.voice == nil and now - last.at < 300 then last.voice = name       -- the grunt came after the blow
            else grunt = { name = name, at = now } end
        end
    end
    for _, name in ipairs(CALLS) do
        if started(emitter, voice, name) then waiting[#waiting + 1] = { name = name, due = now + delay } end
    end
end

-- The grunt for the blow that lands now.
function P.takeGrunt(now)
    local g = grunt
    grunt = nil
    return g and now - g.at <= P.GRUNT_MS and g.name or nil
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

-- FMG Things in the Dark: lag timing for tests (RM-15). Does something only while the sandbox option "Debug logging" is
-- on. Runs on both sides. A mark (first sight, wake, separation, first draw) logs the slow frames just before it, then
-- every slow frame for the next 5 seconds, each with the time our own Lua took in it and how many map chunks loaded.
-- "Frame" here is the time from one game tick to the next.
local T = FMGThingsInTheDark

T.Timing = T.Timing or {}
local P = T.Timing

P.WINDOW_MS = 5000
P.BEFORE_MS = 2000
P.MAX_LINES = 25        -- per window
-- a server ticks about 10 times a second (100 ms apart), a player's game much faster
P.OWN_MS = 60           -- outside a window: log a server frame when our own Lua took this long (at most one line a second)
local function slowMs() return isServer() and 180 or 50 end
local function side() return isServer() and "server" or "game" end

local parts, chunks = {}, 0       -- this frame: our Lua by name (ms), chunks loaded
local lastTick = nil
local recent = {}                 -- slow frames of the last seconds: { t, text }
local ownLogMs = 0
local window = nil                -- { t0, label, frames, total, worst, lines }

local function on() return T.cfg("DebugLog") == true end

-- local t = P.start() ... P.stop("name", t)
function P.start()
    return on() and T.now() or nil
end

function P.stop(name, t0)
    if t0 then parts[name] = (parts[name] or 0) + (T.now() - t0) end
end

function P.mark(label)
    if not on() then return end
    local now = T.now()
    T.log("[timing " .. side() .. "] MARK " .. label)
    if window == nil then
        for _, f in ipairs(recent) do
            if now - f.t <= P.BEFORE_MS then
                T.log("[timing " .. side() .. "]   " .. (now - f.t) .. " ms before: " .. f.text)
            end
        end
        window = { t0 = now, label = label, frames = 0, total = 0, worst = 0, lines = 0 }
    else
        window.label = label      -- several marks close together: one window, longer
        window.t0 = now
    end
end

local function closeWindow()
    local w = window
    window = nil
    T.log("[timing " .. side() .. "] " .. P.WINDOW_MS .. " ms after '" .. w.label .. "': " .. w.frames .. " frames, average "
        .. string.format("%.0f", w.frames > 0 and w.total / w.frames or 0) .. " ms, worst " .. w.worst .. " ms"
        .. (w.lines > P.MAX_LINES and (", " .. (w.lines - P.MAX_LINES) .. " more slow frames not listed") or ""))
end

local function onTick()
    if not on() then lastTick, window = nil, nil return end
    local now = T.now()
    if lastTick then
        local gap = now - lastTick
        if gap >= slowMs() then
            local own, list = 0, {}
            for name, ms in pairs(parts) do
                own = own + ms
                if ms > 0 then list[#list + 1] = name .. " " .. ms end
            end
            local text = "frame " .. gap .. " ms: our Lua " .. own .. " ms" .. (#list > 0 and " (" .. table.concat(list, ", ") .. ")" or "")
                .. ", " .. chunks .. " chunks loaded"
            recent[#recent + 1] = { t = now, text = text }
            if window == nil and isServer() and own >= P.OWN_MS and now - ownLogMs >= 1000 then
                ownLogMs = now
                T.log("[timing server] slow " .. text)
            end
            if #recent > 12 then table.remove(recent, 1) end
            if window then
                window.lines = window.lines + 1
                if window.lines <= P.MAX_LINES then
                    T.log("[timing " .. side() .. "]   " .. (now - window.t0) .. " ms after '" .. window.label .. "': " .. text)
                end
            end
        end
        if window then
            window.frames, window.total = window.frames + 1, window.total + gap
            if gap > window.worst then window.worst = gap end
        end
    end
    for name in pairs(parts) do parts[name] = 0 end
    chunks = 0
    lastTick = now
    if window and now - window.t0 >= P.WINDOW_MS then closeWindow() end
end

Events.OnTick.Add(onTick)
Events.LoadChunk.Add(function() chunks = chunks + 1 end)

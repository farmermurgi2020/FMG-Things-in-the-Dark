-- TEST ONLY (RM-33). The server's own view of the test player, twice a second.
if not isServer() then return end
local H = FMGTitDHosted
local last = 0

Events.OnServerStarted.Add(function() H.emit("started", {}) end)
Events.OnTick.Add(function()
    local now = getTimestampMs()
    if now - last < 500 then return end
    last = now
    local T = FMGThingsInTheDark
    if T == nil then return end
    for _, p in ipairs(T.players()) do
        H.emit("sample", { who = T.playerKey(p), panic = H.panic(p), counts = T.counts(p) })
    end
end)

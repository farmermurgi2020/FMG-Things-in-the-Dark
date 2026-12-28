-- TEST ONLY (RM-33). Gets from the main menu into the world: login box, spawn place, new character.
-- FMGTitDHostedRun.lua (user, password, test) is written by tools/hosted/run.js for each run and wiped after it.
local H = FMGTitDHosted
local lastStep, lastTell = 0, 0

local function shown(ui) return ui ~= nil and ui:getIsVisible() end

local function step()
    local run, main = H.RUN, MainScreen.instance
    if run == nil or main == nil or main.inGame then return end
    if not isClient() then
        local box = ServerConnectPopup.instance
        if shown(box) then
            H.tries = (H.tries or 0) + 1
            if H.tries > 3 then return "login refused 3 times" end
            box.usernameEntry:setText(run.user)
            box.passwordEntry:setText(run.pass)
            box:onOptionMouseDown({ internal = "CONNECT" })
            return "login sent"
        end
        return
    end
    if shown(MapSpawnSelect.instance) then
        MapSpawnSelect.instance.listbox.selected = 1
        MapSpawnSelect.instance:clickNext()
        return "spawn place chosen"
    end
    if shown(main.charCreationProfession) then
        main.charCreationProfession:onOptionMouseDown({ internal = "NEXT" })
        return "profession screen passed"
    end
    if shown(main.charCreationMain) then
        main.charCreationMain:onOptionMouseDown({ internal = "NEXT" })
        return "character made"
    end
end

Events.OnFETick.Add(function()
    local now = getTimestampMs()
    if now - lastStep < 1500 then return end           -- one screen at a time, each gets a moment to build
    lastStep = now
    local did = step()
    if did then H.emit("menu", { did = did }) end
    if now - lastTell > 10000 then
        lastTell = now
        H.emit("menuwait", { client = isClient(), login = ServerConnectPopup and shown(ServerConnectPopup.instance) or false })
    end
end)
Events.OnConnectFailed.Add(function(message, detail) H.emit("connectfailed", { message = message, detail = detail }) end)

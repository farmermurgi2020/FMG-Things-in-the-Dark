-- 3D models of the Angels and the empty pedestal for Project Viewpoint (Workshop 3809306528), its first and third person
-- view only. The game's own view never uses them and keeps the sprites; without Viewpoint this file does nothing.
-- The files are made by tools/angel_viewpoint.py.

local done = false

local function register()
    if done or not Viewpoint or not Viewpoint.ModelPacks then return end
    local ok, res = pcall(function()
        return Viewpoint.ModelPacks.register("FMGThingsInTheDark", "media/viewpoint/angels.properties")
    end)
    done = ok and res == true
    if not done then print("[FMGThingsInTheDark] Viewpoint models not registered: " .. tostring(res)) end
end

Events.OnGameBoot.Add(register)
Events.OnGameStart.Add(register)


-- =========================================
-- AUTO FARM AURA LOADER
-- Developer: itz_Awad7
-- =========================================

local URL = "https://raw.githubusercontent.com/itzAwad7/AutoFarmAura/main/main.lua"

print("[AutoFarm] Starting Loader...")

local success, err = pcall(function()

    local source = game:HttpGet(URL)

    assert(source and #source > 0, "Empty source")

    local execute = loadstring(source)

    assert(execute, "Loadstring unavailable")

    execute()

end)

if success then
    print("[AutoFarm] Loaded successfully!")
else
    warn("[AutoFarm] Error: " .. tostring(err))
end


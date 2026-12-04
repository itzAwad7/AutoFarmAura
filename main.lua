-- ============================================================
-- SMART AUTO FARM — UNIVERSAL ENERGY SUPPORT
-- يدعم أي Max Energy: 50 / 100 / 145 / 200 / 250 / 1,250 / 2.5K ...
-- Script by: itz_Awad7 (Universal Edition)
-- ============================================================
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Remotes
local System = ReplicatedStorage:WaitForChild("System")
local FarmAuraRemote     = System:WaitForChild("FarmAura")
local StopFarmAuraRemote = System:WaitForChild("StopFarmAura")
local FarmEnergyRemote   = System:WaitForChild("FarmEnergy")
local RebirthRemote      = System:WaitForChild("Rebirth")

-- ============================================================
-- STATE
-- ============================================================
local autoFarmAuraEnabled = false
local autoGainAuraEnabled = false
local autoRebirthEnabled  = false

local MODE_IDLE     = 0
local MODE_RECHARGE = 1
local MODE_FARM     = 2
local currentMode = MODE_IDLE

-- إعدادات
local RECHARGE_INTERVAL = 0.15   -- بين كل FarmEnergy
local FARM_INTERVAL     = 0.30   -- بين كل FarmAura
local FULL_TOLERANCE    = 1      -- لو الفرق <= 1 نعتبرها مليانة (199/200 ✔)
local EMPTY_TOLERANCE   = 1      -- لو current <= 1 نعتبرها فاضية

-- ============================================================
-- UNIVERSAL NUMBER PARSER
-- يحول "1,250" → 1250 | "2.5K" → 2500 | "1.2M" → 1200000
-- ============================================================
local function parseNumber(str)
    if not str then return nil end
    str = str:gsub(",", ""):gsub("%s", "")
    local num, suffix = str:match("^(%d+%.?%d*)([KkMmBbGg]?)$")
    if not num then return nil end
    local n = tonumber(num)
    if not n then return nil end
    suffix = (suffix or ""):upper()
    if suffix == "K" then n = n * 1e3
    elseif suffix == "M" then n = n * 1e6
    elseif suffix == "B" or suffix == "G" then n = n * 1e9 end
    return math.floor(n + 0.5)
end

-- ============================================================
-- UNIVERSAL ENERGY PARSER
-- يدعم "/" و "|" و ":" و "-" و " to "
-- ============================================================
local function parseEnergyText(text)
    if not text then return nil, nil end
    local numPattern = "(%d[%d,%.]*[KkMmBbGg]?)"
    local separators = { "/", "|", ":", "%-", "–", "—", " to " }

    for _, sep in ipairs(separators) do
        local pattern = numPattern .. "%s*" .. sep .. "%s*" .. numPattern
        local cur, max = text:match(pattern)
        if cur and max then
            local c = parseNumber(cur)
            local m = parseNumber(max)
            if c and m and m > 0 then
                return c, m
            end
        end
    end
    return nil, nil
end

-- ============================================================
-- SMART LABEL FINDER
-- يبحث عن الليبل الأكثر احتمالاً إنه شريط الطاقة
-- ============================================================
local cachedEnergyLabel = nil
local lastSearchTime = 0
local ENERGY_KEYWORDS = { "energy", "aura", "power", "mana", "fuel", "stamina", "charge" }

local function scoreLabel(obj, cur, max)
    local score = 0
    local name = (obj.Name or ""):lower()
    local parentName = (obj.Parent and obj.Parent.Name or ""):lower()

    for _, kw in ipairs(ENERGY_KEYWORDS) do
        if name:find(kw)       then score = score + 100 end
        if parentName:find(kw) then score = score + 60  end
    end

    -- max معقول
    if max and max >= 10 and max <= 1e7 then score = score + 20 end

    -- حجم النص
    if obj.TextSize >= 12 and obj.TextSize <= 40 then score = score + 10 end
    if obj.TextSize > 50 then score = score - 100 end
    if obj.TextSize < 10 then score = score - 50  end

    -- prefer label ظاهر
    if obj.Visible then score = score + 5 end
    if obj.AbsoluteSize.X > 30 and obj.AbsoluteSize.Y > 10 then score = score + 5 end

    return score
end

local function findEnergyLabel()
    -- استخدم الـ cache لو لسه شغال
    if cachedEnergyLabel and cachedEnergyLabel.Parent and cachedEnergyLabel.Visible then
        local c, m = parseEnergyText(cachedEnergyLabel.Text)
        if c and m then return cachedEnergyLabel, c, m end
        cachedEnergyLabel = nil
    end

    -- throttle
    if os.clock() - lastSearchTime < 2 then return nil end
    lastSearchTime = os.clock()

    -- ابحث في كل الليبلات
    local best, bestScore, bestC, bestM = nil, -math.huge, nil, nil

    for _, obj in ipairs(playerGui:GetDescendants()) do
        if (obj:IsA("TextLabel") or obj:IsA("TextButton")) and obj.Visible and obj.Text ~= "" then
            local c, m = parseEnergyText(obj.Text)
            if c and m then
                local s = scoreLabel(obj, c, m)
                if s > bestScore then
                    best, bestScore, bestC, bestM = obj, s, c, m
                end
            end
        end
    end

    if best then
        cachedEnergyLabel = best
        print(string.format("[Smart Farm] ✅ لقينا شريط الطاقة: %s → %d / %d",
            best:GetFullName(), bestC, bestM))
        return best, bestC, bestM
    end
    return nil
end

-- ============================================================
-- GET ENERGY (dynamically reads live values)
-- ============================================================
local function getEnergyValues()
    -- 1) اقرأ مباشرة من الـ cache لو موجود
    if cachedEnergyLabel and cachedEnergyLabel.Parent then
        local c, m = parseEnergyText(cachedEnergyLabel.Text)
        if c and m then return c, m end
        cachedEnergyLabel = nil
    end
    -- 2) ابحث من جديد
    local lbl, c, m = findEnergyLabel()
    if lbl then return c, m end
    return nil, nil
end

-- ============================================================
-- REMOTE HELPERS
-- ============================================================
local function fireAura()    pcall(function() FarmAuraRemote:FireServer()     end) end
local function fireEnergy()  pcall(function() FarmEnergyRemote:FireServer()   end) end
local function fireStop()    pcall(function() StopFarmAuraRemote:FireServer() end) end
local function fireRebirth() pcall(function() RebirthRemote:FireServer()      end) end

-- ============================================================
-- CREATE GUI
-- ============================================================
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "AutoFarmGUI"
screenGui.ResetOnSpawn = false
screenGui.Parent = playerGui

local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainFrame"
mainFrame.Size = UDim2.new(0, 250, 0, 380)
mainFrame.Position = UDim2.new(0.5, -125, 0.5, -190)
mainFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
mainFrame.BorderSizePixel = 0
mainFrame.Active = true
mainFrame.Parent = screenGui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = mainFrame

-- TITLE BAR
local titleBar = Instance.new("Frame")
titleBar.Name = "TitleBar"
titleBar.Size = UDim2.new(1, 0, 0, 35)
titleBar.BackgroundColor3 = Color3.fromRGB(45, 45, 60)
titleBar.BorderSizePixel = 0
titleBar.Parent = mainFrame

local titleCorner = Instance.new("UICorner")
titleCorner.CornerRadius = UDim.new(0, 8)
titleCorner.Parent = titleBar

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, -70, 1, 0)
titleLabel.Position = UDim2.new(0, 10, 0, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Text = "Smart Auto Farm"
titleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
titleLabel.TextSize = 16
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = titleBar

local minBtn = Instance.new("TextButton")
minBtn.Name = "MinimizeButton"
minBtn.Size = UDim2.new(0, 28, 0, 28)
minBtn.Position = UDim2.new(1, -34, 0.5, -14)
minBtn.BackgroundColor3 = Color3.fromRGB(70, 70, 90)
minBtn.BorderSizePixel = 0
minBtn.Text = "—"
minBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
minBtn.TextSize = 16
minBtn.Font = Enum.Font.GothamBold
minBtn.Parent = titleBar

local minCorner = Instance.new("UICorner")
minCorner.CornerRadius = UDim.new(0, 6)
minCorner.Parent = minBtn

-- DRAG
local dragging, dragInput, dragStart, startPos
titleBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = mainFrame.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then dragging = false end
        end)
    end
end)
titleBar.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
        dragInput = input
    end
end)
UIS.InputChanged:Connect(function(input)
    if input == dragInput and dragging then
        local delta = input.Position - dragStart
        mainFrame.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + delta.X,
            startPos.Y.Scale, startPos.Y.Offset + delta.Y
        )
    end
end)

-- MINIMIZE
local minimized = false
local fullSize  = mainFrame.Size
local miniSize  = UDim2.new(0, 250, 0, 35)

minBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    if minimized then
        mainFrame.Size = miniSize
        titleLabel.Text = "Smart Farm · itz_Awad7"
        minBtn.Text = "+"
    else
        mainFrame.Size = fullSize
        titleLabel.Text = "Smart Auto Farm"
        minBtn.Text = "—"
    end
end)

-- CONTENT
local content = Instance.new("Frame")
content.Name = "Content"
content.Size = UDim2.new(1, 0, 1, -35)
content.Position = UDim2.new(0, 0, 0, 35)
content.BackgroundTransparency = 1
content.ClipsDescendants = true
content.Parent = mainFrame

-- ============================================================
-- TOGGLE HELPER
-- ============================================================
local toggleRefs = {}

local function createToggle(name, yPosition, callback)
    local toggleBtn = Instance.new("TextButton")
    toggleBtn.Size = UDim2.new(0, 220, 0, 35)
    toggleBtn.Position = UDim2.new(0.5, -110, 0, yPosition)
    toggleBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 75)
    toggleBtn.BorderSizePixel = 0
    toggleBtn.Text = name .. " [OFF]"
    toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    toggleBtn.TextSize = 14
    toggleBtn.Font = Enum.Font.Gotham
    toggleBtn.Parent = content

    local btnCorner = Instance.new("UICorner")
    btnCorner.CornerRadius = UDim.new(0, 6)
    btnCorner.Parent = toggleBtn

    local isOn = false
    local function setState(newState, fireCb)
        isOn = newState
        toggleBtn.Text = name .. (isOn and " [ON]" or " [OFF]")
        toggleBtn.BackgroundColor3 = isOn
            and Color3.fromRGB(0, 120, 60)
            or  Color3.fromRGB(60, 60, 75)
        if fireCb ~= false then pcall(callback, isOn) end
    end

    toggleBtn.MouseButton1Click:Connect(function() setState(not isOn) end)
    toggleRefs[name] = { setState = setState }
    return toggleBtn
end

-- ============================================================
-- LIVE STATUS LABEL (يعرض اللي السكريبت بيقرأه)
-- ============================================================
local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(0, 220, 0, 50)
statusLabel.Position = UDim2.new(0.5, -110, 0, 190)
statusLabel.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
statusLabel.BorderSizePixel = 0
statusLabel.Text = "📊 بانتظار قراءة الطاقة..."
statusLabel.TextColor3 = Color3.fromRGB(100, 255, 180)
statusLabel.TextSize = 13
statusLabel.Font = Enum.Font.GothamBold
statusLabel.TextWrapped = true
statusLabel.Parent = content

local statusCorner = Instance.new("UICorner")
statusCorner.CornerRadius = UDim.new(0, 6)
statusCorner.Parent = statusLabel

-- ============================================================
-- SMART MAIN LOOP (Universal State Machine)
-- ============================================================
task.spawn(function()
    while true do
        local ok = pcall(function()
            local farmOn   = autoFarmAuraEnabled
            local energyOn = autoGainAuraEnabled

            if not farmOn and not energyOn then
                currentMode = MODE_IDLE
                statusLabel.Text = "⏸️ متوقف — فعّل زر للبدء"
                task.wait(0.3)
                return
            end

            local cur, max = getEnergyValues()

            -- ===== Fallback: مش لاقي شريط الطاقة =====
            if not cur or not max or max <= 0 then
                statusLabel.Text = "⚠️ لم يتم العثور على شريط الطاقة\n(وضع احتياطي)"
                if farmOn and energyOn then
                    fireEnergy() task.wait(0.5)
                    fireAura()   task.wait(0.5)
                elseif farmOn then
                    fireAura() task.wait(0.5)
                elseif energyOn then
                    fireEnergy() task.wait(0.5)
                end
                return
            end

            -- حساب الحالة (بدون افتراض رقم ثابت)
            local isFull  = cur >= (max - FULL_TOLERANCE)
            local isEmpty = cur <= EMPTY_TOLERANCE

            -- ===== Transitions =====
            if currentMode == MODE_IDLE then
                if energyOn and not isFull then
                    currentMode = MODE_RECHARGE
                    print(string.format("[Smart Farm] 🔋 بدء الشحن (طاقة %d/%d)", cur, max))
                elseif farmOn and isFull then
                    currentMode = MODE_FARM
                    print(string.format("[Smart Farm] ⚔️ بدء الفارم (طاقة %d/%d)", cur, max))
                elseif farmOn and not energyOn then
                    currentMode = MODE_FARM
                elseif energyOn and not farmOn then
                    currentMode = MODE_RECHARGE
                end
            end

            -- RECHARGE → FARM when full
            if currentMode == MODE_RECHARGE and isFull and farmOn then
                currentMode = MODE_FARM
                print(string.format("[Smart Farm] ✅ اتملت %d/%d → فارم", cur, max))
            end

            -- FARM → RECHARGE when empty
            if currentMode == MODE_FARM and isEmpty and energyOn then
                currentMode = MODE_RECHARGE
                print(string.format("[Smart Farm] 🪫 خلصت 0/%d → شحن", max))
            end

            -- Cancel modes if toggles off
            if currentMode == MODE_RECHARGE and not energyOn then currentMode = MODE_IDLE end
            if currentMode == MODE_FARM     and not farmOn   then currentMode = MODE_IDLE end

            -- ===== Update status label =====
            local pct = math.floor((cur / max) * 100)
            local modeText =
                (currentMode == MODE_FARM)     and "⚔️ FARM" or
                (currentMode == MODE_RECHARGE) and "🔋 RECHARGE" or
                "⏸️ IDLE"
            statusLabel.Text = string.format("📊 %d / %d (%d%%)\n%s", cur, max, pct, modeText)

            -- ===== Execute =====
            if currentMode == MODE_RECHARGE then
                fireEnergy()
                task.wait(RECHARGE_INTERVAL)
            elseif currentMode == MODE_FARM then
                fireAura()
                task.wait(FARM_INTERVAL)
            else
                task.wait(0.3)
            end
        end)

        if not ok then task.wait(1) end
    end
end)

-- ============================================================
-- REBIRTH LOOP (with lock)
-- ============================================================
local rebirthInProgress = false

task.spawn(function()
    while task.wait(3) do
        pcall(function()
            if not autoRebirthEnabled then return end
            if rebirthInProgress then return end

            rebirthInProgress = true
            print("[Smart Farm] 🔁 بدء الريبيرث...")
            fireRebirth()
            task.wait(5)
            rebirthInProgress = false
            print("[Smart Farm] 🔁 انتهى الريبيرث")
        end)
    end
end)

-- ============================================================
-- RESPAWN HANDLER
-- ============================================================
local function onCharacterAdded(character)
    print("[Smart Farm] 🔄 Respawn — انتظار التحميل...")
    task.wait(2)
    if autoRebirthEnabled then task.wait(2) end

    -- reset
    currentMode = MODE_IDLE
    cachedEnergyLabel = nil
    lastSearchTime = 0

    -- إعادة تفعيل متعددة
    if autoFarmAuraEnabled then
        for i = 1, 3 do
            fireAura()
            print("[Smart Farm] 🔄 FarmAura retry " .. i)
            task.wait(0.4)
        end
    end
    if autoGainAuraEnabled then
        for i = 1, 3 do
            fireEnergy()
            print("[Smart Farm] 🔄 FarmEnergy retry " .. i)
            task.wait(0.4)
        end
    end

    -- اعرض الطاقة بعد الـ Respawn
    task.wait(0.5)
    local c, m = getEnergyValues()
    if c and m then
        print(string.format("[Smart Farm] 📊 بعد Respawn: %d / %d", c, m))
    end
end

player.CharacterAdded:Connect(onCharacterAdded)
if player.Character then task.spawn(onCharacterAdded, player.Character) end

-- ============================================================
-- KEEP-ALIVE (يحترم mode)
-- ============================================================
task.spawn(function()
    while task.wait(6) do
        pcall(function()
            if autoFarmAuraEnabled and currentMode == MODE_FARM then fireAura() end
            if autoGainAuraEnabled and currentMode == MODE_RECHARGE then fireEnergy() end
        end)
    end
end)

-- ============================================================
-- BUILD TOGGLES + STOP
-- ============================================================
createToggle("Auto Farm Aura", 10, function(state)
    autoFarmAuraEnabled = state
    if not state then fireStop() end
end)

createToggle("Auto Gain Aura", 55, function(state)
    autoGainAuraEnabled = state
end)

createToggle("Auto Rebirth", 100, function(state)
    autoRebirthEnabled = state
end)

local stopBtn = Instance.new("TextButton")
stopBtn.Size = UDim2.new(0, 220, 0, 35)
stopBtn.Position = UDim2.new(0.5, -110, 0, 145)
stopBtn.BackgroundColor3 = Color3.fromRGB(150, 40, 40)
stopBtn.BorderSizePixel = 0
stopBtn.Text = "STOP ALL"
stopBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
stopBtn.TextSize = 14
stopBtn.Font = Enum.Font.GothamBold
stopBtn.Parent = content

local stopCorner = Instance.new("UICorner")
stopCorner.CornerRadius = UDim.new(0, 6)
stopCorner.Parent = stopBtn

stopBtn.MouseButton1Click:Connect(function()
    autoFarmAuraEnabled = false
    autoGainAuraEnabled = false
    autoRebirthEnabled  = false
    currentMode = MODE_IDLE
    fireStop()
    for _, ref in pairs(toggleRefs) do ref.setState(false, false) end
    statusLabel.Text = "⛔ تم الإيقاف"
    print("[Smart Farm] ⛔ STOP ALL")
end)

-- CREDITS
local credits = Instance.new("TextLabel")
credits.Size = UDim2.new(0, 220, 0, 40)
credits.Position = UDim2.new(0.5, -110, 0, 245)
credits.BackgroundColor3 = Color3.fromRGB(45, 45, 60)
credits.BorderSizePixel = 0
credits.Text = "Script by: itz_Awad7\n🌍 Universal Energy Support"
credits.TextColor3 = Color3.fromRGB(255, 215, 0)
credits.TextSize = 12
credits.Font = Enum.Font.GothamBold
credits.TextWrapped = true
credits.Parent = content

local creditsCorner = Instance.new("UICorner")
creditsCorner.CornerRadius = UDim.new(0, 6)
creditsCorner.Parent = credits

print("[Smart Farm GUI] ✅ Loaded — Universal Energy Support (50/100/145/200/250/...)")

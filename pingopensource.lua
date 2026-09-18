--[[
    Ping Optimizer
    Universal client-side Roblox interface.
    Designed around WindUI with a custom animated status dock.

    Includes the previously requested client features plus:
      • animated modern dashboard
      • FPS / ping / memory / uptime
      • player avatar + Online status
      • executor detection
      • themes + custom neon themes
      • font switching
      • logs panel
      • client optimization toggles
      • Aim / Visuals / Player / CFrame / Misc / Config
      • lightweight animations and status effects

    Note:
      Some executor-only features (loadstring, Drawing, metatable hooks,
      filesystem APIs) are guarded and simply remain unavailable when those
      APIs do not exist. Client-side optimization cannot physically shorten
      the network route to Roblox servers.
]]

--// ===== Services =====
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local Stats = game:GetService("Stats")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local TeleportService = game:GetService("TeleportService")

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera
local Mouse = LocalPlayer:GetMouse()
local StartedAt = os.clock()
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")

--// ===== Cleanup =====
pcall(function()
    local old = GUI_PARENT:FindFirstChild("PingOptimizer_UI")
    if old then old:Destroy() end
    local oldDock = GUI_PARENT:FindFirstChild("PingOptimizer_Dock")
    if oldDock then oldDock:Destroy() end
end)

--// ===== WindUI =====
local WindUI
local loadOk, loadErr = pcall(function()
    WindUI = loadstring(game:HttpGet("https://github.com/Footagesus/WindUI/releases/latest/download/main.lua"))()
end)
if not loadOk or not WindUI then
    warn("[Ping Optimizer] WindUI failed: " .. tostring(loadErr))
    return
end

--// ===== Helpers =====
local function notify(title, content, icon)
    pcall(function()
        WindUI:Notify({
            Title = title,
            Content = content,
            Duration = 3,
            Icon = icon or "info"
        })
    end)
end

local function safeCall(fn, ...)
    local ok, result = pcall(fn, ...)
    return ok, result
end

local function formatTime(sec)
    sec = math.max(0, math.floor(sec))
    local d = math.floor(sec / 86400)
    sec = sec % 86400
    local h = math.floor(sec / 3600)
    sec = sec % 3600
    local m = math.floor(sec / 60)
    local s = sec % 60
    if d > 0 then
        return string.format("%dd %02dh %02dm", d, h, m)
    end
    return string.format("%02d:%02d:%02d", h, m, s)
end

local function detectExecutor()
    local name = "Unknown"
    local version = ""
    pcall(function()
        if identifyexecutor then
            local a, b = identifyexecutor()
            if a and tostring(a) ~= "" then name = tostring(a) end
            if b and tostring(b) ~= "" then version = tostring(b) end
            return
        end
        if getexecutorname then
            name = tostring(getexecutorname())
            return
        end
        if syn then name = "Synapse" return end
        if KRNL_LOADED then name = "KRNL" return end
        if is_sirhurt_closure then name = "SirHurt" return end
        if fluxus then name = "Fluxus" return end
        if SENTINEL_V2 then name = "Sentinel" return end
        if PROTOSMASHER_LOADED then name = "ProtoSmasher" return end
    end)
    if version ~= "" then
        return name .. " " .. version
    end
    return name
end

local ExecutorName = detectExecutor()

local function getPing()
    local value = nil
    pcall(function()
        local serverStats = Stats:FindFirstChild("Network") and Stats.Network:FindFirstChild("ServerStatsItem")
        if serverStats then
            local pingObj = serverStats:FindFirstChild("Data Ping") or serverStats:FindFirstChild("Data Ping (ms)")
            if pingObj then
                local raw = pingObj:GetValueString()
                local number = tonumber(string.match(raw, "[%d%.]+"))
                if number then value = math.floor(number) end
            end
        end
    end)
    if value == nil then
        pcall(function()
            local item = Stats.Network.ServerStatsItem["Data Ping"]
            local raw = item:GetValueString()
            local number = tonumber(string.match(raw, "[%d%.]+"))
            if number then value = math.floor(number) end
        end)
    end
    return value or 0
end

local CurrentFPS = 0
local FPSAccumulator = 0
local FPSFrames = 0
local FPSClock = os.clock()

local function getMemory()
    local memory = 0
    pcall(function()
        memory = math.floor(Stats:GetTotalMemoryUsageMb())
    end)
    return memory
end

--// ===== Settings =====
local Settings = {
    -- Interface
    Theme = "Amethyst",
    Font = "Builder Sans",
    Transparency = 0,
    Acrylic = true,
    DockVisible = true,
    MenuKey = Enum.KeyCode.RightShift,

    -- Optimizer
    OptimizeParticles = false,
    OptimizeTrails = false,
    DisablePostFX = false,
    DisableShadows = false,
    LowGraphics = false,
    HideTerrainDecor = false,
    OptimizeLighting = false,

    -- Aim
    AimEnabled = false,
    SilentAim = false,
    HardLock = false,
    TeamCheck = true,
    IgnoreFriends = true,
    AimPart = "Head",
    AimMode = "Hold",
    AimPriority = "Crosshair",
    AimPrediction = 0,
    AimRadius = 200,
    AimSmooth = 30,
    AimBind = Enum.KeyCode.E,
    TriggerBot = false,
    TriggerDelay = 0.05,
    FOVVisible = true,
    FOVColor = Color3.fromRGB(150, 100, 255),
    RandomFOV = false,

    -- Visuals
    Fullbright = false,
    ESP = false,

    -- Player
    WalkSpeed = 16,
    JumpPower = 50,
    InfiniteJump = false,
    Noclip = false,
    FlyEnabled = false,
    FlySpeed = 60,

    -- CFrame
    CFrameSpeed = false,
    CFrameSpeedValue = 55,
    CFrameJump = false,
    CFrameJumpHeight = 8,
    CFrameFly = false,
    CFrameFlySpeed = 70,
    AirWalk = false,
    ClickTP = false,
    ForwardStep = false,
    StepDistance = 5,
}

getgenv().PingOptimizerConfig = Settings

--// ===== Logs =====
local Logs = {}
local MAX_LOGS = 160
local function log(message, level)
    level = level or "INFO"
    local line = string.format("[%s] [%s] %s", os.date("%H:%M:%S"), level, tostring(message))
    table.insert(Logs, 1, line)
    while #Logs > MAX_LOGS do table.remove(Logs) end
    print("[Ping Optimizer] " .. line)
end

log("UI bootstrap started")
log("Executor: " .. ExecutorName)

--// ===== Themes =====
local CustomThemes = {
    Amethyst = {
        Accent = Color3.fromHex("#8B5CF6"),
        Background = Color3.fromHex("#080A12"),
        Outline = Color3.fromHex("#27213D"),
        Text = Color3.fromHex("#F6F2FF"),
        Placeholder = Color3.fromHex("#827C99"),
        Button = Color3.fromHex("#17142A"),
        Icon = Color3.fromHex("#C4B5FD"),
    },
    OceanNeon = {
        Accent = Color3.fromHex("#38BDF8"),
        Background = Color3.fromHex("#071019"),
        Outline = Color3.fromHex("#123044"),
        Text = Color3.fromHex("#E8F7FF"),
        Placeholder = Color3.fromHex("#7993A4"),
        Button = Color3.fromHex("#0C1C29"),
        Icon = Color3.fromHex("#67E8F9"),
    },
    Aurora = {
        Accent = Color3.fromHex("#34D399"),
        Background = Color3.fromHex("#07110D"),
        Outline = Color3.fromHex("#15382B"),
        Text = Color3.fromHex("#ECFFF7"),
        Placeholder = Color3.fromHex("#789C8D"),
        Button = Color3.fromHex("#0B2018"),
        Icon = Color3.fromHex("#6EE7B7"),
    },
    Crimson = {
        Accent = Color3.fromHex("#FB7185"),
        Background = Color3.fromHex("#12080C"),
        Outline = Color3.fromHex("#3B1620"),
        Text = Color3.fromHex("#FFF1F3"),
        Placeholder = Color3.fromHex("#A18188"),
        Button = Color3.fromHex("#260E15"),
        Icon = Color3.fromHex("#FDA4AF"),
    },
    Monochrome = {
        Accent = Color3.fromHex("#F4F4F5"),
        Background = Color3.fromHex("#090909"),
        Outline = Color3.fromHex("#2B2B2B"),
        Text = Color3.fromHex("#F5F5F5"),
        Placeholder = Color3.fromHex("#898989"),
        Button = Color3.fromHex("#181818"),
        Icon = Color3.fromHex("#D4D4D4"),
    },
}

for name, theme in pairs(CustomThemes) do
    pcall(function()
        WindUI:AddTheme({Name = name, Accent = theme.Accent, Background = theme.Background, Outline = theme.Outline, Text = theme.Text, Placeholder = theme.Placeholder, Button = theme.Button, Icon = theme.Icon})
    end)
end

local ThemeAccent = CustomThemes[Settings.Theme].Accent
local function applyTheme(name)
    Settings.Theme = name
    pcall(function() WindUI:SetTheme(name) end)
    if CustomThemes[name] then ThemeAccent = CustomThemes[name].Accent end
    log("Theme changed to " .. tostring(name))
end

--// ===== Loading screen =====
do
    local gui = Instance.new("ScreenGui")
    gui.Name = "PingOptimizer_Loading"
    gui.IgnoreGuiInset = true
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 9999
    gui.Parent = GUI_PARENT

    local bg = Instance.new("Frame")
    bg.Size = UDim2.fromScale(1, 1)
    bg.BackgroundColor3 = Color3.fromRGB(7, 8, 14)
    bg.BorderSizePixel = 0
    bg.Parent = gui

    local grad = Instance.new("UIGradient")
    grad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(7, 8, 14)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(26, 13, 55)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(7, 8, 14)),
    })
    grad.Rotation = 35
    grad.Parent = bg

    local logo = Instance.new("ImageLabel")
    logo.Size = UDim2.fromOffset(72, 72)
    logo.Position = UDim2.new(0.5, -36, 0.5, -100)
    logo.BackgroundTransparency = 1
    logo.Image = "rbxassetid://97479647106054"
    logo.Parent = bg

    local title = Instance.new("TextLabel")
    title.Size = UDim2.fromOffset(520, 42)
    title.Position = UDim2.new(0.5, -260, 0.5, -10)
    title.BackgroundTransparency = 1
    title.Text = "PING OPTIMIZER"
    title.Font = Enum.Font.GothamBold
    title.TextSize = 28
    title.TextColor3 = Color3.fromRGB(245, 242, 255)
    title.Parent = bg

    local sub = Instance.new("TextLabel")
    sub.Size = UDim2.fromOffset(520, 24)
    sub.Position = UDim2.new(0.5, -260, 0.5, 28)
    sub.BackgroundTransparency = 1
    sub.Text = "Initializing client environment"
    sub.Font = Enum.Font.Gotham
    sub.TextSize = 13
    sub.TextColor3 = Color3.fromRGB(148, 136, 185)
    sub.Parent = bg

    local barBG = Instance.new("Frame")
    barBG.Size = UDim2.fromOffset(420, 5)
    barBG.Position = UDim2.new(0.5, -210, 0.5, 72)
    barBG.BackgroundColor3 = Color3.fromRGB(38, 31, 54)
    barBG.BorderSizePixel = 0
    barBG.Parent = bg
    Instance.new("UICorner", barBG).CornerRadius = UDim.new(1, 0)

    local bar = Instance.new("Frame")
    bar.Size = UDim2.new(0, 0, 1, 0)
    bar.BackgroundColor3 = ThemeAccent
    bar.BorderSizePixel = 0
    bar.Parent = barBG
    Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)

    TweenService:Create(logo, TweenInfo.new(0.75, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {ImageTransparency = 0}):Play()
    TweenService:Create(bar, TweenInfo.new(1.05, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {Size = UDim2.new(1, 0, 1, 0)}):Play()
    task.wait(1.15)
    TweenService:Create(bg, TweenInfo.new(0.45), {BackgroundTransparency = 1}):Play()
    TweenService:Create(title, TweenInfo.new(0.35), {TextTransparency = 1}):Play()
    TweenService:Create(sub, TweenInfo.new(0.35), {TextTransparency = 1}):Play()
    TweenService:Create(logo, TweenInfo.new(0.35), {ImageTransparency = 1}):Play()
    task.wait(0.4)
    gui:Destroy()
end

--// ===== Main WindUI Window =====
local Window = WindUI:CreateWindow({
    Title = "Ping Optimizer",
    Icon = "rbxassetid://97479647106054",
    IconThemed = false,
    Folder = "PingOptimizer",
    Size = UDim2.fromOffset(760, 560),
    MinSize = Vector2.new(620, 440),
    MaxSize = Vector2.new(1050, 760),
    ToggleKey = Settings.MenuKey,
    Transparent = true,
    Acrylic = true,
    Resizable = true,
    SideBarWidth = 205,
    HideSearchBar = false,
    ScrollBarEnabled = false,
    User = {
        Enabled = true,
        Anonymous = false,
    },
})

applyTheme(Settings.Theme)

--// ===== Window helpers =====
local function toggleAcrylic(state)
    Settings.Acrylic = state
    pcall(function()
        if Window.ToggleAcrylic then
            Window:ToggleAcrylic(state)
        elseif WindUI.ToggleAcrylic then
            WindUI:ToggleAcrylic(state)
        end
    end)
end

toggleAcrylic(true)

pcall(function() WindUI:SetFont("rbxassetid://16658221428") end)

pcall(function()
    Window:CreateTopbarButton("theme-switcher", "moon", function()
        local nextTheme = Settings.Theme == "Amethyst" and "OceanNeon" or "Amethyst"
        applyTheme(nextTheme)
        notify("Theme", "Applied: " .. nextTheme, "palette")
    end, 998)
end)

--// ===== Animated status dock =====
local DockGui = Instance.new("ScreenGui")
DockGui.Name = "PingOptimizer_Dock"
DockGui.ResetOnSpawn = false
DockGui.IgnoreGuiInset = true
DockGui.DisplayOrder = 5000
DockGui.Parent = GUI_PARENT

local Dock = Instance.new("Frame")
Dock.Name = "Dock"
Dock.Size = UDim2.fromOffset(365, 112)
Dock.Position = UDim2.new(1, -385, 0, 24)
Dock.BackgroundColor3 = Color3.fromRGB(9, 10, 18)
Dock.BackgroundTransparency = 0.08
Dock.BorderSizePixel = 0
Dock.Parent = DockGui
Instance.new("UICorner", Dock).CornerRadius = UDim.new(0, 18)

local Stroke = Instance.new("UIStroke")
Stroke.Thickness = 1
Stroke.Transparency = 0.4
Stroke.Color = ThemeAccent
Stroke.Parent = Dock

local DockGradient = Instance.new("UIGradient")
DockGradient.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(13, 11, 27)),
    ColorSequenceKeypoint.new(0.55, Color3.fromRGB(14, 12, 30)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(7, 13, 23)),
})
DockGradient.Rotation = 15
DockGradient.Parent = Dock

local Avatar = Instance.new("ImageLabel")
Avatar.Size = UDim2.fromOffset(52, 52)
Avatar.Position = UDim2.fromOffset(14, 13)
Avatar.BackgroundColor3 = Color3.fromRGB(28, 24, 45)
Avatar.BorderSizePixel = 0
Avatar.Parent = Dock
Instance.new("UICorner", Avatar).CornerRadius = UDim.new(0, 14)

pcall(function()
    local content, ready = Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.AvatarBust, Enum.ThumbnailSize.Size100x100)
    if content then Avatar.Image = content end
end)

local OnlineDot = Instance.new("Frame")
OnlineDot.Size = UDim2.fromOffset(10, 10)
OnlineDot.Position = UDim2.fromOffset(57, 57)
OnlineDot.BackgroundColor3 = Color3.fromRGB(75, 255, 150)
OnlineDot.BorderSizePixel = 0
OnlineDot.Parent = Dock
Instance.new("UICorner", OnlineDot).CornerRadius = UDim.new(1, 0)

local NameLabel = Instance.new("TextLabel")
NameLabel.Size = UDim2.fromOffset(235, 23)
NameLabel.Position = UDim2.fromOffset(78, 10)
NameLabel.BackgroundTransparency = 1
NameLabel.Text = LocalPlayer.DisplayName .. "  @" .. LocalPlayer.Name
NameLabel.Font = Enum.Font.GothamBold
NameLabel.TextSize = 14
NameLabel.TextXAlignment = Enum.TextXAlignment.Left
NameLabel.TextColor3 = Color3.fromRGB(245, 240, 255)
NameLabel.Parent = Dock

local StatusLabel = Instance.new("TextLabel")
StatusLabel.Size = UDim2.fromOffset(235, 18)
StatusLabel.Position = UDim2.fromOffset(78, 31)
StatusLabel.BackgroundTransparency = 1
StatusLabel.Text = "●  ONLINE   •   " .. ExecutorName
StatusLabel.Font = Enum.Font.GothamMedium
StatusLabel.TextSize = 11
StatusLabel.TextXAlignment = Enum.TextXAlignment.Left
StatusLabel.TextColor3 = Color3.fromRGB(117, 244, 162)
StatusLabel.Parent = Dock

local Metrics = Instance.new("TextLabel")
Metrics.Size = UDim2.fromOffset(265, 34)
Metrics.Position = UDim2.fromOffset(14, 73)
Metrics.BackgroundTransparency = 1
Metrics.Text = "FPS  --   |   Ping  --   |   Uptime 00:00:00"
Metrics.Font = Enum.Font.Code
Metrics.TextSize = 11
Metrics.TextXAlignment = Enum.TextXAlignment.Left
Metrics.TextColor3 = Color3.fromRGB(177, 166, 205)
Metrics.Parent = Dock

local Spinner = Instance.new("ImageLabel")
Spinner.Size = UDim2.fromOffset(40, 40)
Spinner.Position = UDim2.new(1, -52, 0, 14)
Spinner.BackgroundTransparency = 1
Spinner.Image = "rbxassetid://97479647106054"
Spinner.Parent = Dock

local Glow = Instance.new("ImageLabel")
Glow.Size = UDim2.fromOffset(75, 75)
Glow.Position = UDim2.new(1, -70, 0, -18)
Glow.BackgroundTransparency = 1
Glow.Image = "rbxassetid://97479647106054"
Glow.ImageTransparency = 0.88
Glow.ZIndex = 0
Glow.Parent = Dock
Spinner.ZIndex = 2

-- Dragging for dock
local dragging = false
local dragStart, startPos
Dock.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = Dock.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then dragging = false end
        end)
    end
end)
UIS.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        Dock.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)

-- Dock hover animation
Dock.MouseEnter:Connect(function()
    TweenService:Create(Dock, TweenInfo.new(0.2, Enum.EasingStyle.Quint), {Size = UDim2.fromOffset(375, 118)}):Play()
end)
Dock.MouseLeave:Connect(function()
    TweenService:Create(Dock, TweenInfo.new(0.2, Enum.EasingStyle.Quint), {Size = UDim2.fromOffset(365, 112)}):Play()
end)

local function setDockVisible(state)
    Settings.DockVisible = state
    Dock.Visible = state
    log("Status dock " .. (state and "enabled" or "disabled"))
end

local function updateDockAccent()
    Stroke.Color = ThemeAccent
    Spinner.ImageColor3 = ThemeAccent
    Glow.ImageColor3 = ThemeAccent
end
updateDockAccent()

--// ===== Drawing FOV =====
local circle
pcall(function()
    circle = Drawing.new("Circle")
    circle.Visible = false
    circle.Radius = Settings.AimRadius
    circle.Thickness = 1.6
    circle.Filled = false
    circle.Color = Settings.FOVColor
    circle.Transparency = 0.95
end)

--// ===== Core player helpers =====
local function character()
    return LocalPlayer.Character
end

local function humanoid()
    local char = character()
    return char and char:FindFirstChildOfClass("Humanoid")
end

local function root()
    local char = character()
    return char and char:FindFirstChild("HumanoidRootPart")
end

local function alive(char)
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    return hum and hum.Health > 0
end

local function center()
    Camera = Workspace.CurrentCamera
    return Camera.ViewportSize / 2
end

local function inFov(point)
    return (center() - Vector2.new(point.X, point.Y)).Magnitude <= Settings.AimRadius
end

local function isEnemy(plr)
    if not Settings.TeamCheck then return true end
    if not plr.Team then return true end
    return not (LocalPlayer.Team and plr.Team == LocalPlayer.Team)
end

local function isFriend(plr)
    if not Settings.IgnoreFriends then return false end
    local ok, friends = pcall(function() return LocalPlayer:GetFriendsOnline() end)
    if ok and friends then
        for _, f in ipairs(friends) do
            if f.VisitorId == plr.UserId or f.Username == plr.Name then
                return true
            end
        end
    end
    return false
end

local function getAimPart(char)
    local wanted = Settings.AimPart
    if wanted == "Chest" then wanted = "UpperTorso" end
    if wanted == "Body" then wanted = "LowerTorso" end
    if wanted == "Random" then
        wanted = ({"Head", "UpperTorso", "LowerTorso", "HumanoidRootPart"})[math.random(1,4)]
    end
    return char and (char:FindFirstChild(wanted) or char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
end

local function getTarget()
    local candidates = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Character and alive(plr.Character) and isEnemy(plr) and not isFriend(plr) then
            local part = getAimPart(plr.Character)
            if part then
                local sp, onScreen = Camera:WorldToViewportPoint(part.Position)
                if onScreen and inFov(sp) then
                    local screenDist = (Vector2.new(sp.X, sp.Y) - center()).Magnitude
                    local worldDist = (Camera.CFrame.Position - part.Position).Magnitude
                    local health = plr.Character:FindFirstChildOfClass("Humanoid") and plr.Character:FindFirstChildOfClass("Humanoid").Health or 100
                    table.insert(candidates, {part = part, screen = screenDist, world = worldDist, health = health})
                end
            end
        end
    end
    if #candidates == 0 then return nil end
    table.sort(candidates, function(a,b)
        if Settings.AimPriority == "Health" then return a.health < b.health end
        if Settings.AimPriority == "Distance" then return a.world < b.world end
        return a.screen < b.screen
    end)
    return candidates[1].part
end

local function smoothAim(position)
    local current = Camera.CFrame
    local target = CFrame.lookAt(current.Position, position)
    local smooth = math.clamp(Settings.AimSmooth / 100, 0, 1)
    local lerp = smooth <= 0 and 1 or (1 - math.exp(-smooth * 7 / 60))
    Camera.CFrame = current:Lerp(target, lerp)
end

--// ===== Optimizer state =====
local SavedPartProperties = {}
local SavedPostFX = {}
local SavedTrails = {}
local SavedParticles = {}
local SavedShadowSetting = Lighting.GlobalShadows

local function optimizeParticles(enable)
    for _, inst in ipairs(Workspace:GetDescendants()) do
        if inst:IsA("ParticleEmitter") then
            if enable then
                if SavedParticles[inst] == nil then SavedParticles[inst] = {Rate = inst.Rate, Lifetime = inst.Lifetime} end
                inst.Rate = math.min(inst.Rate, 5)
                local life = inst.Lifetime
                inst.Lifetime = NumberRange.new(math.min(life.Min, 0.65), math.min(life.Max, 0.9))
            elseif SavedParticles[inst] then
                inst.Rate = SavedParticles[inst].Rate
                inst.Lifetime = SavedParticles[inst].Lifetime
            end
        end
    end
    if not enable then SavedParticles = {} end
end

local function optimizeTrails(enable)
    for _, inst in ipairs(Workspace:GetDescendants()) do
        if inst:IsA("Trail") then
            if enable then
                if SavedTrails[inst] == nil then SavedTrails[inst] = inst.Lifetime end
                inst.Lifetime = math.min(inst.Lifetime, 0.08)
            elseif SavedTrails[inst] then
                inst.Lifetime = SavedTrails[inst]
            end
        end
    end
    if not enable then SavedTrails = {} end
end

local function optimizePostFX(enable)
    for _, inst in ipairs(Lighting:GetChildren()) do
        if inst:IsA("BloomEffect") or inst:IsA("BlurEffect") or inst:IsA("ColorCorrectionEffect") or inst:IsA("SunRaysEffect") or inst:IsA("DepthOfFieldEffect") then
            if enable then
                if SavedPostFX[inst] == nil then SavedPostFX[inst] = inst.Enabled end
                inst.Enabled = false
            elseif SavedPostFX[inst] ~= nil then
                inst.Enabled = SavedPostFX[inst]
            end
        end
    end
    if not enable then SavedPostFX = {} end
end

local function optimizeShadows(enable)
    if enable then
        SavedShadowSetting = Lighting.GlobalShadows
        Lighting.GlobalShadows = false
    else
        Lighting.GlobalShadows = SavedShadowSetting
    end
end

local function optimizeLighting(enable)
    if enable then
        SavedPartProperties.__lighting = {
            Brightness = Lighting.Brightness,
            EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale,
            EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
        }
        Lighting.EnvironmentDiffuseScale = 0
        Lighting.EnvironmentSpecularScale = 0
    elseif SavedPartProperties.__lighting then
        local x = SavedPartProperties.__lighting
        Lighting.Brightness = x.Brightness
        Lighting.EnvironmentDiffuseScale = x.EnvironmentDiffuseScale
        Lighting.EnvironmentSpecularScale = x.EnvironmentSpecularScale
        SavedPartProperties.__lighting = nil
    end
end

--// Low graphics is intentionally conservative: only local visual effects.
local function applyLowGraphics(enable)
    optimizeParticles(enable)
    optimizeTrails(enable)
    optimizePostFX(enable)
    optimizeShadows(enable)
end

--//// ===== ESP =====
local ESPObjects = {}
local function clearESP()
    for plr, obj in pairs(ESPObjects) do
        if obj then pcall(function() obj:Destroy() end) end
        ESPObjects[plr] = nil
    end
end

local function buildESP(plr)
    if plr == LocalPlayer or not plr.Character then return end
    if ESPObjects[plr] and ESPObjects[plr].Parent then return end
    local highlight = Instance.new("Highlight")
    highlight.Name = "PO_ESP"
    highlight.FillTransparency = 0.85
    highlight.OutlineTransparency = 0.25
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    highlight.FillColor = Color3.fromRGB(108, 80, 255)
    highlight.OutlineColor = ThemeAccent
    highlight.Adornee = plr.Character
    highlight.Parent = GUI_PARENT
    ESPObjects[plr] = highlight
end

local function setESP(enable)
    Settings.ESP = enable
    if not enable then
        clearESP()
        return
    end
    for _, plr in ipairs(Players:GetPlayers()) do buildESP(plr) end
end

Players.PlayerAdded:Connect(function(plr)
    plr.CharacterAdded:Connect(function()
        task.wait(0.5)
        if Settings.ESP then buildESP(plr) end
    end)
end)

Players.PlayerRemoving:Connect(function(plr)
    if ESPObjects[plr] then
        pcall(function() ESPObjects[plr]:Destroy() end)
        ESPObjects[plr] = nil
    end
end)

--// ===== Fly =====
local flyBV, flyBG
local function destroyFlyObjects()
    if flyBV then flyBV:Destroy() flyBV = nil end
    if flyBG then flyBG:Destroy() flyBG = nil end
    local h = humanoid()
    if h then h.PlatformStand = false end
end

local function setClassicFly(enable)
    Settings.FlyEnabled = enable
    if enable then
        local hrp = root()
        if not hrp then return end
        local h = humanoid()
        if h then h.PlatformStand = true end
        flyBV = Instance.new("BodyVelocity")
        flyBV.MaxForce = Vector3.new(1e5, 1e5, 1e5)
        flyBV.Parent = hrp
        flyBG = Instance.new("BodyGyro")
        flyBG.MaxTorque = Vector3.new(1e5, 1e5, 1e5)
        flyBG.P = 1e4
        flyBG.Parent = hrp
    else
        destroyFlyObjects()
    end
end

--// ===== CFrame systems =====
local lastCFrameJump = 0
local function getMoveVector()
    Camera = Workspace.CurrentCamera
    local v = Vector3.zero
    if UIS:IsKeyDown(Enum.KeyCode.W) then v += Camera.CFrame.LookVector end
    if UIS:IsKeyDown(Enum.KeyCode.S) then v -= Camera.CFrame.LookVector end
    if UIS:IsKeyDown(Enum.KeyCode.A) then v -= Camera.CFrame.RightVector end
    if UIS:IsKeyDown(Enum.KeyCode.D) then v += Camera.CFrame.RightVector end
    return v
end

local function cframeSpeedStep(dt)
    if not Settings.CFrameSpeed or Settings.CFrameFly or Settings.FlyEnabled then return end
    local hrp = root()
    local hum = humanoid()
    if not hrp or not hum or hum.Sit then return end
    local mv = getMoveVector()
    if mv.Magnitude > 0.01 then
        mv = Vector3.new(mv.X, 0, mv.Z).Unit
        hrp.CFrame = hrp.CFrame + mv * Settings.CFrameSpeedValue * dt
    end
end

local function cframeFlyStep(dt)
    if not Settings.CFrameFly then return end
    local hrp = root()
    if not hrp then return end
    local move = getMoveVector()
    local vertical = 0
    if UIS:IsKeyDown(Enum.KeyCode.Space) then vertical += 1 end
    if UIS:IsKeyDown(Enum.KeyCode.LeftShift) then vertical -= 1 end
    if move.Magnitude > 0.01 then move = move.Unit else move = Vector3.zero end
    local final = move + Vector3.new(0, vertical, 0)
    if final.Magnitude > 1 then final = final.Unit end
    hrp.CFrame = hrp.CFrame + final * Settings.CFrameFlySpeed * dt
    if move.Magnitude > 0.01 then
        hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + Vector3.new(move.X, 0, move.Z))
    end
end

local function cframeForwardStep()
    local hrp = root()
    if not hrp then return end
    hrp.CFrame = hrp.CFrame + Camera.CFrame.LookVector * Settings.StepDistance
end

--// ===== Silent aim hook =====
local silentHooked = false
local oldIndex = nil
local function applySilentHook()
    if silentHooked or not getrawmetatable or not setreadonly or not newcclosure then return false end
    local ok = pcall(function()
        local mt = getrawmetatable(game)
        oldIndex = mt.__index
        setreadonly(mt, false)
        mt.__index = newcclosure(function(self, key)
            if Settings.SilentAim and Settings.AimEnabled then
                local target = getTarget()
                local isMouse = self == Mouse or tostring(self) == "Mouse"
                if isMouse and target and (key == "Hit" or key == "Target") then
                    if key == "Hit" then return CFrame.new(target.Position) end
                    return target
                end
            end
            return oldIndex(self, key)
        end)
        setreadonly(mt, true)
        silentHooked = true
    end)
    if ok then log("Silent Aim hook enabled") end
    return ok
end

local function removeSilentHook()
    if not silentHooked or not getrawmetatable then return end
    pcall(function()
        local mt = getrawmetatable(game)
        setreadonly(mt, false)
        mt.__index = oldIndex
        setreadonly(mt, true)
    end)
    silentHooked = false
    oldIndex = nil
    log("Silent Aim hook removed")
end

--// ===== Tabs =====
local Dashboard = Window:Tab({Title = "Dashboard", Icon = "layout-dashboard"})
local Optimizer = Window:Tab({Title = "Optimizer", Icon = "gauge"})
local AimTab = Window:Tab({Title = "Aim", Icon = "crosshair"})
local VisualsTab = Window:Tab({Title = "Visuals", Icon = "eye"})
local PlayerTab = Window:Tab({Title = "Player", Icon = "user-round"})
local CFrameTab = Window:Tab({Title = "CFrame", Icon = "move-3d"})
local MiscTab = Window:Tab({Title = "Misc", Icon = "wrench"})
local LogsTab = Window:Tab({Title = "Logs", Icon = "scroll-text"})
local AppearanceTab = Window:Tab({Title = "Appearance", Icon = "palette"})
local ConfigTab = Window:Tab({Title = "Config", Icon = "save"})
local AboutTab = Window:Tab({Title = "About", Icon = "info"})

-- Dashboard
Dashboard:Paragraph({
    Title = "Client Performance Console",
    Desc = "Universal client-side toolkit • Search is available from the top bar • " .. tostring(ExecutorName),
    Image = "activity",
    ImageSize = 22,
})

local perfParagraph = Dashboard:Paragraph({
    Title = "Live Telemetry",
    Desc = "FPS: --\nPing: --\nMemory: -- MB\nUptime: 00:00:00",
    Image = "chart-no-axes-combined",
    ImageSize = 22,
})

Dashboard:Paragraph({
    Title = "Session",
    Desc = "Player: " .. LocalPlayer.DisplayName .. " (@" .. LocalPlayer.Name .. ")\nPlaceId: " .. tostring(game.PlaceId) .. "\nJobId: " .. tostring(game.JobId),
    Image = "user-round",
    ImageSize = 22,
})

Dashboard:Section({Title = "Quick Actions", Opened = true})
Dashboard:Button({
    Title = "Smart Optimize",
    Desc = "Applies conservative client-side visual optimizations",
    Icon = "wand-sparkles",
    Color = ThemeAccent,
    Callback = function()
        Settings.OptimizeParticles = true
        Settings.OptimizeTrails = true
        Settings.DisablePostFX = true
        Settings.DisableShadows = true
        applyLowGraphics(true)
        optimizeLighting(true)
        Settings.LowGraphics = true
        log("Smart Optimize applied")
        notify("Optimizer", "Conservative optimizations enabled", "zap")
    end,
})

Dashboard:Button({
    Title = "Restore Visuals",
    Desc = "Restores changes made by the optimizer",
    Icon = "rotate-ccw",
    Callback = function()
        Settings.OptimizeParticles = false
        Settings.OptimizeTrails = false
        Settings.DisablePostFX = false
        Settings.DisableShadows = false
        Settings.LowGraphics = false
        optimizeParticles(false)
        optimizeTrails(false)
        optimizePostFX(false)
        optimizeShadows(false)
        optimizeLighting(false)
        log("Visual settings restored")
        notify("Optimizer", "Visual changes restored", "refresh-cw")
    end,
})

-- Optimizer
Optimizer:Paragraph({Title = "Client Optimizer", Desc = "These options reduce local rendering/effect work. They do not change Roblox's network route or guarantee a lower server ping.", Image = "gauge", ImageSize = 22})
Optimizer:Toggle({Title = "Optimize Particles", Desc = "Reduce particle emission and lifetime", Value = false, Callback = function(v) Settings.OptimizeParticles = v optimizeParticles(v) log("Particles optimizer: "..tostring(v)) end})
Optimizer:Toggle({Title = "Optimize Trails", Desc = "Shorten trail lifetimes", Value = false, Callback = function(v) Settings.OptimizeTrails = v optimizeTrails(v) log("Trails optimizer: "..tostring(v)) end})
Optimizer:Toggle({Title = "Disable Post Effects", Desc = "Disable Bloom / Blur / ColorCorrection / DOF / SunRays", Value = false, Callback = function(v) Settings.DisablePostFX = v optimizePostFX(v) log("Post effects: "..tostring(v)) end})
Optimizer:Toggle({Title = "Disable Global Shadows", Desc = "Turn off dynamic global shadows", Value = false, Callback = function(v) Settings.DisableShadows = v optimizeShadows(v) log("Global shadows: "..tostring(v)) end})
Optimizer:Toggle({Title = "Optimize Lighting", Desc = "Reduce environment diffuse/specular work", Value = false, Callback = function(v) Settings.OptimizeLighting = v optimizeLighting(v) log("Lighting optimizer: "..tostring(v)) end})
Optimizer:Toggle({Title = "Low Graphics Preset", Desc = "Enable a combined conservative preset", Value = false, Callback = function(v) Settings.LowGraphics = v applyLowGraphics(v) log("Low Graphics: "..tostring(v)) end})
Optimizer:Button({Title = "Refresh Optimizations", Icon = "refresh-cw", Callback = function() applyLowGraphics(Settings.LowGraphics) optimizeParticles(Settings.OptimizeParticles) optimizeTrails(Settings.OptimizeTrails) optimizePostFX(Settings.DisablePostFX) optimizeShadows(Settings.DisableShadows) optimizeLighting(Settings.OptimizeLighting) notify("Optimizer", "Settings refreshed", "check") end})

-- Aim
AimTab:Paragraph({Title = "Targeting", Desc = "Previous Aim controls are kept in this new interface.", Image = "crosshair", ImageSize = 22})
AimTab:Toggle({Title = "Enable Aim", Value = false, Callback = function(v) Settings.AimEnabled = v if not v and circle then circle.Visible = false end log("Aim: "..tostring(v)) end})
AimTab:Toggle({Title = "Silent Aim", Desc = "Executor hook; unavailable in normal Studio LocalScripts", Value = false, Callback = function(v) Settings.SilentAim = v if v then applySilentHook() else removeSilentHook() end log("Silent Aim: "..tostring(v)) end})
AimTab:Toggle({Title = "Hard Lock", Value = false, Callback = function(v) Settings.HardLock = v log("Hard Lock: "..tostring(v)) end})
AimTab:Toggle({Title = "Team Check", Value = true, Callback = function(v) Settings.TeamCheck = v end})
AimTab:Toggle({Title = "Ignore Friends", Value = true, Callback = function(v) Settings.IgnoreFriends = v end})
AimTab:Toggle({Title = "Trigger Bot", Desc = "Click when the selected target is under crosshair", Value = false, Callback = function(v) Settings.TriggerBot = v log("Trigger Bot: "..tostring(v)) end})
AimTab:Dropdown({Title = "Aim Part", Values = {"Head","Chest","Body","Random"}, Value = "Head", Callback = function(v) Settings.AimPart = v end})
AimTab:Dropdown({Title = "Priority", Values = {"Crosshair","Distance","Health"}, Value = "Crosshair", Callback = function(v) Settings.AimPriority = v end})
AimTab:Dropdown({Title = "Mode", Values = {"Hold","Toggle"}, Value = "Hold", Callback = function(v) Settings.AimMode = v end})
AimTab:Dropdown({Title = "Bind", Values = {"E","Q","R","F","C","V","LeftShift","LeftControl"}, Value = "E", Callback = function(v) Settings.AimBind = Enum.KeyCode[v] or Enum.KeyCode.E end})
AimTab:Slider({Title = "FOV Radius", Value = {Min = 30, Max = 600, Default = 200}, Step = 5, Callback = function(v) Settings.AimRadius = v if circle then circle.Radius = v end end})
AimTab:Slider({Title = "Smoothness", Value = {Min = 0, Max = 100, Default = 30}, Step = 1, Callback = function(v) Settings.AimSmooth = v end})
AimTab:Slider({Title = "Prediction", Value = {Min = 0, Max = 100, Default = 0}, Step = 1, Callback = function(v) Settings.AimPrediction = v / 100 end})
AimTab:Slider({Title = "Trigger Delay (ms)", Value = {Min = 1, Max = 300, Default = 50}, Step = 1, Callback = function(v) Settings.TriggerDelay = v / 1000 end})

-- Visuals
VisualsTab:Paragraph({Title = "Visual Layer", Desc = "Lightweight visuals designed to sit beside the performance tools.", Image = "eye", ImageSize = 22})
VisualsTab:Toggle({Title = "Show FOV", Value = true, Callback = function(v) Settings.FOVVisible = v if circle then circle.Visible = v and Settings.AimEnabled end end})
VisualsTab:Toggle({Title = "Rainbow FOV", Value = false, Callback = function(v) Settings.RandomFOV = v end})
VisualsTab:Colorpicker({Title = "FOV Color", Default = Settings.FOVColor, Callback = function(c) Settings.FOVColor = c if circle then circle.Color = c end end})
VisualsTab:Toggle({Title = "Fullbright", Desc = "Client-side world visibility", Value = false, Callback = function(v) Settings.Fullbright = v if v then Lighting.Brightness = 3 Lighting.ClockTime = 14 Lighting.GlobalShadows = false Lighting.FogEnd = 1000000 else Lighting.Brightness = 1 Lighting.ClockTime = 12 Lighting.GlobalShadows = SavedShadowSetting Lighting.FogEnd = 100000 end log("Fullbright: "..tostring(v)) end})
VisualsTab:Toggle({Title = "ESP", Desc = "Simple Highlight-based player outlines", Value = false, Callback = setESP})

-- Player
PlayerTab:Paragraph({Title = "Movement", Desc = "Classic movement controls from the previous interface.", Image = "person-standing", ImageSize = 22})
PlayerTab:Slider({Title = "WalkSpeed", Value = {Min = 16, Max = 250, Default = 16}, Step = 1, Callback = function(v) Settings.WalkSpeed = v local h = humanoid() if h then h.WalkSpeed = v end end})
PlayerTab:Slider({Title = "JumpPower", Value = {Min = 50, Max = 500, Default = 50}, Step = 5, Callback = function(v) Settings.JumpPower = v local h = humanoid() if h then h.JumpPower = v h.UseJumpPower = true end end})
PlayerTab:Toggle({Title = "Infinite Jump", Value = false, Callback = function(v) Settings.InfiniteJump = v log("Infinite Jump: "..tostring(v)) end})
PlayerTab:Toggle({Title = "Noclip", Value = false, Callback = function(v) Settings.Noclip = v log("Noclip: "..tostring(v)) end})
PlayerTab:Toggle({Title = "Classic Fly", Value = false, Callback = function(v) setClassicFly(v) log("Classic Fly: "..tostring(v)) end})
PlayerTab:Slider({Title = "Fly Speed", Value = {Min = 10, Max = 300, Default = 60}, Step = 5, Callback = function(v) Settings.FlySpeed = v end})

-- CFrame
CFrameTab:Paragraph({Title = "CFrame Movement", Desc = "Additional movement modes requested previously. They directly reposition your character locally and may be corrected by server-side replication.", Image = "move-3d", ImageSize = 22})
CFrameTab:Toggle({Title = "CFrame Speed", Value = false, Callback = function(v) Settings.CFrameSpeed = v log("CFrame Speed: "..tostring(v)) end})
CFrameTab:Slider({Title = "CFrame Speed", Value = {Min = 10, Max = 250, Default = 55}, Step = 1, Callback = function(v) Settings.CFrameSpeedValue = v end})
CFrameTab:Toggle({Title = "CFrame Jump", Value = false, Callback = function(v) Settings.CFrameJump = v log("CFrame Jump: "..tostring(v)) end})
CFrameTab:Slider({Title = "Jump Height", Value = {Min = 2, Max = 30, Default = 8}, Step = 1, Callback = function(v) Settings.CFrameJumpHeight = v end})
CFrameTab:Toggle({Title = "CFrame Fly", Value = false, Callback = function(v) Settings.CFrameFly = v log("CFrame Fly: "..tostring(v)) end})
CFrameTab:Slider({Title = "CFrame Fly Speed", Value = {Min = 10, Max = 300, Default = 70}, Step = 5, Callback = function(v) Settings.CFrameFlySpeed = v end})
CFrameTab:Toggle({Title = "Air Walk", Value = false, Callback = function(v) Settings.AirWalk = v log("Air Walk: "..tostring(v)) end})
CFrameTab:Toggle({Title = "Click Teleport", Value = false, Callback = function(v) Settings.ClickTP = v log("Click TP: "..tostring(v)) end})
CFrameTab:Toggle({Title = "Forward Step", Value = false, Callback = function(v) Settings.ForwardStep = v log("Forward Step: "..tostring(v)) end})
CFrameTab:Slider({Title = "Step Distance", Value = {Min = 1, Max = 30, Default = 5}, Step = 1, Callback = function(v) Settings.StepDistance = v end})
CFrameTab:Paragraph({Title = "CFrame Fly Controls", Desc = "WASD = move • Space = up • LeftShift = down"})

-- Misc
MiscTab:Paragraph({Title = "Utilities", Desc = "Extra scripts and safe utility actions from the previous hub.", Image = "wrench", ImageSize = 22})

local function runExternal(url, title)
    if not loadstring or not game.HttpGet then
        notify("Unavailable", "This executor does not expose loadstring/HttpGet", "circle-alert")
        log(title .. " unavailable", "WARN")
        return
    end
    task.spawn(function()
        local ok, err = pcall(function()
            loadstring(game:HttpGet(url))()
        end)
        if ok then
            notify(title, "Loaded", "check")
            log(title .. " loaded")
        else
            notify(title, tostring(err), "x")
            log(title .. " error: " .. tostring(err), "ERROR")
        end
    end)
end

MiscTab:Button({Title = "Infinite Yield", Desc = "Admin-style utility commands", Icon = "terminal", Callback = function() runExternal("https://raw.githubusercontent.com/EdgeIY/infiniteyield/master/source", "Infinite Yield") end})
MiscTab:Button({Title = "Nameless Admin", Desc = "Utility/admin command hub", Icon = "shield-check", Callback = function() runExternal("https://raw.githubusercontent.com/FilteringEnabled/NamelessAdmin/main/Source", "Nameless Admin") end})
MiscTab:Button({Title = "Dark Dex", Desc = "Explorer utility", Icon = "database", Callback = function() runExternal("https://raw.githubusercontent.com/Babyhamsta/RBLX_Scripts/main/Universal/Loadstring.lua", "Dark Dex") end})
MiscTab:Button({Title = "SimpleSpy", Desc = "Remote inspection utility", Icon = "radar", Callback = function() runExternal("https://raw.githubusercontent.com/78n/SimpleSpy/main/SimpleSpy.lua", "SimpleSpy") end})
MiscTab:Button({Title = "Hydroxide", Desc = "Remote debugging utility", Icon = "bug", Callback = function() runExternal("https://raw.githubusercontent.com/Upbolt/Hydroxide/master/src/hydroxide.lua", "Hydroxide") end})
MiscTab:Section({Title = "Server / Character", Opened = true})
MiscTab:Button({Title = "Rejoin Server", Icon = "rotate-ccw", Callback = function() pcall(function() TeleportService:Teleport(game.PlaceId, LocalPlayer) end) end})
MiscTab:Button({Title = "Reset Character", Icon = "refresh-ccw", Callback = function() local c = character() if c then c:BreakJoints() end end})
MiscTab:Button({Title = "Unlock First Person", Icon = "scan", Callback = function() LocalPlayer.CameraMode = Enum.CameraMode.Classic notify("Camera", "Classic camera restored", "camera") end})
MiscTab:Section({Title = "Diagnostics", Opened = true})
MiscTab:Button({Title = "Print Client Info", Icon = "terminal", Callback = function() print("PlaceId:", game.PlaceId, "JobId:", game.JobId, "Executor:", ExecutorName, "FPS:", CurrentFPS, "Ping:", getPing()) end})
MiscTab:Button({Title = "Clear Output Logs", Icon = "trash-2", Callback = function() Logs = {} notify("Logs", "Cleared", "trash-2") end})

-- Logs
local logParagraph = LogsTab:Paragraph({Title = "Live Log", Desc = table.concat(Logs, "\n"), Image = "scroll-text", ImageSize = 22})
LogsTab:Input({Title = "Log Filter", Placeholder = "Search text...", Callback = function(value) end})
LogsTab:Button({Title = "Clear Logs", Icon = "trash-2", Callback = function() Logs = {} logParagraph:SetDesc("No logs yet.") end})
LogsTab:Button({Title = "Refresh Logs", Icon = "refresh-cw", Callback = function() logParagraph:SetDesc(#Logs > 0 and table.concat(Logs, "\n") or "No logs yet.") end})
LogsTab:Button({Title = "Copy Logs", Icon = "copy", Callback = function() if setclipboard then pcall(setclipboard, table.concat(Logs, "\n")) notify("Logs", "Copied to clipboard", "copy") else notify("Logs", "setclipboard is unavailable", "circle-alert") end end})

-- Appearance
AppearanceTab:Paragraph({Title = "Personalize", Desc = "Theme, font, transparency and dock controls. WindUI supports global font/theme changes.", Image = "palette", ImageSize = 22})
local themeNames = {}
for name in pairs(CustomThemes) do table.insert(themeNames, name) end
for name in pairs(WindUI:GetThemes()) do if not table.find(themeNames, name) then table.insert(themeNames, name) end end
table.sort(themeNames)
AppearanceTab:Dropdown({Title = "Theme", Values = themeNames, Value = Settings.Theme, SearchBarEnabled = true, MenuWidth = 300, Callback = function(v) applyTheme(v) updateDockAccent() notify("Theme", "Applied: "..tostring(v), "palette") end})
local FontMap = {
    ["Builder Sans"] = "rbxassetid://16658221428",
    ["Builder Mono"] = "rbxassetid://16658246179",
    ["Rajdhani"] = "rbxassetid://12187375422",
    ["Source Sans"] = "rbxasset://fonts/families/SourceSansPro.json",
    ["Roboto"] = "rbxasset://fonts/families/Roboto.json",
    ["Roboto Mono"] = "rbxasset://fonts/families/RobotoMono.json",
    ["Ubuntu"] = "rbxasset://fonts/families/Ubuntu.json",
}
local fontNames = {}
for name in pairs(FontMap) do table.insert(fontNames, name) end
table.sort(fontNames)
AppearanceTab:Dropdown({Title = "Font", Values = fontNames, Value = Settings.Font, SearchBarEnabled = true, MenuWidth = 260, Callback = function(v) Settings.Font = v pcall(function() WindUI:SetFont(FontMap[v]) end) log("Font: "..v) end})
AppearanceTab:Slider({Title = "Window Transparency", Value = {Min = 0, Max = 0.75, Default = Settings.Transparency}, Step = 0.05, Callback = function(v) Settings.Transparency = v pcall(function() Window:SetBackgroundTransparency(v) end) end})
AppearanceTab:Toggle({Title = "Acrylic", Value = Settings.Acrylic, Callback = toggleAcrylic})
AppearanceTab:Toggle({Title = "Status Dock", Value = true, Callback = setDockVisible})
AppearanceTab:Keybind({Title = "Menu Key", Value = "RightShift", Callback = function(v) local key = Enum.KeyCode[v] if key then Settings.MenuKey = key Window:SetToggleKey(key) log("Menu key: "..v) end end})
AppearanceTab:Button({Title = "Animate Dock", Icon = "sparkles", Callback = function() local old = Dock.Position local out = UDim2.new(1, 20, old.Y.Scale, old.Y.Offset) Dock.Position = out TweenService:Create(Dock, TweenInfo.new(0.45, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {Position = old}):Play() end})

-- Config
ConfigTab:Paragraph({Title = "Local Configuration", Desc = "Saves feature settings when executor filesystem APIs are available.", Image = "save", ImageSize = 22})
local configName = "default"
ConfigTab:Input({Title = "Config Name", Value = "default", Placeholder = "my-config", Callback = function(v) configName = tostring(v or "default") end})

local CONFIG_FILE_BASE = "PingOptimizer_"
local function serialize()
    local data = {}
    for k,v in pairs(Settings) do
        if typeof(v) == "Color3" then
            data[k] = {__type="Color3", r=v.R, g=v.G, b=v.B}
        elseif typeof(v) == "EnumItem" then
            data[k] = {__type="EnumItem", enum=tostring(v.EnumType), name=v.Name}
        elseif type(v) ~= "table" then
            data[k] = v
        end
    end
    return HttpService:JSONEncode(data)
end

local function applySerialized(data)
    for k,v in pairs(data) do
        if Settings[k] ~= nil then
            if type(v) == "table" and v.__type == "Color3" then
                Settings[k] = Color3.new(v.r,v.g,v.b)
            elseif type(v) == "table" and v.__type == "EnumItem" then
                local e = Enum[v.enum]
                if e and e[v.name] then Settings[k] = e[v.name] end
            else
                Settings[k] = v
            end
        end
    end
end

ConfigTab:Button({Title = "Save Config", Icon = "save", Callback = function()
    if not writefile then notify("Config", "writefile is unavailable", "circle-alert") return end
    local path = CONFIG_FILE_BASE .. configName .. ".json"
    local ok, err = pcall(function() writefile(path, serialize()) end)
    if ok then log("Config saved: "..path) notify("Config", "Saved "..configName, "check") else notify("Config", tostring(err), "x") end
end})
ConfigTab:Button({Title = "Load Config", Icon = "folder-open", Callback = function()
    if not (isfile and readfile and isfile(CONFIG_FILE_BASE .. configName .. ".json")) then notify("Config", "Config not found", "circle-alert") return end
    local ok, err = pcall(function() applySerialized(HttpService:JSONDecode(readfile(CONFIG_FILE_BASE .. configName .. ".json"))) end)
    if ok then
        if circle then circle.Radius = Settings.AimRadius circle.Color = Settings.FOVColor end
        applyTheme(Settings.Theme)
        pcall(function() WindUI:SetFont(FontMap[Settings.Font] or FontMap["Builder Sans"]) end)
        setDockVisible(Settings.DockVisible)
        updateDockAccent()
        log("Config loaded: "..configName)
        notify("Config", "Loaded "..configName, "check")
    else notify("Config", tostring(err), "x") end
end})
ConfigTab:Button({Title = "Delete Config", Icon = "trash-2", Callback = function() local path = CONFIG_FILE_BASE .. configName .. ".json" if delfile and isfile and isfile(path) then delfile(path) notify("Config", "Deleted", "trash-2") else notify("Config", "Config not found", "circle-alert") end end})
ConfigTab:Button({Title = "Reset Feature Defaults", Icon = "rotate-ccw", Callback = function()
    Settings.WalkSpeed = 16 Settings.JumpPower = 50 Settings.FlySpeed = 60 Settings.CFrameSpeedValue = 55 Settings.CFrameFlySpeed = 70 Settings.AimRadius = 200 Settings.AimSmooth = 30 Settings.AimPrediction = 0
    Settings.AimEnabled = false Settings.SilentAim = false Settings.TriggerBot = false Settings.Noclip = false Settings.FlyEnabled = false Settings.CFrameSpeed = false Settings.CFrameJump = false Settings.CFrameFly = false Settings.AirWalk = false Settings.ClickTP = false
    destroyFlyObjects()
    removeSilentHook()
    notify("Config", "Feature defaults restored", "refresh-cw")
    log("Feature defaults restored")
end})

-- About
AboutTab:Paragraph({Title = "Ping Optimizer", Desc = "Universal client-side interface with animated telemetry, performance controls, appearance customization and the previously requested client features.", Image = "cpu", ImageSize = 24})
AboutTab:Paragraph({Title = "Environment", Desc = "Executor: " .. ExecutorName .. "\nPlaceId: " .. tostring(game.PlaceId) .. "\nJobId: " .. tostring(game.JobId), Image = "terminal", ImageSize = 22})
AboutTab:Paragraph({Title = "Status", Desc = "Online • UI active • telemetry updating", Image = "radio", ImageSize = 22})

--// ===== Input / runtime loops =====
UIS.InputBegan:Connect(function(input, gameProcessed)
    if input.KeyCode == Enum.KeyCode.Space and Settings.InfiniteJump and not gameProcessed then
        local h = humanoid()
        if h then h:ChangeState(Enum.HumanoidStateType.Jumping) end
    end

    if input.KeyCode == Settings.AimBind and not gameProcessed and Settings.AimEnabled then
        if Settings.AimMode == "Toggle" then
            Settings._AimActive = not Settings._AimActive
        else
            Settings._AimActive = true
        end
    end

    if input.KeyCode == Enum.KeyCode.Space and Settings.CFrameJump and not gameProcessed then
        local hrp = root()
        if hrp and os.clock() - lastCFrameJump > 0.25 then
            lastCFrameJump = os.clock()
            hrp.CFrame = hrp.CFrame + Vector3.new(0, Settings.CFrameJumpHeight, 0)
        end
    end

    if input.KeyCode == Enum.KeyCode.F and Settings.ForwardStep and not gameProcessed then
        cframeForwardStep()
    end

    if input.UserInputType == Enum.UserInputType.MouseButton1 and Settings.ClickTP and not gameProcessed then
        local hrp = root()
        if hrp and Mouse.Hit then
            hrp.CFrame = CFrame.new(Mouse.Hit.Position + Vector3.new(0, 3, 0))
        end
    end
end)

UIS.InputEnded:Connect(function(input)
    if input.KeyCode == Settings.AimBind and Settings.AimMode == "Hold" then
        Settings._AimActive = false
    end
end)

-- Noclip
RunService.Stepped:Connect(function()
    if not Settings.Noclip then return end
    local c = character()
    if not c then return end
    for _,p in ipairs(c:GetDescendants()) do
        if p:IsA("BasePart") then p.CanCollide = false end
    end
end)

-- Classic Fly
RunService.RenderStepped:Connect(function()
    if Settings.FlyEnabled and flyBV and flyBG then
        local mv = getMoveVector()
        local vertical = 0
        if UIS:IsKeyDown(Enum.KeyCode.Space) then vertical += 1 end
        if UIS:IsKeyDown(Enum.KeyCode.LeftShift) then vertical -= 1 end
        local final = mv
        if final.Magnitude > 0.01 then final = final.Unit * Settings.FlySpeed else final = Vector3.zero end
        final += Vector3.new(0, vertical * Settings.FlySpeed, 0)
        flyBV.Velocity = final
        flyBG.CFrame = Camera.CFrame
    end
    cframeSpeedStep(1/60)
    cframeFlyStep(1/60)
end)

-- Aim / trigger / metrics + spinner
local triggerClock = 0
RunService.RenderStepped:Connect(function(dt)
    FPSAccumulator += dt
    FPSFrames += 1
    if os.clock() - FPSClock >= 0.5 then
        CurrentFPS = math.floor(FPSFrames / math.max(FPSAccumulator, 0.001) + 0.5)
        FPSAccumulator = 0
        FPSFrames = 0
        FPSClock = os.clock()
    end

    Spinner.Rotation = (Spinner.Rotation + dt * 85) % 360
    Glow.Rotation = (Glow.Rotation - dt * 22) % 360
    Glow.ImageTransparency = 0.85 + math.sin(os.clock() * 2.1) * 0.05

    if circle then
        if Settings.RandomFOV then
            circle.Color = Color3.fromHSV((os.clock() * 0.08) % 1, 0.8, 1)
        else
            circle.Color = Settings.FOVColor
        end
        local active = Settings.AimEnabled and (Settings._AimActive == true)
        circle.Visible = active and Settings.FOVVisible
        circle.Position = center()
        circle.Radius = Settings.AimRadius
        if active and not Settings.SilentAim then
            local target = getTarget()
            if target then
                local predicted = target.Position
                local rootPart = target.Parent and target.Parent:FindFirstChild("HumanoidRootPart")
                if rootPart and Settings.AimPrediction > 0 then
                    predicted += rootPart.AssemblyLinearVelocity * Settings.AimPrediction * 0.1
                end
                smoothAim(predicted)
            end
        end
    end

    if Settings.TriggerBot and Settings.AimEnabled then
        if os.clock() - triggerClock >= Settings.TriggerDelay then
            local target = getTarget()
            if target then
                local sp = Camera:WorldToViewportPoint(target.Position)
                local dist = (Vector2.new(sp.X, sp.Y) - center()).Magnitude
                if dist <= 14 then
                    triggerClock = os.clock()
                    if mouse1click then pcall(mouse1click) end
                end
            end
        end
    end
end)

-- Telemetry refresh
local telemetryClock = 0
local logClock = 0
RunService.Heartbeat:Connect(function(dt)
    telemetryClock += dt
    logClock += dt
    if telemetryClock >= 0.5 then
        telemetryClock = 0
        local ping = getPing()
        local uptime = formatTime(os.clock() - StartedAt)
        Metrics.Text = string.format("FPS  %d   |   Ping  %d ms   |   Uptime %s", CurrentFPS, ping, uptime)
        perfParagraph:SetDesc(string.format("FPS: %d\nPing: %d ms\nMemory: %d MB\nUptime: %s\nExecutor: %s", CurrentFPS, ping, getMemory(), uptime, ExecutorName))
    end
    if logClock >= 0.35 then
        logClock = 0
        if #Logs > 0 then
            local text = table.concat(Logs, "\n")
            pcall(function() logParagraph:SetDesc(text) end)
        end
    end
end)

-- Character respawn handling
LocalPlayer.CharacterAdded:Connect(function(char)
    task.wait(0.8)
    local h = char:FindFirstChildOfClass("Humanoid")
    if h then
        h.WalkSpeed = Settings.WalkSpeed
        h.JumpPower = Settings.JumpPower
        h.UseJumpPower = true
    end
    if Settings.FlyEnabled then
        destroyFlyObjects()
        task.wait(0.2)
        setClassicFly(true)
    end
    if Settings.ESP then task.wait(0.4) setESP(true) end
end)

-- Cleanup / final status
pcall(function()
    Window:OnClose(function()
        log("Window closed")
    end)
end)

pcall(function()
    Window:OnDestroy(function()
        removeSilentHook()
        destroyFlyObjects()
        clearESP()
        if DockGui then DockGui:Destroy() end
        if circle then circle.Visible = false end
        log("UI destroyed")
    end)
end)

applyTheme(Settings.Theme)
updateDockAccent()
setDockVisible(true)

notify("Ping Optimizer", "Interface loaded • RightShift opens the menu", "sparkles")
log("Interface loaded successfully")
print("[Ping Optimizer] Loaded. Executor: " .. ExecutorName .. " | Menu: RightShift")

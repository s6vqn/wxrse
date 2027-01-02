-- =============================================================
--  SYMBIOTE + CUSTOM AIMLOCK  (sariling aimbot system)
--  Main: SYMBIOTE (s6vqn/assist/script.lua)
--  Aimlock: sariling code — Always On / Toggle [E] / Hold Right Click
--  Ilagay sa executor, tapos execute. Done.
-- =============================================================

-- ---------- 1) LOAD ANG MAIN SYMBIOTE ----------
local SYMBIOTE_URL = "https://raw.githubusercontent.com/s6vqn/assist/refs/heads/main/script.lua"
task.spawn(function()
    local ok, err = pcall(function()
        local src = game:HttpGet(SYMBIOTE_URL)
        loadstring(src, "=SYMBIOTE_MAIN")()
    end)
    if not ok then warn("[AIMLOCK] SYMBIOTE load failed: " .. tostring(err)) end
end)

-- ---------- 2) SARILING AIMLOCK SYSTEM ----------
local Players       = game:GetService("Players")
local RunService    = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace     = game:GetService("Workspace")

local LP     = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

-- ==== MODES ====
-- "always"  = laging naka-lock habang naka-enable
-- "toggle"  = pindutin ang E para i-on/off
-- "hold"    = habang hawak ang Right Click, locked ka
local MODE = "toggle"          -- default: Toggle E
local TOGGLE_KEY = Enum.KeyCode.E

local CONFIG = {
    enabled       = true,       -- master switch (ini-toggle lang ng mode system)
    hitbox        = "Head",     -- "Head" / "UpperTorso" / "HumanoidRootPart"
    fov           = 150,        -- screen radius (pixels)
    show_fov      = true,
    fov_color     = Color3.fromRGB(120, 255, 120),
    prediction    = 0.135,      -- velocity * prediction (bullet travel comp)
    smoothing     = 0.28,       -- 0 = instant, 1 = super slow (lock feel)
    team_check    = true,
    visible_check = true,
    click_teleport_silent = false, -- true = silent-style hit redirection
}

-- ==== FOV Circle ====
local fov_circle = Drawing.new("Circle")
fov_circle.Thickness = 1.5
fov_circle.NumSides  = 64
fov_circle.Radius    = CONFIG.fov
fov_circle.Filled    = false
fov_circle.Visible   = false
fov_circle.Color     = CONFIG.fov_color

-- ==== Helpers ====
local function team_ok(plr)
    if not CONFIG.team_check then return true end
    return plr.Team ~= LP.Team or plr.Team == nil
end

local function visible_ok(part)
    if not CONFIG.visible_check then return true end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { LP.Character, Camera }
    local hit = Workspace:Raycast(Camera.CFrame.Position, part.Position - Camera.CFrame.Position, params)
    return hit and hit.Instance:IsDescendantOf(part.Parent)
end

local function get_target()
    local best, best_dist = nil, CONFIG.fov
    local vp = Camera.ViewportSize
    local center = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP and team_ok(plr) then
            local char = plr.Character
            local hum  = char and char:FindFirstChildOfClass("Humanoid")
            local part = char and char:FindFirstChild(CONFIG.hitbox)
            if hum and hum.Health > 0 and part then
                local pos, on_screen = Camera:WorldToViewportPoint(part.Position)
                if on_screen then
                    local dist = (Vector2.new(pos.X, pos.Y) - center).Magnitude
                    if dist < best_dist and visible_ok(part) then
                        best, best_dist = plr, dist
                    end
                end
            end
        end
    end
    return best
end

local function aim_pos(plr)
    local char = plr and plr.Character
    local part = char and char:FindFirstChild(CONFIG.hitbox)
    if not part then return nil end
    return part.Position + (part.AssemblyLinearVelocity * CONFIG.prediction)
end

-- ==== ACTIVATION LOGIC ====
local toggled  = false   -- para sa "toggle" mode
local holding  = false   -- para sa "hold" mode (RightMouseButtonDown)

UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == TOGGLE_KEY and MODE == "toggle" then
        toggled = not toggled
        print("[AIMLOCK] toggle:", toggled and "ON" or "OFF")
    elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
        holding = true
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        holding = false
    end
end)

local function is_active()
    if not CONFIG.enabled then return false end
    if MODE == "always" then return true end
    if MODE == "toggle" then return toggled end
    if MODE == "hold"   then return holding end
    return false
end

-- ==== MAIN LOOP (aim lock) ====
local locked = nil
RunService.RenderStepped:Connect(function()
    -- FOV circle
    local vp = Camera.ViewportSize
    fov_circle.Position = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    fov_circle.Radius   = CONFIG.fov
    fov_circle.Color    = CONFIG.fov_color
    fov_circle.Visible  = CONFIG.enabled and CONFIG.show_fov

    if not is_active() then locked = nil return end
    locked = get_target()
    if not locked then return end
    local pos = aim_pos(locked)
    if not pos then return end
    -- smooth camera lock (HBSS-style na "naka-dikit" ang crosshair)
    local goal = CFrame.new(Camera.CFrame.Position, pos)
    Camera.CFrame = Camera.CFrame:Lerp(goal, 1 - math.clamp(CONFIG.smoothing, 0, 1))
end)

-- ==== SILENT MODE (opsyonal, hook mouse Hit/Target) ====
if CONFIG.click_teleport_silent then
    local Mouse = LP:GetMouse()
    local old
    old = hookmetamethod(game, "__index", function(self, key)
        if CONFIG.enabled and self == Mouse and (key == "Hit" or key == "Target") then
            local t = get_target()
            local pos = t and aim_pos(t)
            if pos then
                if key == "Hit" then return CFrame.new(pos) end
                if key == "Target" then
                    local part = t.Character and t.Character:FindFirstChild(CONFIG.hitbox)
                    if part then return part end
                end
            end
        end
        return old(self, key)
    end)
end

-- ==== CONTROL TAB UI (sariling natin, hiwalay sa SYMBIOTE menu) ====
local ScreenGui
do
    ScreenGui = Instance.new("ScreenGui")
    ScreenGui.Name = "AIMLOCK_TAB"
    ScreenGui.ResetOnSpawn = false
    pcall(function() ScreenGui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
    if not ScreenGui.Parent then ScreenGui.Parent = LP:WaitForChild("PlayerGui") end

    local frame = Instance.new("Frame")
    frame.Size = UDim2.fromOffset(190, 168)
    frame.Position = UDim2.fromOffset(12, 300)
    frame.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
    frame.BorderSizePixel = 0
    frame.Active = true
    frame.Draggable = true
    frame.Parent = ScreenGui

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, 0, 0, 24)
    title.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
    title.BorderSizePixel = 0
    title.Font = Enum.Font.Code
    title.TextSize = 12
    title.TextColor3 = Color3.fromRGB(120, 255, 120)
    title.Text = " AIMLOCK  [mode: " .. string.upper(MODE) .. "]"
    title.Parent = frame

    -- mode buttons
    local function mk_btn(text, y, cb)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(1, -10, 0, 26)
        b.Position = UDim2.fromOffset(5, y)
        b.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
        b.BorderSizePixel = 0
        b.Font = Enum.Font.Code
        b.TextSize = 12
        b.TextColor3 = Color3.new(1, 1, 1)
        b.Text = text
        b.Parent = frame
        b.MouseButton1Click:Connect(function()
            cb()
            title.Text = " AIMLOCK  [mode: " .. string.upper(MODE) .. "]"
        end)
        return b
    end

    mk_btn("Always On", 30, function() MODE = "always" end)
    mk_btn("Toggle [E]", 62, function() MODE = "toggle" end)
    mk_btn("Hold Right Click", 94, function() MODE = "hold" end)

    -- master on/off
    mk_btn("ENABLE / DISABLE", 126, function()
        CONFIG.enabled = not CONFIG.enabled
    end)
end

-- ==== EXPORT (para kilala ng DZ_METHODS ng SYMBIOTE) ====
local genv = (type(getgenv) == "function" and getgenv()) or _G
genv.DZ_METHODS = genv.DZ_METHODS or {}
genv.DZ_METHODS.aimlock = {
    config     = CONFIG,
    set_mode   = function(m) MODE = m end,
    get_target = get_target,
    unload     = function()
        if fov_circle then fov_circle:Remove() end
        if ScreenGui then ScreenGui:Destroy() end
        print("[AIMLOCK] unloaded")
    end,
}

print("[AIMLOCK] loaded — Always On / Toggle E / Hold Right Click — drag ang tab para ilipat")

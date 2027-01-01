-- =============================================================
--  SYMBIOTE
--  Insert = hide/show menu (rebindable) | U = soft aim | Y = recoil | K = ESP | F4 = unload
-- =============================================================
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace        = game:GetService("Workspace")
local GuiService       = game:GetService("GuiService")

-- auto-execute safe: wait until the game, the local player and the camera exist
if not game:IsLoaded() then game.Loaded:Wait() end
repeat task.wait() until Players.LocalPlayer
local LP = Players.LocalPlayer
repeat task.wait() until Workspace.CurrentCamera
pcall(function() LP:WaitForChild("PlayerGui", 10) end)

local DZ_VERSION = "v4.2"
print("[DZ] load start (" .. DZ_VERSION .. " - SYMBIOTE)")

do
    local ge = (type(getgenv) == "function" and getgenv()) or _G
    if ge.DZ_METHODS and ge.DZ_METHODS.unload then pcall(ge.DZ_METHODS.unload) end
end

-- remove leftovers of older scripts (their outlines would stack on top of these and look thicker)
do
    local ge = (type(getgenv) == "function" and getgenv()) or _G
    for _, k in ipairs({ "__CamlockEspCleanup", "__CamlockCleanup", "__ChamsCleanup" }) do
        if ge[k] then pcall(ge[k]) end
    end
    for _, n in ipairs({ "CamlockStep", "ChamsStep", "SoftAimStep" }) do
        pcall(function() RunService:UnbindFromRenderStep(n) end)
    end
    local roots = {}
    pcall(function() table.insert(roots, game:GetService("CoreGui")) end)
    if LP:FindFirstChild("PlayerGui") then table.insert(roots, LP.PlayerGui) end
    if gethui then
        local okG, h = pcall(gethui)
        if okG and h then table.insert(roots, h) end
    end
    for _, root in ipairs(roots) do
        for _, c in ipairs(root:GetChildren()) do
            if c.Name == "ChamsHolder" or c.Name == "CamlockBtn" or c.Name == "ExilWatermark" then
                pcall(function() c:Destroy() end)
            end
        end
    end
end

local CONFIG = {
    force_player_gui = false,            -- true = put overlay straight into PlayerGui (if the menu never shows)
    unload_key = Enum.KeyCode.F4,
    cursor_key = Enum.KeyCode.LeftAlt,
    whitelist = {},                      -- ["Nickname" or UserId] = true — never draw / aim

    esp = {
        enabled        = true,
        key            = Enum.KeyCode.K,
        hp_bar         = true,
        include_npcs   = true,
        team_check     = false,       -- true = hide teammates
        max_outlines   = 20,
        max_distance   = 10000,
        fade_start     = 100,
        fade_end       = 800,
        fade_far       = 0.1,
        strength       = 90,          -- outline opacity % (Silhouette style)
        outline_mode   = "Silhouette",  -- "Silhouette" (Highlight, fixed width) or "Box" (3D box, real adjustable thickness)
        box_thick      = 3,           -- 1..10, thickness of the Box style
        fill           = 0,           -- 0..80 % body tint inside the outline (Silhouette style)
        show_name      = true,        -- Displayname + @Username above the player (menu only, no key)
        name_color     = Color3.fromRGB(255, 255, 255),
        name_rainbow   = false,
        name_dist      = 600,
        hp_w           = 3.5,         -- HP bar width (studs)
        hp_h           = 6,           -- HP bar height (hundredths of a stud)
        name_small     = false,       -- true = name tag is as small as the HP bar (scales with distance like the bar)
        name_size      = 13,          -- Displayname text size
        sub_size       = 10,          -- @Username text size
        enemy_rainbow  = false,       -- rainbow outline for players
        npc_rainbow    = false,       -- rainbow outline for NPCs
        enemy_color    = Color3.fromRGB(255, 0, 0),
        npc_color      = Color3.fromRGB(255, 128, 0),
    },

    aim = {
        enabled       = false,
        key           = Enum.KeyCode.U,
        sensitivity   = 5,        -- 1 (gentle) .. 10 (fast pull)
        max_deg       = 120,      -- camera turn speed limit (deg/sec)
        ease_in       = 0.25,     -- seconds: pull ramps up smoothly after locking on
        smooth_aim    = 18,       -- anti-jitter (12-30)
        lead          = 0.17,     -- prediction (seconds), 0 = off
        predict_fall  = true,
        trace         = 1,        -- 0-1: how closely the camera follows the target's movement
        break_speed   = 28,       -- mouse px/frame: the lock releases when you move the mouse faster than this
        lock_radius = 0.8,   -- anti-shake: stop correcting when the aim is within this many degrees of the target
        show_line = true,   -- line from the crosshair to the point the aim is pulling toward
        sticky        = true,
        include_npcs  = true,
        fov           = 110,
        max_distance  = 5000,
        team_check    = true,
        wall_check    = true,
        hit_part      = "Head",
        show_fov      = true,
        fov_color     = Color3.fromRGB(255, 255, 255),
        fov_rainbow   = false,
    },

    team = {
        mode   = "auto",                 -- "auto" = squad first, then faction · "squad" · "faction" · "none"
        debug  = false,
        key    = nil,
        manual = nil,
    },
}

-- ==== team check ====

local SQUAD_KEYWORDS = { "squad", "party", "group", "lobby" }
local FACTION_KEYWORDS = { "faction", "team", "side", "allegiance", "clan", "guild" }

local TEAM = {
    squad = nil,
    faction = nil,
    attempts = 0,
    last_report = "",
}

local function classify(key)
    local n = string.lower(key)
    for _, k in ipairs(SQUAD_KEYWORDS) do
        if string.find(n, k, 1, true) then return "squad" end
    end
    for _, k in ipairs(FACTION_KEYWORDS) do
        if string.find(n, k, 1, true) then return "faction" end
    end
    return nil
end

local function primitive(v)
    local t = type(v)
    return t == "string" or t == "number" or t == "boolean"
end

local function desc_read(plr, desc)
    if not desc then return nil end
    if desc.scope == "team" then
        local t = plr.Team
        return t and tostring(t) or nil
    end
    local root
    if desc.scope == "char" then
        root = plr.Character
    elseif desc.scope == "leaderstats" then
        root = plr:FindFirstChild("leaderstats")
    else
        root = plr
    end
    if not root then return nil end

    if desc.kind == "attr" then
        local v = root:GetAttribute(desc.key)
        return (v ~= nil and primitive(v)) and tostring(v) or nil
    end

    local obj = root
    for _, step in ipairs(desc.path) do
        obj = obj:FindFirstChild(step)
        if not obj then return nil end
    end
    if obj:IsA("ValueBase") and primitive(obj.Value) then
        return tostring(obj.Value)
    end
    return nil
end

local function desc_str(desc)
    if not desc then return "none" end
    if desc.scope == "team" then return "Player.Team" end
    if desc.kind == "attr" then return string.format("%s.attr '%s'", desc.scope, desc.key) end
    return string.format("%s.%s", desc.scope, table.concat(desc.path, "."))
end

local function collect_candidates()
    local map = {}
    local function add(class, desc)
        map[class] = map[class] or {}
        map[class][desc_str(desc)] = desc
    end
    local function add_values(scope, container)
        for _, c in ipairs(container:GetChildren()) do
            if c:IsA("ValueBase") and primitive(c.Value) then
                local cls = classify(c.Name)
                if cls then add(cls, { scope = scope, kind = "value", path = { c.Name } }) end
            end
        end
    end

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr.Team ~= nil then
            add("faction", { scope = "team" })
        end
        for k, v in pairs(plr:GetAttributes()) do
            if primitive(v) then
                local cls = classify(k)
                if cls then add(cls, { scope = "player", kind = "attr", key = k }) end
            end
        end
        add_values("player", plr)
        for _, c in ipairs(plr:GetChildren()) do
            if c:IsA("Folder") or c:IsA("Configuration") then
                for _, sc in ipairs(c:GetChildren()) do
                    if sc:IsA("ValueBase") and primitive(sc.Value) then
                        local cls = classify(sc.Name)
                        if cls then
                            add(cls, { scope = "player", kind = "value", path = { c.Name, sc.Name } })
                        end
                    end
                end
            end
        end
        local ls = plr:FindFirstChild("leaderstats")
        if ls then add_values("leaderstats", ls) end
        local char = plr.Character
        if char then
            for k, v in pairs(char:GetAttributes()) do
                if primitive(v) then
                    local cls = classify(k)
                    if cls then add(cls, { scope = "char", kind = "attr", key = k }) end
                end
            end
            add_values("char", char)
        end
    end
    return map
end

local function score(desc)
    local distinct, count, mine = {}, 0, false
    for _, plr in ipairs(Players:GetPlayers()) do
        local v = desc_read(plr, desc)
        if v ~= nil then
            count = count + 1
            distinct[v] = true
            if plr == LP then mine = true end
        end
    end
    local d = 0
    for _ in pairs(distinct) do d = d + 1 end
    return mine, count, d, distinct
end

local function resolve_team()
    local best = { squad = nil, faction = nil }
    local reports = { squad = "none", faction = "none" }

    if CONFIG.team.key then
        for _, desc in ipairs({
            { scope = "player", kind = "attr", key = CONFIG.team.key },
            { scope = "player", kind = "value", path = { CONFIG.team.key } },
            { scope = "leaderstats", kind = "value", path = { CONFIG.team.key } },
            { scope = "char", kind = "attr", key = CONFIG.team.key },
            { scope = "char", kind = "value", path = { CONFIG.team.key } },
        }) do
            local _, count = score(desc)
            if count > 0 then
                local class = classify(CONFIG.team.key) or "faction"
                best[class] = desc
                reports[class] = desc_str(desc) .. " (forced)"
                break
            end
        end
    else
        local candidates = collect_candidates()
        for class, list in pairs(candidates) do
            local winner = nil
            for _, desc in pairs(list) do
                local mine, count, d, distinct = score(desc)
                if mine and count >= 2 and d >= 2 then
                    if winner == nil or d > winner.d or (d == winner.d and count > winner.count) then
                        winner = { desc = desc, d = d, count = count, distinct = distinct }
                    end
                end
            end
            if winner then
                best[class] = winner.desc
                local vals = {}
                for v in pairs(winner.distinct) do
                    vals[#vals + 1] = v
                    if #vals >= 4 then break end
                end
                reports[class] = string.format("%s (%d vals: %s)", desc_str(winner.desc), winner.d, table.concat(vals, "/"))
            end
        end
    end

    TEAM.squad = best.squad
    TEAM.faction = best.faction
    TEAM.attempts = TEAM.attempts + 1

    local report = string.format("team[%s]: squad = %s · faction = %s", CONFIG.team.mode, reports.squad, reports.faction)
    if CONFIG.team.debug and report ~= TEAM.last_report then
        TEAM.last_report = report
        print("[DZ] " .. report)
    end
    if CONFIG.team.debug and not best.squad and not best.faction and TEAM.attempts == 8 then
        print("[DZ] no discriminating team source yet — run DZ_METHODS.dump_team() and set config.team.key")
    end
end

local function is_friendly(plr)
    if plr == LP then return true end
    if CONFIG.whitelist[plr.Name] or CONFIG.whitelist[plr.UserId] then return true end

    if type(CONFIG.team.manual) == "function" then
        local ok, res = pcall(CONFIG.team.manual, plr)
        if ok and res ~= nil then return res and true or false end
    end

    local mode = CONFIG.team.mode
    if mode == "none" then return false end

    if mode == "squad" then
        local a, b = desc_read(plr, TEAM.squad), desc_read(LP, TEAM.squad)
        return a ~= nil and b ~= nil and a == b
    end
    if mode == "faction" then
        local a, b = desc_read(plr, TEAM.faction), desc_read(LP, TEAM.faction)
        return a ~= nil and b ~= nil and a == b
    end

    if TEAM.squad then
        local a, b = desc_read(plr, TEAM.squad), desc_read(LP, TEAM.squad)
        return a ~= nil and b ~= nil and a == b
    elseif TEAM.faction then
        local a, b = desc_read(plr, TEAM.faction), desc_read(LP, TEAM.faction)
        return a ~= nil and b ~= nil and a == b
    end
    return false
end

local function dump_team()
    print("==== [DZ] team dump ====")
    for _, plr in ipairs(Players:GetPlayers()) do
        local parts = { plr.Name, "Team=" .. tostring(plr.Team) }
        for k, v in pairs(plr:GetAttributes()) do
            if primitive(v) then parts[#parts + 1] = string.format("attr.%s=%s", k, tostring(v)) end
        end
        for _, c in ipairs(plr:GetChildren()) do
            if c:IsA("ValueBase") then parts[#parts + 1] = string.format("%s=%s", c.Name, tostring(c.Value)) end
            if c:IsA("Folder") or c:IsA("Configuration") then
                for _, sc in ipairs(c:GetChildren()) do
                    if sc:IsA("ValueBase") then
                        parts[#parts + 1] = string.format("%s.%s=%s", c.Name, sc.Name, tostring(sc.Value))
                    end
                end
            end
        end
        local ls = plr:FindFirstChild("leaderstats")
        if ls then
            for _, c in ipairs(ls:GetChildren()) do
                if c:IsA("ValueBase") then
                    parts[#parts + 1] = string.format("ls.%s=%s", c.Name, tostring(c.Value))
                end
            end
        end
        local char = plr.Character
        if char then
            for k, v in pairs(char:GetAttributes()) do
                if primitive(v) then parts[#parts + 1] = string.format("char.attr.%s=%s", k, tostring(v)) end
            end
            for _, c in ipairs(char:GetChildren()) do
                if c:IsA("ValueBase") then
                    parts[#parts + 1] = string.format("char.%s=%s", c.Name, tostring(c.Value))
                end
            end
        end
        print("  " .. table.concat(parts, " | "))
    end
end

-- ==== character helpers ====

local function get_character(plr)
    local char = plr.Character
    if not char or not char.Parent then return nil end
    local hum  = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart or char:FindFirstChildWhichIsA("BasePart")
    if not hum or not root or hum.Health <= 0 then return nil end
    return char, hum, root
end

local function to_screen(world_pos)
    local camera = Workspace.CurrentCamera
    if not camera then return nil end
    local sp, on_screen = camera:WorldToViewportPoint(world_pos)
    if not on_screen or sp.Z <= 0 then return nil end
    return Vector2.new(sp.X, sp.Y)
end

local function body_box(char)
    -- one engine call instead of a GetDescendants() walk per entity per frame
    local ok, cf, size = pcall(function() return char:GetBoundingBox() end)
    if not ok or size.Y < 0.05 then return nil end

    local p = cf.Position
    local a = to_screen(Vector3.new(p.X, p.Y + size.Y * 0.5, p.Z))
    local b = to_screen(Vector3.new(p.X, p.Y - size.Y * 0.5, p.Z))
    if not a or not b then return nil end

    local top_scr, bottom_scr = math.min(a.Y, b.Y), math.max(a.Y, b.Y)
    local height = bottom_scr - top_scr
    if height < 5 then return nil end
    local width = height * 0.5
    return Vector2.new((a.X + b.X) * 0.5 - width * 0.5, top_scr), Vector2.new(width, height)
end

local function model_root(model)
    return model.PrimaryPart
        or model:FindFirstChild("HumanoidRootPart")
        or model:FindFirstChildWhichIsA("BasePart")
end

-- ==== visibility raycast ====

local ray_params = RaycastParams.new()
ray_params.FilterType = Enum.RaycastFilterType.Exclude
ray_params.IgnoreWater = true

local VIEW_HINTS = { "view", "vm", "arm", "hand", "weapon", "gun", "muzzle", "scope", "tool" }
local IGNORE_TABLE = {}

local function ray_blocked(origin, world_pos, ignore)
    table.clear(IGNORE_TABLE)
    for _, v in ipairs(ignore) do IGNORE_TABLE[#IGNORE_TABLE + 1] = v end
    -- characters, glass-like parts and viewmodel pieces never count as a wall: cast again past them
    for _ = 1, 5 do
        ray_params.FilterDescendantsInstances = IGNORE_TABLE
        local result = Workspace:Raycast(origin, world_pos - origin, ray_params)
        if result == nil then return false end
        local inst = result.Instance
        if inst == nil or inst == Workspace.Terrain then return true end
        local skip = nil
        if inst.CanCollide == false and inst.Transparency >= 0.9 then
            skip = inst
        else
            local mdl = inst:FindFirstAncestorOfClass("Model")
            if mdl and mdl ~= Workspace and mdl:FindFirstChildOfClass("Humanoid") then
                skip = mdl
            else
                local n = string.lower(inst.Name)
                for _, frag in ipairs(VIEW_HINTS) do
                    if string.find(n, frag, 1, true) then
                        local parent = inst.Parent
                        if parent and (parent:IsA("Tool") or parent:IsA("Model") and parent:FindFirstChildOfClass("Humanoid")) then
                            skip = parent
                        end
                        break
                    end
                end
            end
        end
        if not skip then return true end
        IGNORE_TABLE[#IGNORE_TABLE + 1] = skip
    end
    return true
end

local function is_visible(target_char, world_pos)
    local camera = Workspace.CurrentCamera
    if not camera then return false end
    local ignore = { camera }
    local lp_char = LP.Character
    if lp_char then ignore[#ignore + 1] = lp_char end
    if target_char then ignore[#ignore + 1] = target_char end
    if not ray_blocked(camera.CFrame.Position, world_pos, ignore) then return true end
    local head = lp_char and lp_char:FindFirstChild("Head")
    if head and not ray_blocked(head.Position, world_pos, ignore) then return true end
    return false
end

-- ==== overlay container ====

local overlay_parent
if not CONFIG.force_player_gui then
    if type(gethui) == "function" then
        local ok, res = pcall(gethui)
        if ok and res then overlay_parent = res end
    end
    if not overlay_parent then
        local ok, res = pcall(function() return game:GetService("CoreGui") end)
        if ok and res then overlay_parent = res end
    end
end

local screens = {}
local warned_fallback = false

local function new_screen(name, order)
    local g = Instance.new("ScreenGui")
    g.Name = name
    g.ResetOnSpawn = false
    g.IgnoreGuiInset = true
    g.DisplayOrder = order
    g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    local placed = false
    if overlay_parent then
        placed = pcall(function() g.Parent = overlay_parent end)
    end
    if not placed then
        g.Parent = LP:WaitForChild("PlayerGui")
        if not warned_fallback then
            warned_fallback = true
            print("[DZ] gethui unavailable — overlay in PlayerGui (visible to client AC)")
        end
    end
    screens[#screens + 1] = g
    return g
end

local esp_gui = new_screen("UI_Overlay", 998)
local menu_gui = new_screen("UI_Menu", 999)

local hl_holder = Instance.new("Folder")
hl_holder.Name = "DZ_Outlines"
local okHL = overlay_parent ~= nil and pcall(function() hl_holder.Parent = overlay_parent end)
if not okHL then hl_holder.Parent = LP:WaitForChild("PlayerGui") end
screens[#screens + 1] = hl_holder
-- ==== fov circle ====

local fov_circle = Instance.new("Frame")
fov_circle.AnchorPoint = Vector2.new(0.5, 0.5)
fov_circle.BackgroundTransparency = 1
fov_circle.BorderSizePixel = 0
fov_circle.ZIndex = 4
fov_circle.Visible = false
fov_circle.Parent = esp_gui
local fov_stroke = Instance.new("UIStroke")
fov_stroke.Thickness = 1
fov_stroke.Color = Color3.fromRGB(255, 255, 255)
fov_stroke.Transparency = 0.5
fov_stroke.Parent = fov_circle
local fov_corner = Instance.new("UICorner")
fov_corner.CornerRadius = UDim.new(1, 0)
fov_corner.Parent = fov_circle
local fov_aspect = Instance.new("UIAspectRatioConstraint")
fov_aspect.AspectRatio = 1
fov_aspect.Parent = fov_circle

local aim_line = Instance.new("Frame")
aim_line.AnchorPoint = Vector2.new(0.5, 0.5)
aim_line.BorderSizePixel = 0
aim_line.BackgroundTransparency = 0.35
aim_line.ZIndex = 4
aim_line.Visible = false
aim_line.Parent = esp_gui
local aim_dot = Instance.new("Frame")
aim_dot.AnchorPoint = Vector2.new(0.5, 0.5)
aim_dot.Size = UDim2.fromOffset(6, 6)
aim_dot.BorderSizePixel = 0
aim_dot.ZIndex = 5
aim_dot.Visible = false
aim_dot.Parent = esp_gui
do
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(1, 0)
    c.Parent = aim_dot
end

local esp_shown = 0               -- outlines currently shown (for the status panel)
local ui_window = nil            -- custom menu window (.Toggle = visible)
local ui_refs = {}               -- toggle handles so hotkeys keep the menu in sync

-- ==== chams ESP: outline (Highlight) + HP bar ====

local models = {}                -- every Model that has a Humanoid or HumanoidRootPart
local chams = {}                 -- [model] = render state
local chams_alive = true
local chams_acc = 0

local function tryAdd(inst)
    if inst.ClassName == "Humanoid" or (inst.Name == "HumanoidRootPart" and inst:IsA("BasePart")) then
        local m = inst.Parent
        if m and m:IsA("Model") then models[m] = true end
    end
end
local chams_conn = Workspace.DescendantAdded:Connect(tryAdd)
task.spawn(function()
    local n = 0
    for _, d in ipairs(Workspace:GetDescendants()) do
        if not chams_alive then return end
        tryAdd(d)
        n = n + 1
        if n % 1500 == 0 then task.wait() end
    end
end)

local RAINBOW_SEQ = ColorSequence.new({
    ColorSequenceKeypoint.new(0,     Color3.fromRGB(255, 0, 0)),
    ColorSequenceKeypoint.new(0.167, Color3.fromRGB(255, 255, 0)),
    ColorSequenceKeypoint.new(0.333, Color3.fromRGB(0, 255, 60)),
    ColorSequenceKeypoint.new(0.5,   Color3.fromRGB(0, 255, 255)),
    ColorSequenceKeypoint.new(0.667, Color3.fromRGB(0, 110, 255)),
    ColorSequenceKeypoint.new(0.833, Color3.fromRGB(255, 0, 200)),
    ColorSequenceKeypoint.new(1,     Color3.fromRGB(255, 0, 0)),
})

local function chams_create(model)
    -- outline style 1: Highlight silhouette (fixed width, engine limit)
    local hl = Instance.new("Highlight")
    hl.Adornee = model
    hl.FillColor = Color3.new(1, 1, 1)
    hl.FillTransparency = 1
    hl.OutlineColor = CONFIG.esp.enemy_color
    hl.OutlineTransparency = 0
    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hl.Enabled = false
    hl.Parent = hl_holder

    -- outline style 2: 3D box with a real, adjustable line thickness
    local sb = Instance.new("SelectionBox")
    sb.Adornee = model
    sb.Color3 = CONFIG.esp.enemy_color
    sb.LineThickness = 0.05
    sb.SurfaceTransparency = 1
    sb.Transparency = 0
    sb.Visible = false
    sb.Parent = hl_holder

    -- HP bar (own toggle, not tied to the outline key)
    local bb = Instance.new("BillboardGui")
    bb.Size = UDim2.new(3.5, 0, 0.06, 0)
    bb.StudsOffsetWorldSpace = Vector3.new(0, -3.7, 0)
    bb.AlwaysOnTop = true
    bb.LightInfluence = 0
    bb.Enabled = false
    bb.Parent = hl_holder

    local bg = Instance.new("Frame")
    bg.Size = UDim2.new(1, 0, 1, 0)
    bg.BackgroundColor3 = Color3.new(0, 0, 0)
    bg.BackgroundTransparency = 0.3
    bg.BorderSizePixel = 0
    bg.Parent = bb

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(1, 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(0, 255, 0)
    fill.BorderSizePixel = 0
    fill.Parent = bg

    -- name tag: Displayname / @Username (own toggle, small, constant pixel size)
    local nb = Instance.new("BillboardGui")
    nb.Size = UDim2.fromOffset(220, 32)
    nb.StudsOffsetWorldSpace = Vector3.new(0, -4.7, 0)   -- under the HP bar
    nb.AlwaysOnTop = true
    nb.LightInfluence = 0
    nb.Enabled = false
    nb.Parent = hl_holder

    local function name_label(size, font)
        local l = Instance.new("TextLabel")
        l.BackgroundTransparency = 1
        l.Font = font
        l.TextSize = size
        l.Text = ""
        l.TextColor3 = Color3.new(1, 1, 1)
        l.TextStrokeColor3 = Color3.new(0, 0, 0)
        l.TextStrokeTransparency = 0.35
        l.TextTruncate = Enum.TextTruncate.AtEnd
        l.Parent = nb
        local g = Instance.new("UIGradient")
        g.Color = RAINBOW_SEQ
        g.Enabled = false
        g.Parent = l
        return l, g
    end
    local n1, g1 = name_label(13, Enum.Font.GothamBold)
    local n2, g2 = name_label(10, Enum.Font.Gotham)

    local o = { hl = hl, sb = sb, bb = bb, fill = fill, nb = nb, n1 = n1, n2 = n2, g1 = g1, g2 = g2, frac = -1, ot = -1 }
    chams[model] = o
    return o
end

local function chams_remove(model)
    local o = chams[model]
    if o then
        pcall(function() o.hl:Destroy() end)
        pcall(function() o.sb:Destroy() end)
        pcall(function() o.bb:Destroy() end)
        pcall(function() o.nb:Destroy() end)
        chams[model] = nil
    end
end

local function hide_o(o)
    o.shown = false
    o.hlOn, o.sbOn, o.bbOn, o.nbOn = false, false, false, false
    o.hl.Enabled = false
    o.sb.Visible = false
    o.bb.Enabled = false
    o.nb.Enabled = false
end

local function hide_all_esp()
    for _, o in pairs(chams) do hide_o(o) end
end

-- only the outline goes off with the ESP key; HP bar and name tags keep their own toggles
local function hide_outlines()
    for _, o in pairs(chams) do
        o.hlOn, o.sbOn = false, false
        o.hl.Enabled = false
        o.sb.Visible = false
    end
end

-- normal tag: fixed pixel size (sliders). Small tag: sized in studs like the HP bar, so it matches the bar and shrinks with distance.
local function name_layout(o, ns, ss, small, hw)
    if small then
        o.nb.Size = UDim2.new(hw, 0, hw * 0.42, 0)
        o.nb.StudsOffsetWorldSpace = Vector3.new(0, -4.35, 0)
        o.n1.TextScaled, o.n2.TextScaled = true, true
        o.n1.Position, o.n1.Size = UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 0.58, 0)
        o.n2.Position, o.n2.Size = UDim2.new(0, 0, 0.58, 0), UDim2.new(1, 0, 0.42, 0)
    else
        o.nb.Size = UDim2.fromOffset(220, ns + ss + 6)
        o.nb.StudsOffsetWorldSpace = Vector3.new(0, -4.7, 0)
        o.n1.TextScaled, o.n2.TextScaled = false, false
        o.n1.TextSize, o.n2.TextSize = ns, ss
        o.n1.Position, o.n1.Size = UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 0, ns + 2)
        o.n2.Position, o.n2.Size = UDim2.new(0, 0, 0, ns + 2), UDim2.new(1, 0, 0, ss + 2)
    end
end

-- every frame: smooth rainbow for outlines and name gradients
local function rainbow_tick()
    local E = CONFIG.esp
    local t = os.clock()
    local col = Color3.fromHSV((t * 0.25) % 1, 1, 1)
    local off = Vector2.new((t * 0.35) % 2 - 1, 0)
    for _, o in pairs(chams) do
        if o.shown then
            if o.rbOut and o.hlOn then o.hl.OutlineColor = col end
            if o.rb and o.nbOn then
                o.g1.Offset = off
                o.g2.Offset = off
            end
        end
    end
end

local function chams_step(dt)
    pcall(rainbow_tick)
    chams_acc = chams_acc + dt
    if chams_acc < 0.1 then return end
    chams_acc = 0

    local cam = Workspace.CurrentCamera
    if not cam then return end
    local on = CONFIG.esp.enabled
    local camPos = cam.CFrame.Position
    local lobby = Workspace:FindFirstChild("LobbyClones")
    local E = CONFIG.esp
    local box_mode = false   -- outline always follows the body (Highlight silhouette)
    local hp_on = on and E.hp_bar           -- K off hides outline AND HP bar; the HP toggle still switches the bar alone
    local want_any = on or E.show_name
    local name_hue = (os.clock() * 0.35) % 2 - 1

    local shownList = {}
    for model in pairs(models) do
        if not model.Parent or not model:IsDescendantOf(Workspace) then
            models[model] = nil
            chams_remove(model)
        elseif model ~= LP.Character then
            local o = chams[model]

            local hum = o and o.hum
            if not hum or hum.Parent ~= model then
                hum = model:FindFirstChildOfClass("Humanoid")
            end
            local root = o and o.root
            if not root or root.Parent ~= model then
                root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
                    or model:FindFirstChild("Torso") or model:FindFirstChild("Head")
            end

            local plr = Players:GetPlayerFromCharacter(model)
            local friendly = plr ~= nil and is_friendly(plr)
            local hide = (not want_any) or (not root)
                or (lobby ~= nil and model:IsDescendantOf(lobby))
                or (hum ~= nil and hum.Health <= 0)
                or (not E.include_npcs and plr == nil)
                or (E.team_check and friendly)
            local dist = 0
            if not hide then
                dist = (root.Position - camPos).Magnitude
                if dist > E.max_distance then hide = true end
            end

            if hide then
                if o and o.shown ~= false then hide_o(o) end
            else
                if not o then o = chams_create(model) end
                o.hum, o.root = hum, root
                o.shown = true
                o.dist = dist
                if o.adornee ~= root then
                    o.adornee = root
                    o.bb.Adornee = root
                    o.nb.Adornee = root
                end

                -- outline (follows the ESP key)
                if on then
                    shownList[#shownList + 1] = o
                    local color = plr and E.enemy_color or E.npc_color
                    o.rbOut = (plr ~= nil and E.enemy_rainbow) or (plr == nil and E.npc_rainbow) or false
                    if o.rbPrev ~= o.rbOut then o.rbPrev = o.rbOut o.color = nil end
                    if o.color ~= color then
                        o.color = color
                        o.hl.OutlineColor = color
                        o.sb.Color3 = color
                    end
                    local t = math.clamp((dist - E.fade_start) / math.max(E.fade_end - E.fade_start, 1), 0, 1)
                    local base = t * E.fade_far
                    local ot = 1 - (1 - base) * (math.clamp(E.strength, 5, 100) / 100)
                    ot = math.floor(ot * 20 + 0.5) / 20
                    if o.ot ~= ot then
                        o.ot = ot
                        o.hl.OutlineTransparency = ot
                        o.sb.Transparency = ot
                    end
                    local ft = 1 - math.clamp(E.fill or 0, 0, 80) / 100
                    if o.ft ~= ft then
                        o.ft = ft
                        o.hl.FillTransparency = ft
                    end
                    local th = 0.02 + (math.clamp(E.box_thick or 3, 1, 10) - 1) * 0.02
                    if o.th ~= th then
                        o.th = th
                        o.sb.LineThickness = th
                    end
                elseif o.hlOn or o.sbOn then
                    o.hlOn, o.sbOn = false, false
                    o.hl.Enabled = false
                    o.sb.Visible = false
                end

                -- HP bar (own toggle)
                if o.bbOn ~= hp_on then
                    o.bbOn = hp_on
                    o.bb.Enabled = hp_on
                end
                if hp_on then
                    local hw = math.clamp(E.hp_w or 3.5, 1, 10)
                    local hh = math.clamp(E.hp_h or 6, 2, 40)
                    if o.hw ~= hw or o.hh ~= hh then
                        o.hw, o.hh = hw, hh
                        o.bb.Size = UDim2.new(hw, 0, hh / 100, 0)
                    end
                    local frac = hum and math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1) or 1
                    local fracR = math.floor(frac * 100 + 0.5) / 100
                    if fracR ~= o.frac then
                        o.frac = fracR
                        o.fill.Size = UDim2.new(fracR, 0, 1, 0)
                        o.fill.BackgroundColor3 = Color3.fromHSV(fracR * 0.33, 1, 1)
                    end
                end

                -- name tag (own toggle)
                local wantName = E.show_name and dist <= (E.name_dist or 600)
                if o.nbOn ~= wantName then
                    o.nbOn = wantName
                    o.nb.Enabled = wantName
                end
                if wantName then
                    local t1, t2
                    if plr then
                        t1, t2 = plr.DisplayName, "@" .. plr.Name
                    else
                        local dn = hum and hum.DisplayName or ""
                        t1, t2 = (dn ~= "" and dn or model.Name), ""
                    end
                    local ns = math.clamp(E.name_size or 13, 8, 28)
                    local ss = math.clamp(E.sub_size or 10, 7, 24)
                    local small = E.name_small == true
                    local nhw = math.clamp(E.hp_w or 3.5, 1, 10)
                    if o.ns ~= ns or o.ss ~= ss or o.nsm ~= small or o.nhw ~= nhw then
                        o.ns, o.ss, o.nsm, o.nhw = ns, ss, small, nhw
                        name_layout(o, ns, ss, small, nhw)
                    end
                    if o.t1 ~= t1 then o.t1 = t1 o.n1.Text = t1 end
                    if o.t2 ~= t2 then o.t2 = t2 o.n2.Text = t2 end
                    if E.name_rainbow then
                        if o.rb ~= true then
                            o.rb = true
                            o.g1.Enabled, o.g2.Enabled = true, true
                            o.n1.TextColor3, o.n2.TextColor3 = Color3.new(1, 1, 1), Color3.new(1, 1, 1)
                        end
                    else
                        local nc = E.name_color
                        if o.rb ~= false or o.nc ~= nc then
                            o.rb, o.nc = false, nc
                            o.g1.Enabled, o.g2.Enabled = false, false
                            o.n1.TextColor3, o.n2.TextColor3 = nc, nc
                        end
                    end
                end
            end
        end
    end

    table.sort(shownList, function(a, b) return a.dist < b.dist end)
    esp_shown = #shownList
    for i, o in ipairs(shownList) do
        local want = i <= E.max_outlines
        local hlWant = want and not box_mode
        local sbWant = want and box_mode
        if o.hlOn ~= hlWant then
            o.hlOn = hlWant
            o.hl.Enabled = hlWant
        end
        if o.sbOn ~= sbWant then
            o.sbOn = sbWant
            o.sb.Visible = sbWant
        end
    end
end

pcall(function() RunService:UnbindFromRenderStep("DZChamsStep") end)
RunService:BindToRenderStep("DZChamsStep", Enum.RenderPriority.Camera.Value + 2, function(dt) pcall(chams_step, dt) end)

local function chams_cleanup()
    chams_alive = false
    pcall(function() chams_conn:Disconnect() end)
    pcall(function() RunService:UnbindFromRenderStep("DZChamsStep") end)
    for m in pairs(chams) do chams_remove(m) end
    for m in pairs(models) do models[m] = nil end
end

-- ==== smooth soft-aim (U / F3 / menu) ====

local AIMX = { settled = false, target = nil, engaged = 0, release_until = 0, last_scan = 0, last_wall = 0, wall_ok = true }

local PART_CHAIN = {
    Head             = { "Head", "UpperTorso", "Torso", "HumanoidRootPart" },
    UpperTorso       = { "UpperTorso", "Torso", "HumanoidRootPart", "Head" },
    HumanoidRootPart = { "HumanoidRootPart", "UpperTorso", "Torso", "Head" },
}

local function aim_part(model)
    for _, n in ipairs(PART_CHAIN[CONFIG.aim.hit_part] or PART_CHAIN.Head) do
        local p = model:FindFirstChild(n)
        if p and p:IsA("BasePart") then return p end
    end
    return nil
end

local function in_lobby(model)
    local lobby = Workspace:FindFirstChild("LobbyClones")
    return lobby ~= nil and model:IsDescendantOf(lobby)
end

local function aim_candidates(camera)
    local center = camera.ViewportSize * 0.5
    local cam_pos = camera.CFrame.Position
    local lobby = Workspace:FindFirstChild("LobbyClones")
    local list = {}
    local stats = { fov = 0, team = 0 }
    for _, pl in ipairs(Players:GetPlayers()) do
        local ch = pl.Character
        if ch and pl ~= LP and not models[ch] then models[ch] = true end
    end
    for model in pairs(models) do
        if model ~= LP.Character and model.Parent and model:IsDescendantOf(Workspace)
            and not (lobby ~= nil and model:IsDescendantOf(lobby)) then
            local plr = Players:GetPlayerFromCharacter(model)
            if plr ~= nil or CONFIG.aim.include_npcs then
                local hum = model:FindFirstChildOfClass("Humanoid")
                if not hum or hum.Health > 0 then
                    local part = aim_part(model)
                    if part then
                        local wd = (part.Position - cam_pos).Magnitude
                        if wd <= CONFIG.aim.max_distance then
                            local sp, on = camera:WorldToViewportPoint(part.Position)
                            if on and sp.Z > 0 then
                                local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                                if d <= CONFIG.aim.fov then
                                    if CONFIG.aim.team_check and plr ~= nil and is_friendly(plr) then
                                        stats.team = stats.team + 1
                                    else
                                        stats.fov = stats.fov + 1
                                        list[#list + 1] = { model = model, hum = hum, part = part, d = d, wd = wd }
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    AIMX.stats = stats
    return list
end

-- wall check on the aim point, with the torso / root as backup points so a partly covered player is still found
local WALLC = setmetatable({}, { __mode = "k" })
local function aim_visible(model, part)
    local now = os.clock()
    local c = WALLC[model]
    if c and now - c.t < 0.12 then return c.ok end
    local ok = is_visible(model, part.Position)
    if not ok then
        for _, n in ipairs({ "UpperTorso", "Torso", "HumanoidRootPart", "Head" }) do
            local p = model:FindFirstChild(n)
            if p and p ~= part and p:IsA("BasePart") and is_visible(model, p.Position) then ok = true break end
        end
    end
    if c then c.t, c.ok = now, ok else WALLC[model] = { t = now, ok = ok } end
    return ok
end

local function aim_pick(camera)
    local center = camera.ViewportSize * 0.5
    local now = os.clock()
    local cur = AIMX.target
    local cur_d = nil

    if cur then
        local m, hum = cur.model, cur.hum
        local p = m.Parent and aim_part(m)
        local keep = false
        if p and (not hum or hum.Health > 0) then
            cur.part = p
            local sp, on = camera:WorldToViewportPoint(p.Position)
            if on and sp.Z > 0 then
                local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                if d <= CONFIG.aim.fov then
                    if CONFIG.aim.wall_check and now - AIMX.last_wall >= 0.1 then
                        AIMX.last_wall = now
                        AIMX.wall_ok = aim_visible(m, p)
                        if AIMX.wall_ok then AIMX.wall_bad = nil elseif not AIMX.wall_bad then AIMX.wall_bad = now end
                    end
                    -- a short blocked moment (a pole, a fence, another player) does not drop the lock
                    if not CONFIG.aim.wall_check or AIMX.wall_ok or (AIMX.wall_bad and now - AIMX.wall_bad < 0.35) then
                        keep = true
                        cur_d = d
                    end
                end
            end
        end
        if not keep then
            AIMX.target = nil
            cur = nil
        end
    end

    if cur and CONFIG.aim.sticky then return cur end
    if now - AIMX.last_scan < 0.016 then return cur end
    AIMX.last_scan = now

    -- one target only: the player closest to the crosshair. Among players that sit almost on the same spot
    -- on screen, the nearer one wins, so someone far behind him is never picked instead.
    local cands = aim_candidates(camera)
    table.sort(cands, function(a, b) return a.d < b.d end)
    local best, first_d = nil, nil
    local walled = 0
    for _, c in ipairs(cands) do
        if not cur or c.model ~= cur.model then
            if first_d and c.d > first_d + 35 then break end
            if not CONFIG.aim.wall_check or aim_visible(c.model, c.part) then
                if not best then
                    best, first_d = c, c.d
                elseif c.wd < best.wd then
                    best = c
                end
            else
                walled = walled + 1
            end
        end
    end
    AIMX.n_vis = best and 1 or 0
    AIMX.n_wall = walled
    if best and (not cur or (cur_d and best.d + 30 < cur_d)) then
        AIMX.target = { model = best.model, hum = best.hum, part = best.part }
        AIMX.proven = true   -- it has locked on once: the aim works, so it stops reloading itself
        AIMX.engaged = now
        AIMX.last_wall, AIMX.wall_ok, AIMX.wall_bad = now, true, nil
        cur = AIMX.target
    end
    return cur
end

local function aim_step_inner(dt)
    local camera = Workspace.CurrentCamera
    if not camera then return end
    if not CONFIG.aim.enabled then
        AIMX.target = nil
        AIMX.settled = false
        return
    end

    local now = os.clock()
    local okd, md = pcall(function() return UserInputService:GetMouseDelta() end)
    -- only a really violent flick drops the lock; normal dragging just relaxes the pull (see "assist" below)
    if okd and md and md.Magnitude > CONFIG.aim.break_speed * 3 and AIMX.target then
        AIMX.target = nil
        AIMX.settled = false
        AIMX.sv = 0
        AIMX.release_until = now + 0.25
    end
    if now < AIMX.release_until then return end

    local cam_pos = camera.CFrame.Position
    local t = aim_pick(camera)
    if not t then AIMX.settled = false AIMX.sv = 0 return end

    -- smoothed aim point (anti-jitter)
    local raw = t.part.Position
    if not t.sp or (t.sp - raw).Magnitude > 15 then
        t.sp = raw
    else
        t.sp = t.sp:Lerp(raw, 1 - math.exp(-CONFIG.aim.smooth_aim * dt))
    end

    -- prediction: advance the aim point along the target's movement (all axes + gravity while airborne).
    -- The advance is smoothed and capped so it eases in/out instead of jumping when the target starts or stops.
    local tp = t.sp
    local lead = CONFIG.aim.lead
    local want = Vector3.new(0, 0, 0)
    if lead > 0 then
        local rp = (t.hum and t.hum.RootPart) or t.model:FindFirstChild("HumanoidRootPart")
        if rp then
            local vr = rp.AssemblyLinearVelocity
            t.vel = t.vel and t.vel:Lerp(vr, 1 - math.exp(-10 * dt)) or vr
            want = t.vel * lead
            if CONFIG.aim.predict_fall and t.hum and t.hum.FloorMaterial == Enum.Material.Air then
                want = want - Vector3.new(0, 0.5 * Workspace.Gravity * lead * lead, 0)
            end
            if want.Magnitude > 15 then want = want.Unit * 15 end
        end
    end
    t.off = t.off and t.off:Lerp(want, 1 - math.exp(-6 * dt)) or want
    tp = tp + t.off
    AIMX.mark = tp
    AIMX.last_t = t

    -- assist: 1 = full pull, ~0.1 = you are dragging the mouse away from the target.
    -- It drops fast (you stay in control) and comes back slowly (the pull returns softly, never a snap).
    do
        local resist = 0
        if okd and md then
            local vp, on = camera:WorldToViewportPoint(tp)
            local vs = camera.ViewportSize
            local tx, ty = vp.X - vs.X * 0.5, vp.Y - vs.Y * 0.5
            local tl = math.sqrt(tx * tx + ty * ty)
            local mm = md.Magnitude
            if mm > 0.5 then
                local away = mm
                if tl > 1 then away = math.max(0, -(md.X * tx + md.Y * ty) / tl) end
                resist = math.clamp(math.max(away, mm * 0.35) / math.max(CONFIG.aim.break_speed * 0.4, 1), 0, 1)
            end
        end
        local goal_a = 1 - 0.9 * resist
        local a0 = AIMX.assist or 1
        local rate = (goal_a < a0) and 22 or 3.2
        AIMX.assist = a0 + (goal_a - a0) * (1 - math.exp(-rate * dt))
    end
    local assist = AIMX.assist or 1

    local current = camera.CFrame

    -- trace: follow the target's real movement frame to frame
    local dir = t.sp - cam_pos
    if dir.Magnitude > 0.01 then
        dir = dir.Unit
        local last = t.last_dir
        t.last_dir = dir
        if last and CONFIG.aim.trace > 0 then
            local ang = math.acos(math.clamp(last:Dot(dir), -1, 1))
            local axis = last:Cross(dir)
            if ang > 1e-5 and ang < 0.35 and axis.Magnitude > 1e-6 then
                local follow = CFrame.fromAxisAngle(axis.Unit, ang * math.clamp(CONFIG.aim.trace, 0, 1) * (0.25 + 0.75 * (AIMX.assist or 1)))
                current = CFrame.new(cam_pos) * (follow * current.Rotation)
                camera.CFrame = current
            end
        end
    end

    local goal = CFrame.lookAt(cam_pos, tp)
    local angle = math.acos(math.clamp(current.LookVector:Dot(goal.LookVector), -1, 1))
    if angle < 1e-4 then return end

    -- anti-shake radius: inside it the camera is left alone; it only starts correcting again
    -- once the target drifts out past 1.5x the radius (hysteresis), so it can't oscillate
    local r = math.rad(math.clamp(CONFIG.aim.lock_radius or 0, 0, 10))
    local err = angle
    if r > 0 then
        if AIMX.settled then
            if angle < r * 1.5 then return end
            AIMX.settled = false
        elseif angle < r then
            AIMX.settled = true
            AIMX.sv = 0
            return
        end
        err = math.max(angle - r * 0.8, 1e-4)
    end

    local k = math.clamp(CONFIG.aim.sensitivity, 1, 10) * 0.5
    local ease = math.clamp((now - AIMX.engaged) / math.max(CONFIG.aim.ease_in, 0.01), 0, 1)
    ease = ease * ease * (3 - 2 * ease)
    local gain = 1 + 1.2 * math.clamp(math.deg(err) / 12, 0, 1)
    local alpha = 1 - math.exp(-k * gain * ease * assist * dt)
    local step = math.min(err * alpha, math.rad(CONFIG.aim.max_deg) * ease * assist * dt)

    -- speed smoothing: the turn speed itself eases up and down, so the pull can never jerk or flick
    local want_v = step / math.max(dt, 1e-3)
    AIMX.sv = (AIMX.sv or 0) + (want_v - (AIMX.sv or 0)) * (1 - math.exp(-(want_v > (AIMX.sv or 0) and 14 or 26) * dt))
    step = math.min(AIMX.sv * dt, angle)

    camera.CFrame = CFrame.new(cam_pos) * current.Rotation:Lerp(goal.Rotation, step / angle)
end

local function fov_color_now()
    if CONFIG.aim.fov_rainbow then return Color3.fromHSV((os.clock() * 0.25) % 1, 1, 1) end
    return CONFIG.aim.fov_color
end

local function update_aim_line()
    local cam = Workspace.CurrentCamera
    local m = AIMX.mark
    if not (m and cam and CONFIG.aim.enabled and CONFIG.aim.show_line) then
        aim_line.Visible = false
        aim_dot.Visible = false
        return
    end
    local p, on = cam:WorldToViewportPoint(m)
    if on and AIMX.mark_fb then
        local vs0 = cam.ViewportSize
        local fx, fy = p.X - vs0.X * 0.5, p.Y - vs0.Y * 0.5
        if math.sqrt(fx * fx + fy * fy) > CONFIG.aim.fov * 1.25 then on = false end
    end
    if not on then
        aim_line.Visible = false
        aim_dot.Visible = false
        return
    end
    local vs = cam.ViewportSize
    local cx, cy = vs.X * 0.5, vs.Y * 0.5
    local dx, dy = p.X - cx, p.Y - cy
    local len = math.sqrt(dx * dx + dy * dy)
    local col = fov_color_now()
    aim_line.BackgroundColor3 = col
    aim_dot.BackgroundColor3 = col
    aim_dot.Position = UDim2.fromOffset(p.X, p.Y)
    aim_dot.Visible = true
    aim_line.Visible = len > 3
    if aim_line.Visible then
        aim_line.Size = UDim2.fromOffset(len, 1)
        aim_line.Position = UDim2.fromOffset(cx + dx * 0.5, cy + dy * 0.5)
        aim_line.Rotation = math.deg(math.atan2(dy, dx))
    end
end

local function rescan_models()
    if os.clock() - (AIMX.last_rescan or 0) < 5 then return end
    AIMX.last_rescan = os.clock()
    task.spawn(function()
        local root = Workspace:FindFirstChild("Live") or Workspace
        local n = 0
        for _, d in ipairs(root:GetDescendants()) do
            if AIMX.dead then return end
            tryAdd(d)
            n = n + 1
            if n % 1500 == 0 then task.wait() end
        end
    end)
end

-- auto refresh: clears every cached aim state and re-scans the world for players/NPCs
local function aim_refresh(full)
    AIMX.target = nil
    AIMX.settled = false
    AIMX.last_scan = 0
    AIMX.last_wall = 0
    AIMX.wall_ok, AIMX.wall_bad = true, nil
    AIMX.refreshes = (AIMX.refreshes or 0) + 1
    if full then rescan_models() end
end

local function aim_step(dt)
    AIMX.mark = nil
    AIMX.mark_fb = false
    AIMX.beat = os.clock()
    pcall(aim_step_inner, dt)
    if CONFIG.aim.enabled then
        -- somebody is inside the FOV and visible, yet nothing is locked for a moment: refresh the aim automatically
        -- (only until it works: after the first lock it stops, unless it stays stuck for a long time)
        local now = os.clock()
        if AIMX.target == nil and now >= AIMX.release_until and (AIMX.stats and AIMX.stats.fov > 0) and (AIMX.n_wall or 0) == 0 then
            AIMX.idle_since = AIMX.idle_since or now
            local need = AIMX.proven and 6 or 0.5
            if now - AIMX.idle_since > need then
                AIMX.idle_since = now
                if AIMX.proven then AIMX.proven = false end   -- stuck for real: reload until it works again
                aim_refresh(true)
            end
        else
            AIMX.idle_since = nil
        end
    end
    if AIMX.mark then
        AIMX.mark_t = os.clock()
    elseif CONFIG.aim.enabled then
        -- pull is paused (mouse release / a momentary pick miss): keep the line on the last target
        local lt = AIMX.last_t
        if lt and lt.part and lt.part.Parent and os.clock() - (AIMX.mark_t or 0) < 1.5 then
            AIMX.mark = lt.part.Position + (lt.off or Vector3.new(0, 0, 0))
            AIMX.mark_fb = true
        end
    end
    pcall(update_aim_line)
end

local function bind_aim_step()
    pcall(function() RunService:UnbindFromRenderStep("DZAimStep") end)
    RunService:BindToRenderStep("DZAimStep", Enum.RenderPriority.Last.Value, function(dt) pcall(aim_step, dt) end)
end
bind_aim_step()

-- keep the player / NPC list fresh: characters directly inside Workspace.Live are picked up within a second
task.spawn(function()
    while true do
        task.wait(1)
        if AIMX.dead then return end
        pcall(function()
            local live = Workspace:FindFirstChild("Live")
            if live then
                for _, ch in ipairs(live:GetChildren()) do
                    if ch:IsA("Model") and not models[ch] and ch:FindFirstChildOfClass("Humanoid") then models[ch] = true end
                end
            end
        end)
    end
end)

-- watchdog: if the aim step ever stops running (something unbound it), bind it again
task.spawn(function()
    while true do
        task.wait(0.5)
        if AIMX.dead then return end
        if CONFIG.aim.enabled and os.clock() - (AIMX.beat or os.clock()) > 1 then
            bind_aim_step()
            aim_refresh(true)
        elseif CONFIG.aim.enabled and not AIMX.proven and not AIMX.target and os.clock() - (AIMX.last_rescan or 0) > 10 then
            rescan_models()      -- keeps the player list fresh in case a character was missed
        end
    end
end)

-- ==== recoil reduce (Y) ====

local R = { Enabled = false, Scale = 0.7, key = Enum.KeyCode.Y }   -- off by default: it is the only part that edits game data
do
    local ge = (type(getgenv) == "function" and getgenv()) or _G
    if ge.RecoilRestore then pcall(ge.RecoilRestore) end
end

local recoilOriginals = {}

local function recoilScale(data)
    local n = 0
    local function mul(t, k)
        local v = t[k]
        if type(v) == "number" then
            table.insert(recoilOriginals, { t, k, v })
            t[k] = v * R.Scale
            n = n + 1
        end
    end
    if type(data.Scale) == "table" then
        for k in pairs(data.Scale) do mul(data.Scale, k) end
    end
    if type(data.Feel) == "table" then
        for _, feel in pairs(data.Feel) do
            if type(feel) == "table" then
                for k in pairs(feel) do mul(feel, k) end
            end
        end
    end
    if type(data.Guns) == "table" then
        for _, g in pairs(data.Guns) do
            if type(g) == "table" then
                for _, k in ipairs({ "V", "First", "Random", "Bias" }) do mul(g, k) end
                for _, list in ipairs({ g.Up or {}, g.Side or {} }) do
                    for _, point in ipairs(list) do
                        if type(point) == "table" then mul(point, 2) end
                    end
                end
            end
        end
    end
    return n
end

local function recoilRestore()
    for _, e in ipairs(recoilOriginals) do pcall(function() e[1][e[2]] = e[3] end) end
    recoilOriginals = {}
    R.applied = false
end

local recoil_warned = false

local function recoilApply()
    recoilRestore()
    local mod = game:GetService("ReplicatedStorage"):FindFirstChild("RecoilPatterns", true)
    if not mod then
        if not recoil_warned then
            recoil_warned = true
            warn("[DZ] RecoilPatterns not found - will keep retrying in the background")
        end
        return false
    end
    local ok, data = pcall(require, mod)
    if not ok or type(data) ~= "table" then
        return false
    end
    local okS, count = pcall(recoilScale, data)
    if okS and type(count) == "number" and count > 0 then
        R.applied = true
        print(string.format("[DZ] recoil: %d values scaled (x%s). Re-equip the gun if nothing changes.", count, tostring(R.Scale)))
        return true
    end
    return false
end

do
    local ge = (type(getgenv) == "function" and getgenv()) or _G
    ge.RecoilRestore = recoilRestore
end
if R.Enabled then pcall(recoilApply) end

-- ==== lifecycle ====

local connections = {}
local running = true


local function bind(conn)
    connections[#connections + 1] = conn
end

local function on_character_added(char)
    task.wait(0.5)
    if running then
        print("[DZ] LP character respawned")
    end
end

if LP.Character then
    on_character_added(LP.Character)
end
bind(LP.CharacterAdded:Connect(on_character_added))

local unloaded = false

local function unload()
    if unloaded then return end
    unloaded = true
    running = false
    AIMX.dead = true
    pcall(function() RunService:UnbindFromRenderStep("DZAimStep") end)
    pcall(recoilRestore)

    task.wait(0.1)

    local genv = (type(getgenv) == "function" and getgenv()) or _G
    local exp = genv.DZ_METHODS
    if exp and exp.config == CONFIG then
        exp.config.aim.enabled = false
        exp.config.esp.enabled = false
        genv.DZ_METHODS = nil
    end
    CONFIG.aim.enabled = false
    CONFIG.esp.enabled = false

    for _, conn in ipairs(connections) do
        pcall(function() conn:Disconnect() end)
    end
    connections = {}

    ui_window = nil

    pcall(chams_cleanup)

    for _, g in ipairs(screens) do
        pcall(function() g:Destroy() end)
    end
    screens = {}

    print("[DZ] unloaded - GUI destroyed, loops stopped")
end

local function sleep_running(seconds)
    for _ = 1, math.ceil(seconds / 0.25) do
        if not running then return end
        task.wait(0.25)
    end
end

-- ==== saved settings (module level, shared by the menu and the control module) ====

local CFG_FILE = "SYMBIOTE_ui.json"
local CFG_FILE_OLD = "DZMETHODS_ui.json"   -- older versions saved here; it is read once if the new file does not exist
local HttpService = game:GetService("HttpService")

local SAVED = {}
pcall(function()
    if isfile and readfile then
        local f = isfile(CFG_FILE) and CFG_FILE or (isfile(CFG_FILE_OLD) and CFG_FILE_OLD or nil)
        if f then
            local d = HttpService:JSONDecode(readfile(f))
            if type(d) == "table" then SAVED = d end
        end
    end
end)
if type(SAVED.keys) ~= "table" then SAVED.keys = {} end
if type(SAVED.configs) ~= "table" then SAVED.configs = {} end
-- one-time migration to the bright palette / new defaults (K for ESP, UI size 85%)
local saved_ver_before = tonumber(SAVED.ver) or 0
if (tonumber(SAVED.ver) or 0) < 2 then
    SAVED.ver = 2
    SAVED.scale = nil
    if SAVED.keys.esp == "F2" then SAVED.keys.esp = nil end
    if type(SAVED.cfg) == "table" then
        for _, grp in ipairs({ "aim", "esp" }) do
            local g = SAVED.cfg[grp]
            if type(g) == "table" then
                g.enemy_color, g.team_color, g.npc_color, g.fov_color = nil, nil, nil, nil
                g.fade_far, g.strength = nil, nil
            end
        end
    end
end

if (tonumber(SAVED.ver) or 0) < 3 then
    SAVED.ver = 3
    SAVED.style, SAVED.accent = nil, nil   -- new default look: black style, white accent
end

if (tonumber(SAVED.ver) or 0) < 4 then
    SAVED.ver = 4
    SAVED.drips = nil
    if type(SAVED.cfg) == "table" and type(SAVED.cfg.aim) == "table" then
        local g = SAVED.cfg.aim
        g.max_deg, g.ease_in = nil, nil
        if g.break_speed == nil or g.break_speed <= 12 then g.break_speed = nil end
    end
end

if (tonumber(SAVED.ver) or 0) < 5 then
    SAVED.ver = 5
    if type(SAVED.cfg) == "table" and type(SAVED.cfg.esp) == "table" then
        local g = SAVED.cfg.esp
        if g.max_distance == nil or g.max_distance <= 5000 then g.max_distance = nil end
    end
end

if (tonumber(SAVED.ver) or 0) < 6 then
    SAVED.ver = 6
    if type(SAVED.cfg) == "table" and type(SAVED.cfg.aim) == "table" then SAVED.cfg.aim.max_deg = nil end
end

if (tonumber(SAVED.ver) or 0) < 7 then
    SAVED.ver = 7
    -- recoil control edits the game's own recoil data, so it starts OFF again (turn it on yourself with Y or the switch)
    if type(SAVED.cfg) == "table" and type(SAVED.cfg.recoil) == "table" then SAVED.cfg.recoil.enabled = false end
    for _, c in pairs(SAVED.configs) do
        if type(c) == "table" and type(c.cfg) == "table" and type(c.cfg.recoil) == "table" then c.cfg.recoil.enabled = false end
    end
end

local function save_cfg()
    pcall(function()
        if writefile then writefile(CFG_FILE, HttpService:JSONEncode(SAVED)) end
    end)
end

if saved_ver_before < 7 then save_cfg() end   -- write the migrated file once so it never repeats

local function dump_settings()
    local out = { aim = {}, esp = {}, recoil = { enabled = R.Enabled, scale = R.Scale },
}
    for _, grp in ipairs({ "aim", "esp" }) do
        for k, v in pairs(CONFIG[grp]) do
            local tv = typeof(v)
            if tv == "number" or tv == "boolean" or tv == "string" then
                out[grp][k] = v
            elseif tv == "Color3" then
                out[grp][k] = { math.floor(v.R * 255 + 0.5), math.floor(v.G * 255 + 0.5), math.floor(v.B * 255 + 0.5) }
            end
        end
    end
    return out
end

local function apply_cfg(tbl)
    if type(tbl) ~= "table" then return end
    for _, grp in ipairs({ "aim", "esp" }) do
        local src = tbl[grp]
        if type(src) == "table" then
            for k, cur in pairs(CONFIG[grp]) do
                local v = src[k]
                local tc = typeof(cur)
                if v ~= nil then
                    if tc == "Color3" and type(v) == "table" and #v == 3 then
                        CONFIG[grp][k] = Color3.fromRGB(v[1], v[2], v[3])
                    elseif (tc == "number" or tc == "boolean" or tc == "string") and type(v) == tc then
                        CONFIG[grp][k] = v
                    end
                end
            end
        end
    end
    local rc = tbl.recoil
    if type(rc) == "table" then
        if type(rc.enabled) == "boolean" then R.Enabled = rc.enabled end
        if type(rc.scale) == "number" then R.Scale = math.clamp(rc.scale, 0.1, 1) end
    end
    if not CONFIG.esp.enabled then pcall(hide_outlines) end
    if R.Enabled then pcall(recoilApply) else recoilRestore() end
end

local UI_FIELDS = { "ui_font", "style", "accent", "accent_rgb", "border_mode", "bc1", "bc2", "scale", "panel", "bg", "bg_vis", "win_alpha" }

local function snapshot()
    local s = { cfg = dump_settings(), keys = {}, ui = {} }
    for k, v in pairs(SAVED.keys) do s.keys[k] = v end
    for _, f in ipairs(UI_FIELDS) do s.ui[f] = SAVED[f] end
    return s
end

local function apply_snapshot(s)
    if type(s) ~= "table" then return false end
    if type(s.cfg) == "table" then apply_cfg(s.cfg) end
    if type(s.keys) == "table" then
        SAVED.keys = {}
        for k, v in pairs(s.keys) do SAVED.keys[k] = v end
    end
    if type(s.ui) == "table" then
        for _, f in ipairs(UI_FIELDS) do SAVED[f] = s.ui[f] end
    end
    SAVED.cfg = dump_settings()
    save_cfg()
    return true
end

-- ==== recoil: keep retrying until the recoil module is found and scaled ====

task.spawn(function()
    local tries = 0
    while running do
        if R.Enabled and not R.applied then
            tries = tries + 1
            R.tries = tries
            pcall(recoilApply)
        end
        sleep_running((R.applied or not R.Enabled) and 5 or (tries < 30 and 2 or 10))
    end
end)

-- ==== menu: custom SYMBIOTE UI (blue theme, no external libraries) ====

local build_menu
local menu_conns = {}
local menu_win = nil
local menu_extra = nil
local menu_gen = 0
local startup_loaded = false

local function bind_m(conn)
    menu_conns[#menu_conns + 1] = conn
end

local function rebuild_menu()
    local vis = ui_window ~= nil and ui_window.Toggle == true
    for _, c in ipairs(menu_conns) do pcall(function() c:Disconnect() end) end
    menu_conns = {}
    if menu_win then pcall(function() menu_win:Destroy() end) end
    menu_win = nil
    if menu_extra then pcall(function() menu_extra:Destroy() end) end
    menu_extra = nil
    ui_window = nil
    for k in pairs(ui_refs) do ui_refs[k] = nil end
    menu_gen = menu_gen + 1
    local ok, err = pcall(build_menu, vis)
    if not ok then print("[DZ] menu rebuild failed:", err) end
end

function build_menu(start_visible)
    if ui_window then return true end
    local TweenService = game:GetService("TweenService")
    local saved = SAVED
    local my_gen = menu_gen

    local C = {
        bg     = Color3.fromRGB(9, 13, 25),
        panel  = Color3.fromRGB(16, 23, 43),
        elem   = Color3.fromRGB(27, 38, 68),
        stroke = Color3.fromRGB(38, 54, 96),
        text   = Color3.fromRGB(230, 237, 252),
        muted  = Color3.fromRGB(125, 140, 176),
    }
    local ACCENTS = {
        Color3.fromRGB(0, 110, 255),
        Color3.fromRGB(0, 255, 255),
        Color3.fromRGB(170, 0, 255),
        Color3.fromRGB(255, 0, 0),
        Color3.fromRGB(0, 255, 60),
        Color3.fromRGB(255, 0, 200),
        Color3.fromRGB(255, 255, 255),
    }
    local accent = ACCENTS[tonumber(saved.accent) or 7] or ACCENTS[7]
    if type(saved.accent_rgb) == "table" and #saved.accent_rgb == 3 then
        accent = Color3.fromRGB(saved.accent_rgb[1], saved.accent_rgb[2], saved.accent_rgb[3])
    end
    local recolor = {}
    local panels = {}
    local uid_n = 0
    local function uid() uid_n = uid_n + 1 return uid_n end

    local function key_from(name, fallback)
        if type(name) == "string" then
            local ok, k = pcall(function() return Enum.KeyCode[name] end)
            if ok and k then return k end
        end
        return fallback
    end

    local Window = {
        Toggle = false,
        Binding = false,
        Consumed = nil,
        HideKey = key_from(saved.keys.hide, Enum.KeyCode.Insert),
    }
    CONFIG.aim.key = key_from(saved.keys.aim, CONFIG.aim.key)
    R.key = key_from(saved.keys.recoil, R.key)
    CONFIG.esp.key = key_from(saved.keys.esp, CONFIG.esp.key)
    CONFIG.unload_key = key_from(saved.keys.unload, CONFIG.unload_key)
    CONFIG.cursor_key = key_from(saved.keys.cursor, CONFIG.cursor_key)

    -- load saved settings once per injection (skipped when "Auto load" is off)
    if not startup_loaded then
        startup_loaded = true
        if SAVED.auto_load ~= false and type(SAVED.cfg) == "table" then apply_cfg(SAVED.cfg) end
    end
    ui_window = Window
    menu_win = nil

    local U = { binding = nil, drag = nil, slide = nil }

    -- ---- helpers ----
    -- "Terminal" look: monospace font, square boxes, sharp outlines. "Clean" keeps the rounded look (THEME > Font).
    local TERM = saved.ui_font ~= "Clean"
    local function mk(class, props, parent)
        local o = Instance.new(class)
        for k, v in pairs(props) do o[k] = v end
        if TERM and (class == "TextLabel" or class == "TextButton" or class == "TextBox") then
            o.Font = Enum.Font.Code
            if o.TextSize >= 10 and o.TextSize <= 18 then o.TextSize = o.TextSize - 1 end
        end
        if parent then o.Parent = parent end
        return o
    end
    local function corner(o, r)
        if TERM and (o:IsA("TextButton") or o:IsA("TextBox") or o:IsA("ScrollingFrame") or r == 9
            or (o:IsA("CanvasGroup") and r == 12)) then
            r = 0
        end
        return mk("UICorner", { CornerRadius = UDim.new(0, r or 6) }, o)
    end
    local function stroke(o, color, th, tr)
        local st = mk("UIStroke", { Color = color, Thickness = th or 1, Transparency = tr or 0,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o)
        if TERM then pcall(function() st.LineJoinMode = Enum.LineJoinMode.Miter end) end
        return st
    end
    local function label(parent, text, props)
        local l = mk("TextLabel", {
            BackgroundTransparency = 1, Text = text, Font = Enum.Font.Gotham, TextSize = 13,
            TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left,
        }, nil)
        for k, v in pairs(props or {}) do l[k] = v end
        if TERM then
            l.Font = Enum.Font.Code
            if props and props.TextSize and props.TextSize >= 10 and props.TextSize <= 18 then l.TextSize = props.TextSize - 1 end
        end
        l.Parent = parent
        return l
    end
    local function tween(o, t, props)
        pcall(function()
            TweenService:Create(o, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
        end)
    end
    local function reg(fn)
        recolor[#recolor + 1] = fn
        fn()
    end
    local function set_accent(c)
        accent = c
        for _, fn in ipairs(recolor) do pcall(fn) end
    end
    local function near(a, b)
        return (a.R - b.R) ^ 2 + (a.G - b.G) ^ 2 + (a.B - b.B) ^ 2 < 0.0004
    end

    -- ---- window ----
    local win = mk("CanvasGroup", {
        Name = "Window", Size = UDim2.fromOffset(710, 500),
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        BackgroundColor3 = C.bg, BorderSizePixel = 0, GroupTransparency = 1, Visible = false,
    }, menu_gui)
    menu_win = win
    corner(win, 12)
    local winStroke = stroke(win, accent, 1.5, 0.15)
    -- border: 2 custom colors (default white + black), 4 styles: Neon / Glowing / Not glowing / Off
    local function rgb_of(t, d)
        if type(t) == "table" and #t == 3 then return Color3.fromRGB(t[1], t[2], t[3]) end
        return d
    end
    local bc1 = rgb_of(saved.bc1, Color3.fromRGB(255, 255, 255))
    local bc2 = rgb_of(saved.bc2, Color3.fromRGB(0, 0, 0))
    local bmode = saved.border_mode
    if bmode ~= "Neon" and bmode ~= "Glowing" and bmode ~= "Not glowing" and bmode ~= "Off" then
        bmode = (saved.neon == false) and "Not glowing" or "Neon"
    end
    local NEON_STRIPES = 10
    local function neon_sequence()
        local kp = {}
        local eps = 0.0007
        for i = 0, NEON_STRIPES - 1 do
            local c = (i % 2 == 0) and bc1 or bc2
            local t0, t1 = i / NEON_STRIPES, (i + 1) / NEON_STRIPES
            kp[#kp + 1] = ColorSequenceKeypoint.new(i == 0 and 0 or t0 + eps, c)
            kp[#kp + 1] = ColorSequenceKeypoint.new(i == NEON_STRIPES - 1 and 1 or t1 - eps, c)
        end
        return ColorSequence.new(kp)
    end
    local function glow_sequence()
        return ColorSequence.new({ ColorSequenceKeypoint.new(0, bc1), ColorSequenceKeypoint.new(0.5, bc2), ColorSequenceKeypoint.new(1, bc1) })
    end
    local function border_seq()
        return (bmode == "Neon") and neon_sequence() or glow_sequence()
    end
    local neon_grad = mk("UIGradient", { Color = border_seq() }, winStroke)
    local neon_panels = {}   -- the boxes that hold the options get the same border
    local function panel_style(p)
        local animated = (bmode == "Neon" or bmode == "Glowing")
        p.g.Color = border_seq()
        p.g.Enabled = animated
        if bmode == "Off" then
            p.st.Color = C.stroke
            p.st.Transparency = 0.2
            p.st.Thickness = 1
        elseif animated then
            p.st.Color = Color3.fromRGB(255, 255, 255)
            p.st.Transparency = 0.1
            p.st.Thickness = (bmode == "Glowing") and 2 or 1
        else
            p.st.Color = bc1
            p.st.Transparency = 0.1
            p.st.Thickness = 1
        end
    end
    local function neon_apply()
        local animated = (bmode == "Neon" or bmode == "Glowing")
        neon_grad.Color = border_seq()
        neon_grad.Enabled = animated
        for _, p in ipairs(neon_panels) do panel_style(p) end
        local a_t = 1 - (Window.Alpha or 100) / 100
        if bmode == "Off" then
            winStroke.Transparency = 1
        elseif animated then
            winStroke.Color = Color3.fromRGB(255, 255, 255)
            winStroke.Thickness = (bmode == "Glowing") and 4 or 2.5
            winStroke.Transparency = a_t
        else
            winStroke.Color = bc1
            winStroke.Thickness = 1.5
            winStroke.Transparency = math.max(0.1, a_t)
        end
    end
    neon_apply()
    -- the border turns slowly (about 18 s per turn); "Glowing" also breathes softly. No blinking.
    bind_m(RunService.RenderStepped:Connect(function()
        if (bmode == "Neon" or bmode == "Glowing") and win.Visible then
            local now_c = os.clock()
            local rot = (now_c * 20) % 360
            neon_grad.Rotation = rot
            local breath = 1
            if bmode == "Glowing" then breath = 0.62 + 0.38 * (0.5 + 0.5 * math.sin(now_c * 2.2)) end
            winStroke.Transparency = 1 - (Window.Alpha and Window.Alpha / 100 or 1) * breath
            for _, p in ipairs(neon_panels) do
                if p.page.Visible then
                    p.g.Rotation = rot
                    if bmode == "Glowing" then p.st.Transparency = 1 - 0.9 * breath end
                end
            end
        end
    end))

    local uiScale = mk("UIScale", { Scale = math.clamp(tonumber(saved.scale) or 0.85, 0.5, 1.3) }, win)

    local bgimg = mk("ImageLabel", {
        Name = "Background", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
        Image = "", ImageTransparency = 1, ScaleType = Enum.ScaleType.Crop, ZIndex = 1,
    }, win)
    local content = mk("Frame", { Name = "Content", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2 }, win)

    -- live status dots: a small dot that blinks smoothly like a router LED (speed depends on the state)
    local STATE = {
        ["WORKING"]     = { col = Color3.fromRGB(0, 255, 60),  hz = 0.7 },
        ["IN PROGRESS"] = { col = Color3.fromRGB(255, 200, 0), hz = 1.4 },
        ["NOT WORKING"] = { col = Color3.fromRGB(255, 40, 40), hz = 2.0 },
        ["DISABLED"]    = { col = Color3.fromRGB(135, 135, 145), hz = 0.35 },
    }
    local PULSE = {}
    local function make_pulse(parent, cx, cy, size)
        size = size or 7
        local dot = mk("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, cy),
            Size = UDim2.fromOffset(size, size), BorderSizePixel = 0 }, parent)
        corner(dot, size)
        local o = { dot = dot, st = STATE["DISABLED"] }
        function o.Set(state)
            local st = STATE[state] or STATE["DISABLED"]
            o.st = st
            dot.BackgroundColor3 = st.col
        end
        o.Set("DISABLED")
        PULSE[#PULSE + 1] = o
        return o
    end
    bind_m(RunService.RenderStepped:Connect(function()
        if not win.Visible then return end
        local t = os.clock()
        for _, o in ipairs(PULSE) do
            if o.dot.Parent then
                -- smooth wave with a flat top and bottom: clearly on, clearly dim, no flicker
                local k = math.clamp(0.5 + 0.85 * math.sin(t * math.pi * 2 * o.st.hz), 0, 1)
                o.dot.BackgroundTransparency = 0.8 * (1 - k)
            end
        end
    end))

    -- title bar
    local title = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = C.panel, BackgroundTransparency = 0.15, BorderSizePixel = 0,
    }, content)
    mk("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(150, 150, 150)), Rotation = 90 }, title)
    local accentBar = mk("Frame", {
        Position = UDim2.new(0, 0, 1, -2), Size = UDim2.new(1, 0, 0, 2), BorderSizePixel = 0, BackgroundColor3 = accent,
    }, title)
    reg(function() accentBar.BackgroundColor3 = accent end)
    local titleText = label(title, "", {
        Position = UDim2.fromOffset(16, 0), Size = UDim2.new(0, 330, 1, -2),
        Font = Enum.Font.GothamBold, TextSize = 18, RichText = true,
    })
    local function title_str(word)
        return string.format('<font color="rgb(%d,%d,%d)">%s</font>  <font size="12" color="rgb(125,140,176)">%s</font>',
            math.floor(accent.R * 255), math.floor(accent.G * 255), math.floor(accent.B * 255), word, DZ_VERSION)
    end
    reg(function() titleText.Text = title_str("SYMBIOTE") end)
    if TERM then
        -- terminal flavour: now and then the title glitches for a moment
        local GL = { "SYMB10TE", "SYM8IOTE", "S_MBIOTE", "SYMBIOT3", "5YMBIOTE", "SYMBI0TE" }
        task.spawn(function()
            while running and my_gen == menu_gen do
                sleep_running(1.5)
                if running and my_gen == menu_gen and win.Visible and math.random() < 0.55 then
                    local off = math.random(2, 6)
                    titleText.Position = UDim2.fromOffset(16 + (math.random(0, 1) == 0 and -off or off), math.random(-2, 2))
                    titleText.Text = title_str(GL[math.random(1, #GL)])
                    task.wait(math.random(1, 4) / 10)
                    titleText.Position = UDim2.fromOffset(16, 0)
                    titleText.Text = title_str("SYMBIOTE")
                end
            end
        end)
    end
    local hint = label(title, "", {
        AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -48, 0, 0), Size = UDim2.new(0, 150, 1, -2),
        TextXAlignment = Enum.TextXAlignment.Right, TextSize = 12, TextColor3 = C.muted,
    })
    local function refresh_hint()
        hint.Text = "[" .. Window.HideKey.Name .. "] hide / show"
    end
    refresh_hint()
    local hideBtn = mk("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, -1), Size = UDim2.fromOffset(26, 26),
        BackgroundColor3 = C.elem, Text = "-", Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = C.text,
        AutoButtonColor = false,
    }, title)
    corner(hideBtn, 6)
    hideBtn.MouseButton1Click:Connect(function() Window:SetVisible(false) end)

    title.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            local sp, st = input.Position, win.Position
            U.drag = function(i)
                local d = i.Position - sp
                win.Position = UDim2.new(st.X.Scale, st.X.Offset + d.X, st.Y.Scale, st.Y.Offset + d.Y)
            end
        end
    end)

    -- sidebar + pages
    local side = mk("Frame", {
        Position = UDim2.fromOffset(0, 44), Size = UDim2.new(0, 132, 1, -44),
        BackgroundColor3 = C.panel, BackgroundTransparency = 0.35, BorderSizePixel = 0,
    }, content)
    mk("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, side)
    mk("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, side)
    -- profile footer (avatar, names, id, credit)
    local foot = mk("Frame", {
        AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(0, 132, 0, 78),
        BackgroundColor3 = C.panel, BackgroundTransparency = 0.2, BorderSizePixel = 0, ZIndex = 5,
    }, content)
    local avatar = mk("ImageLabel", {
        Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(40, 40), BackgroundColor3 = C.elem,
        BorderSizePixel = 0, ZIndex = 6,
        Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", LP.UserId),
    }, foot)
    corner(avatar, 20)
    task.spawn(function()
        local ok, img = pcall(function()
            return Players:GetUserThumbnailAsync(LP.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
        end)
        if ok and type(img) == "string" and img ~= "" and avatar.Parent then avatar.Image = img end
    end)
    mk("Frame", { Size = UDim2.new(1, -16, 0, 1), Position = UDim2.fromOffset(8, 0), BackgroundColor3 = C.stroke, BorderSizePixel = 0, ZIndex = 6 }, foot)
    local onl = mk("Frame", { Position = UDim2.fromOffset(38, 38), Size = UDim2.fromOffset(10, 10), BackgroundColor3 = Color3.fromRGB(0, 230, 90), BorderSizePixel = 0, ZIndex = 8 }, foot)
    corner(onl, 5)
    stroke(onl, C.panel, 2, 0)
    label(foot, LP.DisplayName, { Position = UDim2.fromOffset(54, 9), Size = UDim2.new(1, -58, 0, 16),
        Font = Enum.Font.GothamBold, TextSize = 12, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 6 })
    label(foot, "@" .. LP.Name, { Position = UDim2.fromOffset(54, 26), Size = UDim2.new(1, -58, 0, 14),
        TextSize = 10, TextColor3 = C.muted, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 6 })
    label(foot, "ID: " .. tostring(LP.UserId), { Position = UDim2.fromOffset(8, 56), Size = UDim2.new(1, -12, 0, 14),
        TextSize = 10, TextColor3 = C.muted, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 6 })
    local pagesHost = mk("Frame", {
        Position = UDim2.fromOffset(144, 82), Size = UDim2.new(1, -156, 1, -94), BackgroundTransparency = 1,
    }, content)
    -- page header: big tab name + one-line description, then a thin divider
    local PAGE_DESC = {
        AIM = "Soft aim pull and tuning", ESP = "Outline chams, HP bar and names", FOV = "FOV circle and aim line",
        RECOIL = "Recoil control for Dropzone", KEYS = "Rebind every hotkey", STATUS = "What is working right now",
        THEME = "Style, accent, opacity and background", SETTINGS = "Save, load and share your config",
        ABOUT = "Risk and credits",
    }
    local pageHead = label(content, "", {
        Position = UDim2.fromOffset(144, 50), Size = UDim2.new(1, -156, 0, 24), RichText = true,
        Font = Enum.Font.GothamBold, TextSize = 17, TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local pageHeadName = ""
    local function set_header(name)
        if name then pageHeadName = name end
        local d = PAGE_DESC[pageHeadName] or ""
        pageHead.Text = string.format('<font color="rgb(%d,%d,%d)">%s</font>   <font size="12" color="rgb(125,140,176)">%s</font>',
            math.floor(accent.R * 255), math.floor(accent.G * 255), math.floor(accent.B * 255), pageHeadName, d)
    end
    reg(function() set_header(nil) end)
    local headLine = mk("Frame", { Position = UDim2.fromOffset(144, 76), Size = UDim2.new(1, -156, 0, 1),
        BackgroundColor3 = C.stroke, BackgroundTransparency = 0.3, BorderSizePixel = 0 }, content)

    local function column(parent, right)
        local sf = mk("ScrollingFrame", {
            BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(0.5, -5, 1, 0),
            Position = right and UDim2.new(0.5, 5, 0, 0) or UDim2.new(0, 0, 0, 0),
            ScrollBarThickness = 4, ScrollBarImageTransparency = 0.25, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(),
            ScrollBarImageColor3 = accent,
        }, parent)
        reg(function() sf.ScrollBarImageColor3 = accent end)
        mk("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, sf)
        mk("UIPadding", { PaddingRight = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }, sf)
        return sf
    end

    local tabs = {}
    local tab_ready = false
    local function pop_tab(t)
        for ci, col in ipairs({ t.left, t.right }) do
            local kids = {}
            for _, c in ipairs(col:GetChildren()) do
                if c:IsA("Frame") then kids[#kids + 1] = c end
            end
            table.sort(kids, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
            for i, c in ipairs(kids) do
                local sc = c:FindFirstChild("PopScale")
                if not sc then sc = mk("UIScale", { Name = "PopScale" }, c) end
                sc.Scale = 0.86
                task.delay((i - 1) * 0.06 + (ci - 1) * 0.03, function()
                    if sc.Parent then
                        pcall(function()
                            TweenService:Create(sc, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
                        end)
                    end
                end)
            end
        end
    end
    local function select_tab(t)
        local was = t.sel
        for _, x in ipairs(tabs) do
            x.sel = (x == t)
            x.page.Visible = x.sel
            x.paint()
            if x.sel then set_header(x.name) end
        end
        if tab_ready and not was then pop_tab(t) end
    end
    local function add_tab(name)
        local t = { sel = false, name = name }
        t.btn = mk("TextButton", {
            Size = UDim2.new(1, 0, 0, 31), BackgroundColor3 = C.elem, BackgroundTransparency = 1,
            AutoButtonColor = false, Text = TERM and ("  > " .. name) or ("   " .. name), Font = Enum.Font.GothamMedium, TextSize = 13,
            TextColor3 = C.muted, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = uid(),
        }, side)
        corner(t.btn, 7)
        t.bar = mk("Frame", { Size = UDim2.new(0, 3, 0, 18), Position = UDim2.new(0, 2, 0.5, -9), BorderSizePixel = 0, Visible = false }, t.btn)
        corner(t.bar, 2)
        t.page = mk("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false }, pagesHost)
        t.left = column(t.page, false)
        t.right = column(t.page, true)
        t.paint = function()
            t.btn.BackgroundTransparency = t.sel and 0.1 or 1
            t.btn.TextColor3 = t.sel and C.text or C.muted
            t.bar.Visible = t.sel
            t.bar.BackgroundColor3 = accent
        end
        reg(t.paint)
        t.btn.MouseButton1Click:Connect(function() select_tab(t) end)
        t.btn.MouseEnter:Connect(function()
            if not t.sel then tween(t.btn, 0.12, { BackgroundTransparency = 0.7 }) tween(t.btn, 0.12, { TextColor3 = C.text }) end
        end)
        t.btn.MouseLeave:Connect(function()
            if not t.sel then tween(t.btn, 0.12, { BackgroundTransparency = 1 }) tween(t.btn, 0.12, { TextColor3 = C.muted }) end
        end)
        tabs[#tabs + 1] = t
        return t
    end

    -- ---- widgets ----
    local Section = {}
    Section.__index = Section

    local function new_section(col, name)
        local f = mk("Frame", {
            Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C.panel,
            BackgroundTransparency = 0.25, BorderSizePixel = 0, LayoutOrder = uid(),
        }, col)
        corner(f, 9)
        local pst = stroke(f, C.stroke, 1, 0.2)
        local pg = mk("UIGradient", { Color = border_seq(), Enabled = false }, pst)
        local pinfo = { st = pst, g = pg, page = col.Parent }
        neon_panels[#neon_panels + 1] = pinfo
        panel_style(pinfo)
        panels[#panels + 1] = f
        pcall(function()
            mk("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 0.3) }) }, f)
        end)
        mk("UIListLayout", { Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder }, f)
        mk("UIPadding", {
            PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 11),
            PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12),
        }, f)
        local h = label(f, (TERM and "> " or "") .. string.upper(name), {
            Size = UDim2.new(1, 0, 0, 18), Font = Enum.Font.GothamBold, TextSize = 12, LayoutOrder = uid(),
        })
        reg(function() h.TextColor3 = accent end)
        mk("UIPadding", { PaddingLeft = UDim.new(0, 9) }, h)
        local hbar = mk("Frame", { Position = UDim2.fromOffset(-9, 2), Size = UDim2.fromOffset(3, 14), BorderSizePixel = 0 }, h)
        corner(hbar, 2)
        reg(function() hbar.BackgroundColor3 = accent end)
        local div = mk("Frame", { Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.stroke, BackgroundTransparency = 0.35,
            BorderSizePixel = 0, LayoutOrder = uid() }, f)
        return setmetatable({ frame = f }, Section)
    end

    local function row(sec, h)
        return mk("Frame", { Size = UDim2.new(1, 0, 0, h), BackgroundTransparency = 1, LayoutOrder = uid() }, sec.frame)
    end

    -- soft highlight behind a row while the mouse is over its control
    local function hover_row(r, btn)
        local bg = mk("Frame", { Size = UDim2.new(1, 12, 1, 4), Position = UDim2.fromOffset(-6, -2),
            BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 0 }, r)
        corner(bg, 7)
        btn.MouseEnter:Connect(function() tween(bg, 0.12, { BackgroundTransparency = 0.93 }) end)
        btn.MouseLeave:Connect(function() tween(bg, 0.12, { BackgroundTransparency = 1 }) end)
    end

    function Section:AddLabel(text)
        mk("TextLabel", {
            Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
            Text = text, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = C.muted, TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = uid(),
            LineHeight = 1.15,
        }, self.frame)
    end

    function Section:AddKV(k, v, vcol)
        local r = row(self, 20)
        label(r, k, { Size = UDim2.new(0.42, 0, 1, 0), TextSize = 12, TextColor3 = C.muted })
        label(r, v, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.new(0.58, 0, 1, 0),
            TextSize = 12, Font = Enum.Font.GothamMedium, TextXAlignment = Enum.TextXAlignment.Right,
            TextColor3 = vcol or C.text, TextTruncate = Enum.TextTruncate.AtEnd })
    end

    function Section:AddInfo(text)
        local l = mk("TextLabel", {
            Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
            Text = text or "", Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = C.muted, TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = uid(),
        }, self.frame)
        return { Set = function(t, col) l.Text = tostring(t) l.TextColor3 = col or C.muted end }
    end

    function Section:AddStatus(text)
        local r = row(self, 18)
        local dot = mk("Frame", { Size = UDim2.fromOffset(10, 10), Position = UDim2.new(0, 0, 0.5, -5),
            BackgroundColor3 = C.muted, BorderSizePixel = 0 }, r)
        corner(dot, 5)
        local l = label(r, text or "", { Position = UDim2.fromOffset(17, 0), Size = UDim2.new(1, -17, 1, 0), TextSize = 12,
            TextTruncate = Enum.TextTruncate.AtEnd })
        return { Set = function(t, col) l.Text = tostring(t) dot.BackgroundColor3 = col or C.muted end }
    end

    function Section:AddState(name)
        local r = row(self, 30)
        local card = mk("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.elem, BackgroundTransparency = 0.55, BorderSizePixel = 0 }, r)
        corner(card, 8)
        stroke(card, C.stroke, 1, 0.5)
        local pd = make_pulse(r, 17, 15, 8)
        label(r, name, { Position = UDim2.fromOffset(32, 0), Size = UDim2.new(0.55, -34, 1, 0), TextSize = 12,
            Font = Enum.Font.GothamMedium, TextTruncate = Enum.TextTruncate.AtEnd })
        local sl = label(r, "DISABLED", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 0), Size = UDim2.new(0.45, 0, 1, 0),
            TextSize = 11, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Right })
        local obj = {}
        function obj.Set(state)
            if not STATE[state] then state = "DISABLED" end
            pd.Set(state)
            sl.Text = state
            sl.TextColor3 = STATE[state].col
        end
        obj.Set("DISABLED")
        return obj
    end

    function Section:AddHero(o)
        local r = row(self, 86)
        local t = label(r, o.Title, { Size = UDim2.new(1, 0, 0, 36), Font = Enum.Font.GothamBlack, TextSize = 30, TextColor3 = accent })
        reg(function() t.TextColor3 = accent end)
        label(r, o.Sub, { Position = UDim2.fromOffset(0, 38), Size = UDim2.new(1, 0, 0, 16), TextSize = 12, TextColor3 = C.muted })
        local x = 0
        for _, txt in ipairs(o.Chips or {}) do
            local w = 14 + #txt * 7
            local chip = mk("Frame", { Position = UDim2.fromOffset(x, 62), Size = UDim2.fromOffset(w, 20), BackgroundColor3 = C.elem, BorderSizePixel = 0 }, r)
            corner(chip, 10)
            local cs = stroke(chip, accent, 1, 0.4)
            reg(function() cs.Color = accent end)
            label(chip, txt, { Size = UDim2.fromScale(1, 1), TextSize = 11, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.text })
            x = x + w + 6
        end
    end

    function Section:AddToggle(o)
        local r = row(self, 26)
        label(r, o.Name, { Size = UDim2.new(1, -48, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
        local sw = mk("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(38, 20), BackgroundColor3 = C.elem, BorderSizePixel = 0 }, r)
        corner(sw, 10)
        local sws = stroke(sw, C.stroke, 1, 0.3)
        local knob = mk("Frame", { Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(2, 2), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, sw)
        corner(knob, 8)
        local btn = mk("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "" }, r)
        hover_row(r, btn)
        local state = o.Default and true or false
        local function render(anim)
            local pos = state and UDim2.fromOffset(20, 2) or UDim2.fromOffset(2, 2)
            local col = state and accent or C.elem
            if anim then
                tween(knob, 0.12, { Position = pos })
                tween(sw, 0.12, { BackgroundColor3 = col })
                tween(sws, 0.12, { Color = state and accent or C.stroke })
            else
                knob.Position = pos
                sw.BackgroundColor3 = col
                sws.Color = state and accent or C.stroke
            end
        end
        reg(function() render(false) end)
        btn.MouseButton1Click:Connect(function()
            state = not state
            render(true)
            if o.Callback then pcall(o.Callback, state) end
        end)
        return {
            Set = function(v) state = v and true or false render(true) end,
            Get = function() return state end,
        }
    end

    function Section:AddSlider(o)
        local min, max, step = o.Min, o.Max, o.Step or 1
        local r = row(self, 40)
        label(r, o.Name, { Size = UDim2.new(1, -70, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd })
        local valL = label(r, "", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(64, 18),
            TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.text, TextSize = 11, Font = Enum.Font.GothamMedium,
            BackgroundTransparency = 0.35, BackgroundColor3 = C.elem, TextTruncate = Enum.TextTruncate.AtEnd })
        corner(valL, 5)
        local track = mk("Frame", { Position = UDim2.new(0, 0, 0, 26), Size = UDim2.new(1, 0, 0, 6), BackgroundColor3 = C.elem, BorderSizePixel = 0 }, r)
        corner(track, 3)
        local fill = mk("Frame", { Size = UDim2.new(0, 0, 1, 0), BorderSizePixel = 0 }, track)
        corner(fill, 3)
        local knob = mk("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(13, 13), Position = UDim2.new(0, 0, 0.5, 0), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 3 }, track)
        corner(knob, 7)
        local kst = stroke(knob, accent, 2, 0)
        reg(function() fill.BackgroundColor3 = accent kst.Color = accent end)
        local hit = mk("TextButton", { Position = UDim2.new(0, 0, 0, 16), Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1, Text = "" }, r)
        hover_row(r, hit)
        pcall(function() mk("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(175, 175, 175)) }, fill) end)
        hit.MouseEnter:Connect(function() tween(knob, 0.1, { Size = UDim2.fromOffset(16, 16) }) end)
        hit.MouseLeave:Connect(function() tween(knob, 0.1, { Size = UDim2.fromOffset(13, 13) }) end)
        local val = o.Default or min
        local function fmt(v)
            local s
            if step >= 1 then s = tostring(math.floor(v + 0.5))
            elseif step >= 0.1 then s = string.format("%.1f", v)
            else s = string.format("%.2f", v) end
            return s .. (o.Suffix or "")
        end
        local function setv(v, fire)
            v = math.clamp(v, min, max)
            v = math.floor((v - min) / step + 0.5) * step + min
            v = math.clamp(tonumber(string.format("%.4f", v)) or v, min, max)
            val = v
            local frac = (max > min) and ((v - min) / (max - min)) or 0
            fill.Size = UDim2.new(frac, 0, 1, 0)
            knob.Position = UDim2.new(frac, 0, 0.5, 0)
            valL.Text = fmt(v)
            if fire and o.Callback then pcall(o.Callback, v) end
        end
        local function from_x(x)
            local w = math.max(track.AbsoluteSize.X, 1)
            setv(min + (max - min) * math.clamp((x - track.AbsolutePosition.X) / w, 0, 1), true)
        end
        hit.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                U.slide = { move = from_x, commit = o.Commit }
                from_x(input.Position.X)
            end
        end)
        setv(val, false)
        return { Set = function(v) setv(v, false) end, Get = function() return val end }
    end

    function Section:AddDropdown(o)
        local r = row(self, 28)
        label(r, o.Name, { Size = UDim2.new(0.45, 0, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
        local btn = mk("TextButton", {
            AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.new(0.55, 0, 0, 24),
            BackgroundColor3 = C.elem, Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = C.text, AutoButtonColor = false, Text = "",
        }, r)
        corner(btn, 6)
        stroke(btn, C.stroke, 1, 0.2)
        hover_row(r, btn)
        local idx = 1
        for i, v in ipairs(o.Values) do if v == o.Default then idx = i end end
        local function render() btn.Text = tostring(o.Values[idx]) .. "  >" end
        render()
        btn.MouseButton1Click:Connect(function()
            idx = idx % #o.Values + 1
            render()
            if o.Callback then pcall(o.Callback, o.Values[idx]) end
        end)
        return { Set = function(v) for i, x in ipairs(o.Values) do if x == v then idx = i end end render() end }
    end

    function Section:AddButton(o)
        local btn = mk("TextButton", {
            Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = C.elem, Text = o.Name, Font = Enum.Font.GothamMedium,
            TextSize = 13, TextColor3 = C.text, AutoButtonColor = false, LayoutOrder = uid(),
        }, self.frame)
        corner(btn, 7)
        local st = stroke(btn, o.Risky and Color3.fromRGB(220, 70, 70) or C.stroke, 1, 0.2)
        reg(function() if not o.Risky then st.Color = accent end end)
        btn.MouseEnter:Connect(function() tween(btn, 0.1, { BackgroundColor3 = o.Risky and Color3.fromRGB(80, 30, 36) or Color3.fromRGB(36, 52, 92) }) end)
        btn.MouseLeave:Connect(function() tween(btn, 0.1, { BackgroundColor3 = C.elem }) end)
        btn.MouseButton1Click:Connect(function() if o.Callback then pcall(o.Callback) end end)
        return btn
    end

    function Section:AddPicker(o)
        local box = mk("ScrollingFrame", {
            Size = UDim2.new(1, 0, 0, o.Height or 120), BackgroundColor3 = C.elem, BorderSizePixel = 0,
            ScrollBarThickness = 4, ScrollBarImageColor3 = accent, CanvasSize = UDim2.new(),
            AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, LayoutOrder = uid(),
        }, self.frame)
        corner(box, 8)
        stroke(box, C.stroke, 1, 0.2)
        mk("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, box)
        mk("UIPadding", { PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5), PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 9) }, box)
        local items = {}
        local obj = {}
        function obj.Refresh(names, selected)
            for _, b in ipairs(items) do pcall(function() b:Destroy() end) end
            items = {}
            if #names == 0 then
                items[1] = mk("TextLabel", { Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1, Text = o.Empty or "Nothing here yet.",
                    Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = C.muted }, box)
                return
            end
            for i, n in ipairs(names) do
                local on = (n == selected)
                -- one selectable line: accent bar on the left, tinted background and a SELECTED tag when chosen
                local b = mk("TextButton", {
                    Size = UDim2.new(1, 0, 0, 30), LayoutOrder = i, AutoButtonColor = false, Text = "",
                    BackgroundColor3 = on and Color3.fromRGB(34, 48, 86) or C.panel, BackgroundTransparency = on and 0 or 0.25,
                }, box)
                corner(b, 6)
                local bar = mk("Frame", { Size = UDim2.new(0, 3, 1, -10), Position = UDim2.fromOffset(5, 5), BackgroundColor3 = accent,
                    BorderSizePixel = 0, Visible = on }, b)
                corner(bar, 2)
                if on then stroke(b, accent, 1, 0.35) end
                mk("TextLabel", { Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -100, 1, 0), BackgroundTransparency = 1, Text = n,
                    Font = on and Enum.Font.GothamBold or Enum.Font.GothamMedium, TextSize = 12, TextColor3 = C.text,
                    TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd }, b)
                if on then
                    mk("TextLabel", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(70, 16),
                        BackgroundTransparency = 1, Text = "SELECTED", Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = accent,
                        TextXAlignment = Enum.TextXAlignment.Right }, b)
                end
                b.MouseEnter:Connect(function() if not on then tween(b, 0.1, { BackgroundTransparency = 0 }) end end)
                b.MouseLeave:Connect(function() if not on then tween(b, 0.1, { BackgroundTransparency = 0.25 }) end end)
                b.MouseButton1Click:Connect(function()
                    if o.Callback then pcall(o.Callback, n) end
                    obj.Refresh(names, n)
                end)
                items[#items + 1] = b
            end
        end
        return obj
    end

    function Section:AddKeybind(o)
        local r = row(self, 28)
        label(r, o.Name, { Size = UDim2.new(0.55, 0, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
        local btn = mk("TextButton", {
            AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.new(0.45, 0, 0, 24),
            BackgroundColor3 = C.elem, Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = C.text, AutoButtonColor = false, Text = "",
        }, r)
        corner(btn, 6)
        local st = stroke(btn, C.stroke, 1, 0.2)
        hover_row(r, btn)
        local function render()
            if U.binding and U.binding.btn == btn then
                btn.Text = "press a key..."
                st.Color = accent
            else
                btn.Text = "[" .. o.Get().Name .. "]"
                st.Color = C.stroke
            end
        end
        render()
        btn.MouseButton1Click:Connect(function()
            if U.binding then
                local old = U.binding
                U.binding = nil
                old.render()
            end
            U.binding = { btn = btn, render = render, cb = o.Set }
            Window.Binding = true
            render()
        end)
        return { Render = render }
    end

    -- ---- shared color wheel popup (built the first time a color is opened) ----
    local PK = nil
    local function hex_of(c)
        return string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
    end
    local function to_hsv(c)
        local ok, h, sat, v = pcall(function() return c:ToHSV() end)
        if ok and h then return h, sat, v end
        local mx, mn = math.max(c.R, c.G, c.B), math.min(c.R, c.G, c.B)
        local d = mx - mn
        local hh = 0
        if d > 0 then
            if mx == c.R then hh = ((c.G - c.B) / d) % 6
            elseif mx == c.G then hh = (c.B - c.R) / d + 2
            else hh = (c.R - c.G) / d + 4 end
            hh = hh / 6
        end
        return hh, (mx > 0) and (d / mx) or 0, mx
    end
    local function screen_xy(input)
        if input and input.UserInputType == Enum.UserInputType.Touch then
            local ok, ins = pcall(function() return GuiService:GetGuiInset() end)
            return input.Position.X, input.Position.Y + ((ok and ins) and ins.Y or 0)
        end
        local m = UserInputService:GetMouseLocation()
        return m.X, m.Y
    end
    local function build_picker()
        local P = { h = 0, s = 0, v = 1, target = nil }
        local back = mk("TextButton", { Name = "ColorPicker", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
            BackgroundTransparency = 0.45, Text = "", AutoButtonColor = false, Visible = false, ZIndex = 50, BorderSizePixel = 0 }, content)
        local box = mk("TextButton", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(244, 340), BackgroundColor3 = C.panel, BorderSizePixel = 0, Text = "", AutoButtonColor = false }, back)
        corner(box, 12)
        local bst = stroke(box, accent, 1.5, 0.1)
        reg(function() bst.Color = accent end)
        local ttl = label(box, "Pick a color", { Position = UDim2.fromOffset(16, 10), Size = UDim2.new(1, -32, 0, 22),
            Font = Enum.Font.GothamBold, TextSize = 15, TextTruncate = Enum.TextTruncate.AtEnd })
        label(box, "Drag on the wheel. The slider below changes brightness.", { Position = UDim2.fromOffset(16, 30), Size = UDim2.new(1, -32, 0, 14),
            TextSize = 10, TextColor3 = C.muted })

        local WS = 156
        local WX, WY = 44, 54
        local wheel = mk("CanvasGroup", { Position = UDim2.fromOffset(WX, WY), Size = UDim2.fromOffset(WS, WS),
            BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, box)
        corner(wheel, WS / 2)
        for i = 0, 59 do
            local th = i * 3
            local a = Color3.fromHSV(th / 360, 1, 1)
            local b = Color3.fromHSV(((th + 180) % 360) / 360, 1, 1)
            local sp = mk("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(WS + 6, 8), Rotation = th, BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, wheel)
            mk("UIGradient", { Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, b), ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)), ColorSequenceKeypoint.new(1, a) }) }, sp)
        end
        local shade = mk("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1,
            BorderSizePixel = 0, ZIndex = 5 }, wheel)
        local ring = mk("Frame", { Position = UDim2.fromOffset(WX - 2, WY - 2), Size = UDim2.fromOffset(WS + 4, WS + 4),
            BackgroundTransparency = 1, BorderSizePixel = 0 }, box)
        corner(ring, (WS + 4) / 2)
        stroke(ring, C.stroke, 2, 0)
        local marker = mk("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(14, 14), BorderSizePixel = 0, ZIndex = 6 }, box)
        corner(marker, 7)
        stroke(marker, Color3.new(1, 1, 1), 2, 0)
        local whit = mk("TextButton", { Position = UDim2.fromOffset(WX, WY), Size = UDim2.fromOffset(WS, WS), BackgroundTransparency = 1, Text = "", ZIndex = 8 }, box)

        local bTrack = mk("Frame", { Position = UDim2.fromOffset(WX, WY + WS + 18), Size = UDim2.fromOffset(WS, 12), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, box)
        corner(bTrack, 6)
        local bGrad = mk("UIGradient", { Color = ColorSequence.new(Color3.new(0, 0, 0), Color3.new(1, 1, 1)) }, bTrack)
        stroke(bTrack, C.stroke, 1, 0.2)
        local bKnob = mk("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(8, 18), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 3 }, bTrack)
        corner(bKnob, 3)
        stroke(bKnob, Color3.new(0, 0, 0), 1.5, 0.2)
        local bHit = mk("TextButton", { Position = UDim2.fromOffset(WX - 6, WY + WS + 10), Size = UDim2.fromOffset(WS + 12, 28), BackgroundTransparency = 1, Text = "", ZIndex = 8 }, box)

        local prev = mk("Frame", { Position = UDim2.fromOffset(16, 282), Size = UDim2.fromOffset(40, 28), BorderSizePixel = 0 }, box)
        corner(prev, 7)
        stroke(prev, Color3.new(1, 1, 1), 1.5, 0.3)
        local hex = mk("TextBox", { Position = UDim2.fromOffset(64, 282), Size = UDim2.fromOffset(78, 28), BackgroundColor3 = C.elem,
            Text = "#FFFFFF", PlaceholderText = "#RRGGBB", TextColor3 = C.text, PlaceholderColor3 = C.muted,
            Font = Enum.Font.GothamMedium, TextSize = 13, ClearTextOnFocus = false }, box)
        corner(hex, 7)
        stroke(hex, C.stroke, 1, 0.2)
        local done = mk("TextButton", { Position = UDim2.fromOffset(150, 282), Size = UDim2.fromOffset(78, 28), BackgroundColor3 = C.elem,
            Text = "Done", Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = C.text, AutoButtonColor = false }, box)
        corner(done, 7)
        local dst = stroke(done, accent, 1, 0.1)
        reg(function() dst.Color = accent end)
        done.MouseEnter:Connect(function() tween(done, 0.1, { BackgroundColor3 = Color3.fromRGB(36, 52, 92) }) end)
        done.MouseLeave:Connect(function() tween(done, 0.1, { BackgroundColor3 = C.elem }) end)
        label(box, "Hex or drag. Rainbow stays in the row above.", { Position = UDim2.fromOffset(16, 316), Size = UDim2.new(1, -32, 0, 14),
            TextSize = 10, TextColor3 = C.muted })

        local function refresh(fire)
            local c = Color3.fromHSV(P.h, P.s, P.v)
            shade.BackgroundTransparency = P.v
            local ang = P.h * math.pi * 2
            marker.Position = UDim2.fromOffset(WX + WS / 2 + math.cos(ang) * P.s * WS / 2, WY + WS / 2 + math.sin(ang) * P.s * WS / 2)
            marker.BackgroundColor3 = c
            prev.BackgroundColor3 = c
            bGrad.Color = ColorSequence.new(Color3.new(0, 0, 0), Color3.fromHSV(P.h, P.s, 1))
            bKnob.Position = UDim2.new(P.v, 0, 0.5, 0)
            if not hex:IsFocused() then hex.Text = hex_of(c) end
            if fire and P.target and P.target.set then pcall(P.target.set, c) end
        end
        local function pick_wheel(input)
            local x, y = screen_xy(input)
            local ap, as = wheel.AbsolutePosition, wheel.AbsoluteSize
            local dx, dy = x - (ap.X + as.X / 2), y - (ap.Y + as.Y / 2)
            local d = math.sqrt(dx * dx + dy * dy)
            P.s = math.clamp(d / math.max(as.X / 2, 1), 0, 1)
            if d > 2 then P.h = (math.deg(math.atan2(dy, dx)) % 360) / 360 end
            refresh(true)
        end
        whit.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                U.slide = { move = function(_, _, inp) pick_wheel(inp) end }
                pick_wheel(input)
            end
        end)
        local function pick_bright(x)
            P.v = math.clamp((x - bTrack.AbsolutePosition.X) / math.max(bTrack.AbsoluteSize.X, 1), 0, 1)
            refresh(true)
        end
        bHit.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                U.slide = { move = pick_bright }
                pick_bright(input.Position.X)
            end
        end)
        hex.FocusLost:Connect(function()
            local t = tostring(hex.Text):gsub("#", ""):gsub("%s", "")
            if #t == 3 then t = t:sub(1, 1):rep(2) .. t:sub(2, 2):rep(2) .. t:sub(3, 3):rep(2) end
            if #t == 6 and t:match("^%x+$") then
                local c = Color3.fromRGB(tonumber(t:sub(1, 2), 16), tonumber(t:sub(3, 4), 16), tonumber(t:sub(5, 6), 16))
                P.h, P.s, P.v = to_hsv(c)
                refresh(true)
            end
            hex.Text = hex_of(Color3.fromHSV(P.h, P.s, P.v))
        end)
        local function close()
            back.Visible = false
            local t = P.target
            P.target = nil
            if t and t.done then pcall(t.done) end
        end
        done.MouseButton1Click:Connect(close)
        back.MouseButton1Click:Connect(close)
        function P.open(t)
            P.target = nil
            local c = t.get() or Color3.new(1, 1, 1)
            P.h, P.s, P.v = to_hsv(c)
            ttl.Text = t.title or "Pick a color"
            back.Visible = true
            refresh(false)
            P.target = t
        end
        P.close = close
        return P
    end
    local function open_picker(t)
        if not PK then PK = build_picker() end
        PK.open(t)
    end
    Window.OpenPicker = open_picker

    function Section:AddSwatches(o)
        local n = #o.Colors + (o.Rainbow and 1 or 0)
        local rows = math.ceil((n + (o.Rainbow and 0 or 1)) / 10)
        if o.Rainbow then rows = math.max(rows, 1) end
        local r = row(self, 24 + rows * 24)
        label(r, o.Name, { Size = UDim2.new(1, 0, 0, 18) })
        local list = {}
        local current = o.Default
        local rainbow_sel = o.Rainbow and o.RainbowOn and o.RainbowOn() or false
        local rb = nil
        local cst, chip
        local function paint()
            local on_preset = false
            for _, b in ipairs(list) do
                local on = (not rainbow_sel) and current ~= nil and near(b.color, current)
                b.st.Enabled = on
                if on then on_preset = true end
            end
            if rb then rb.Enabled = rainbow_sel end
            if chip then chip.BackgroundColor3 = current or Color3.new(1, 1, 1) end
            if cst then cst.Color = ((not rainbow_sel) and not on_preset) and accent or C.stroke end
        end
        local function place(i)
            return UDim2.fromOffset(((i - 1) % 10) * 23, 22 + math.floor((i - 1) / 10) * 24)
        end
        for i, c in ipairs(o.Colors) do
            local b = mk("TextButton", {
                Position = place(i), Size = UDim2.fromOffset(20, 20),
                BackgroundColor3 = c, Text = "", AutoButtonColor = false,
            }, r)
            corner(b, 5)
            local st = mk("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2, Enabled = false, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
            list[#list + 1] = { color = c, st = st }
            b.MouseButton1Click:Connect(function()
                current = c
                rainbow_sel = false
                paint()
                if o.Callback then pcall(o.Callback, c, i) end
            end)
        end
        local cpos
        if o.Rainbow then
            local i = #o.Colors + 1
            local b = mk("TextButton", {
                Position = place(i), Size = UDim2.fromOffset(20, 20),
                BackgroundColor3 = Color3.new(1, 1, 1), Text = "", AutoButtonColor = false,
            }, r)
            corner(b, 5)
            mk("UIGradient", { Color = RAINBOW_SEQ, Rotation = 45 }, b)
            rb = mk("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2, Enabled = false, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
            label(r, "rainbow", { Position = place(i) + UDim2.fromOffset(26, 0), Size = UDim2.fromOffset(52, 20), TextSize = 11, TextColor3 = C.muted })
            b.MouseButton1Click:Connect(function()
                rainbow_sel = true
                paint()
                if o.OnRainbow then pcall(o.OnRainbow) end
            end)
            cpos = place(i) + UDim2.fromOffset(88, 0)
        else
            cpos = place(#o.Colors + 1)
        end
        -- custom color: opens the color wheel
        local cb = mk("TextButton", { Position = cpos, Size = UDim2.fromOffset(72, 20), BackgroundColor3 = C.elem, Text = "Custom",
            Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = C.text, AutoButtonColor = false, TextXAlignment = Enum.TextXAlignment.Left }, r)
        corner(cb, 5)
        mk("UIPadding", { PaddingLeft = UDim.new(0, 8) }, cb)
        cst = stroke(cb, C.stroke, 1, 0.2)
        chip = mk("Frame", { Position = UDim2.new(1, -24, 0.5, -6), Size = UDim2.fromOffset(12, 12), BorderSizePixel = 0 }, cb)
        corner(chip, 4)
        cb.MouseEnter:Connect(function() tween(cb, 0.1, { BackgroundColor3 = Color3.fromRGB(36, 52, 92) }) end)
        cb.MouseLeave:Connect(function() tween(cb, 0.1, { BackgroundColor3 = C.elem }) end)
        cb.MouseButton1Click:Connect(function()
            open_picker({
                title = o.Name,
                get = function() return current end,
                set = function(c)
                    current = c
                    rainbow_sel = false
                    paint()
                    if o.Callback then pcall(o.Callback, c, 0) end
                end,
                done = o.Done,
            })
        end)
        paint()
    end

    function Section:AddTextBox(o)
        local r = row(self, 52)
        label(r, o.Name, { Size = UDim2.new(1, 0, 0, 18) })
        local tb = mk("TextBox", {
            Position = UDim2.new(0, 0, 0, 22), Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = C.elem,
            Text = o.Default or "", PlaceholderText = o.Placeholder or "", PlaceholderColor3 = C.muted,
            TextColor3 = C.text, Font = Enum.Font.Gotham, TextSize = 12, ClearTextOnFocus = false,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, r)
        corner(tb, 6)
        mk("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, tb)
        local st = stroke(tb, C.stroke, 1, 0.2)
        reg(function() if tb:IsFocused() then st.Color = accent end end)
        tb.Focused:Connect(function() st.Color = accent end)
        tb.FocusLost:Connect(function(enter)
            st.Color = C.stroke
            if o.Callback then pcall(o.Callback, tb.Text, enter) end
        end)
        return tb
    end

    -- ---- global input plumbing ----
    bind_m(UserInputService.InputBegan:Connect(function(input)
        if U.binding and input.UserInputType == Enum.UserInputType.Keyboard then
            local b = U.binding
            U.binding = nil
            Window.Binding = false
            Window.Consumed = input
            if input.KeyCode ~= Enum.KeyCode.Escape then pcall(b.cb, input.KeyCode) end
            b.render()
        end
    end))
    bind_m(UserInputService.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
            if U.drag then pcall(U.drag, input) end
            if U.slide then pcall(U.slide.move, input.Position.X, input.Position.Y, input) end
        end
    end))
    bind_m(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            U.drag = nil
            if U.slide then
                local s = U.slide
                U.slide = nil
                if s.commit then pcall(s.commit) end
            end
        end
    end))

    local win_alpha = math.clamp(tonumber(saved.win_alpha) or 100, 10, 100)
    Window.Alpha = win_alpha
    neon_apply()   -- the outer border fades together with the rest of the window
    function Window:SetVisible(v)
        self.Toggle = v and true or false
        if self.Toggle then
            win.Visible = true
            tween(win, 0.18, { GroupTransparency = 1 - win_alpha / 100 })
        else
            tween(win, 0.15, { GroupTransparency = 1 })
            task.delay(0.17, function()
                if not Window.Toggle then win.Visible = false end
            end)
        end
    end

    local SWATCH = {
        Color3.fromRGB(255, 0, 0),     -- red
        Color3.fromRGB(255, 128, 0),   -- orange
        Color3.fromRGB(255, 255, 0),   -- yellow
        Color3.fromRGB(0, 255, 60),    -- green
        Color3.fromRGB(0, 255, 255),   -- cyan
        Color3.fromRGB(0, 110, 255),   -- blue
        Color3.fromRGB(170, 0, 255),   -- purple
        Color3.fromRGB(255, 0, 200),   -- pink
        Color3.fromRGB(255, 255, 255), -- white
        Color3.fromRGB(0, 0, 0),       -- black
    }

    -- tabs, in the order they show in the sidebar
    local tAim = add_tab("AIM")
    local tEsp = add_tab("ESP")
    local tFov = add_tab("FOV")
    local tRec = add_tab("RECOIL")
    local tKeys = add_tab("KEYS")
    local tStat = add_tab("STATUS")
    local tTheme = add_tab("THEME")
    local tSet = add_tab("SETTINGS")
    local tAbout = add_tab("ABOUT")

    -- ================= AIM =================
    local sAim = new_section(tAim.left, "Soft aim")
    ui_refs.aim = sAim:AddToggle({ Name = "Enabled", Default = CONFIG.aim.enabled,
        Callback = function(v) CONFIG.aim.enabled = v end })
    sAim:AddDropdown({ Name = "Hitbox", Values = { "Head", "UpperTorso", "HumanoidRootPart" }, Default = CONFIG.aim.hit_part,
        Callback = function(v) CONFIG.aim.hit_part = v end })
    sAim:AddToggle({ Name = "Sticky lock", Default = CONFIG.aim.sticky,
        Callback = function(v) CONFIG.aim.sticky = v end })
    sAim:AddToggle({ Name = "Wall check", Default = CONFIG.aim.wall_check,
        Callback = function(v) CONFIG.aim.wall_check = v end })
    sAim:AddToggle({ Name = "Ignore teammates", Default = CONFIG.aim.team_check,
        Callback = function(v) CONFIG.aim.team_check = v end })
    sAim:AddToggle({ Name = "Include NPCs", Default = CONFIG.aim.include_npcs,
        Callback = function(v) CONFIG.aim.include_npcs = v end })
    sAim:AddToggle({ Name = "Predict fall / jump", Default = CONFIG.aim.predict_fall,
        Callback = function(v) CONFIG.aim.predict_fall = v end })
    sAim:AddInfo("Soft aim gently pulls your crosshair toward the player closest to it. It never snaps. If nothing locks while a visible player is inside the circle, it reloads itself until it works, then it stops reloading.")
    local sFov = new_section(tFov.left, "FOV circle")
    sFov:AddToggle({ Name = "Show circle", Default = CONFIG.aim.show_fov,
        Callback = function(v) CONFIG.aim.show_fov = v end })
    sFov:AddSlider({ Name = "FOV radius", Min = 10, Max = 800, Step = 5, Suffix = " px", Default = CONFIG.aim.fov,
        Callback = function(v) CONFIG.aim.fov = v end })
    sFov:AddSwatches({ Name = "Circle color", Colors = SWATCH, Default = CONFIG.aim.fov_color, Rainbow = true,
        RainbowOn = function() return CONFIG.aim.fov_rainbow end,
        Callback = function(c) CONFIG.aim.fov_color = c CONFIG.aim.fov_rainbow = false end,
        OnRainbow = function() CONFIG.aim.fov_rainbow = true end })
    local sLine = new_section(tFov.right, "Aim line")
    sLine:AddToggle({ Name = "Aim line to target", Default = CONFIG.aim.show_line,
        Callback = function(v) CONFIG.aim.show_line = v end })
    sLine:AddLabel("Draws a line from your crosshair to the spot the soft aim is pulling toward. It uses the same color as the FOV circle.")

    local sTune = new_section(tAim.right, "Tuning")
    sTune:AddSlider({ Name = "Sensitivity", Min = 1, Max = 10, Step = 0.5, Default = CONFIG.aim.sensitivity,
        Callback = function(v) CONFIG.aim.sensitivity = v end })
    sTune:AddSlider({ Name = "Prediction", Min = 0, Max = 400, Step = 5, Suffix = " ms", Default = math.floor(CONFIG.aim.lead * 1000 + 0.5),
        Callback = function(v) CONFIG.aim.lead = v / 1000 end })
    sTune:AddSlider({ Name = "Anti-jitter", Min = 5, Max = 40, Step = 1, Default = CONFIG.aim.smooth_aim,
        Callback = function(v) CONFIG.aim.smooth_aim = v end })
    sTune:AddSlider({ Name = "Trace", Min = 0, Max = 100, Step = 5, Suffix = " %", Default = math.floor(CONFIG.aim.trace * 100 + 0.5),
        Callback = function(v) CONFIG.aim.trace = v / 100 end })
    sTune:AddSlider({ Name = "Anti-shake radius", Min = 0, Max = 5, Step = 0.1, Suffix = " deg", Default = CONFIG.aim.lock_radius,
        Callback = function(v) CONFIG.aim.lock_radius = v end })
    sTune:AddSlider({ Name = "Pull-away speed", Min = 4, Max = 80, Step = 1, Suffix = " px", Default = CONFIG.aim.break_speed,
        Callback = function(v) CONFIG.aim.break_speed = v end })
    sTune:AddSlider({ Name = "Max distance", Min = 100, Max = 10000, Step = 100, Suffix = " studs", Default = CONFIG.aim.max_distance,
        Callback = function(v) CONFIG.aim.max_distance = v end })

    -- ================= VISUAL =================
    local sEsp = new_section(tEsp.left, "Outline chams")
    ui_refs.esp = sEsp:AddToggle({ Name = "Outline ESP", Default = CONFIG.esp.enabled,
        Callback = function(v)
            CONFIG.esp.enabled = v
            if not v then hide_outlines() end
        end })
    sEsp:AddSlider({ Name = "Outline opacity", Min = 5, Max = 100, Step = 5, Suffix = " %", Default = CONFIG.esp.strength,
        Callback = function(v) CONFIG.esp.strength = v end })
    sEsp:AddSlider({ Name = "Body tint", Min = 0, Max = 80, Step = 5, Suffix = " %", Default = CONFIG.esp.fill,
        Callback = function(v) CONFIG.esp.fill = v end })
    sEsp:AddToggle({ Name = "NPC ESP", Default = CONFIG.esp.include_npcs, Callback = function(v) CONFIG.esp.include_npcs = v end })
    sEsp:AddToggle({ Name = "Hide teammates", Default = CONFIG.esp.team_check, Callback = function(v) CONFIG.esp.team_check = v end })
    sEsp:AddSlider({ Name = "Max outlines", Min = 5, Max = 30, Step = 1, Default = CONFIG.esp.max_outlines,
        Callback = function(v) CONFIG.esp.max_outlines = v end })
    sEsp:AddSlider({ Name = "Max distance", Min = 100, Max = 10000, Step = 100, Suffix = " studs", Default = CONFIG.esp.max_distance,
        Callback = function(v) CONFIG.esp.max_distance = v end })

    local sInfo = new_section(tEsp.right, "HP bar and name")
    sInfo:AddLabel("The K key turns the outline and the HP bar on and off together. The switches below control each one on its own.")
    sInfo:AddToggle({ Name = "HP bar", Default = CONFIG.esp.hp_bar, Callback = function(v) CONFIG.esp.hp_bar = v end })
    sInfo:AddToggle({ Name = "Show name", Default = CONFIG.esp.show_name,
        Callback = function(v) CONFIG.esp.show_name = v end })
    sInfo:AddSlider({ Name = "Name max distance", Min = 50, Max = 3000, Step = 50, Suffix = " studs", Default = CONFIG.esp.name_dist,
        Callback = function(v) CONFIG.esp.name_dist = v end })
    sInfo:AddSlider({ Name = "HP bar width", Min = 1, Max = 10, Step = 0.5, Default = CONFIG.esp.hp_w,
        Callback = function(v) CONFIG.esp.hp_w = v end })
    sInfo:AddSlider({ Name = "HP bar height", Min = 2, Max = 40, Step = 1, Default = CONFIG.esp.hp_h,
        Callback = function(v) CONFIG.esp.hp_h = v end })
    sInfo:AddToggle({ Name = "Name small (HP bar size)", Default = CONFIG.esp.name_small,
        Callback = function(v) CONFIG.esp.name_small = v end })
    sInfo:AddSlider({ Name = "Displayname size", Min = 8, Max = 28, Step = 1, Suffix = " px", Default = CONFIG.esp.name_size,
        Callback = function(v) CONFIG.esp.name_size = v end })
    sInfo:AddSlider({ Name = "@Username size", Min = 7, Max = 24, Step = 1, Suffix = " px", Default = CONFIG.esp.sub_size,
        Callback = function(v) CONFIG.esp.sub_size = v end })
    sInfo:AddSwatches({ Name = "Name color", Colors = SWATCH, Default = CONFIG.esp.name_color, Rainbow = true,
        RainbowOn = function() return CONFIG.esp.name_rainbow end,
        Callback = function(c) CONFIG.esp.name_color = c CONFIG.esp.name_rainbow = false end,
        OnRainbow = function() CONFIG.esp.name_rainbow = true end })
    sInfo:AddLabel("The name tag ignores the K key. Use Show name to hide it.")

    local sCol = new_section(tEsp.left, "Outline colors")
    sCol:AddSwatches({ Name = "Players", Colors = SWATCH, Default = CONFIG.esp.enemy_color, Rainbow = true,
        RainbowOn = function() return CONFIG.esp.enemy_rainbow end,
        Callback = function(c) CONFIG.esp.enemy_color = c CONFIG.esp.enemy_rainbow = false end,
        OnRainbow = function() CONFIG.esp.enemy_rainbow = true end })
    sCol:AddSwatches({ Name = "NPCs", Colors = SWATCH, Default = CONFIG.esp.npc_color, Rainbow = true,
        RainbowOn = function() return CONFIG.esp.npc_rainbow end,
        Callback = function(c) CONFIG.esp.npc_color = c CONFIG.esp.npc_rainbow = false end,
        OnRainbow = function() CONFIG.esp.npc_rainbow = true end })

    local sRec = new_section(tRec.left, "Recoil control")
    ui_refs.recoil = sRec:AddToggle({ Name = "Recoil control for Dropzone", Default = R.Enabled,
        Callback = function(v)
            R.Enabled = v
            if v then pcall(recoilApply) else recoilRestore() end
        end })
    sRec:AddSlider({ Name = "Recoil amount", Min = 10, Max = 100, Step = 5, Suffix = " %", Default = math.floor(R.Scale * 100 + 0.5),
        Callback = function(v) R.Scale = v / 100 end,
        Commit = function() if R.Enabled then pcall(recoilApply) end end })
    sRec:AddLabel("This is OFF by default because it edits the game's recoil data. If your gun ever stops shooting, switch it off (Y) and re-equip the gun. Lowers your gun's recoil. 100% is the original recoil and lower values give less recoil. Re-equip the gun if you do not feel a change.")
    local sRecN = new_section(tRec.right, "How it works")
    sRecN:AddLabel("The new amount is applied when you let go of the slider.")
    sRecN:AddLabel("Your original recoil is restored first every time, so moving the slider again and again never stacks.")
    sRecN:AddLabel("Check the STATUS tab: green means the recoil data was found and changed.")

    -- ================= MISC =================
    local sHero = new_section(tAbout.left, "Welcome")
    sHero:AddHero({ Title = "SYMBIOTE", Sub = "Soft aim, outline ESP and recoil control for Dropzone.", Chips = { DZ_VERSION, "made by mon" } })
    local sWarn = new_section(tAbout.left, "Risk")
    do
        local w = sWarn:AddInfo("RISK: using scripts breaks Roblox's rules. You can be reported and banned if someone sees you. Use an alt account, never your main.")
        w.Set("RISK: using scripts breaks Roblox's rules. You can be reported and banned if someone sees you. Use an alt account, never your main.", Color3.fromRGB(255, 70, 70))
    end
    local sStat = new_section(tStat.left, "Status")
    local st_aim = sStat:AddState("Soft aim")
    local st_esp = sStat:AddState("Outline ESP")
    local st_rec = sStat:AddState("Recoil control")
    local st_trk = sStat:AddState("Script")
    task.spawn(function()
        while running and my_gen == menu_gen do
            if win.Visible then pcall(function()
                local n = 0
                for _ in pairs(models) do n = n + 1 end
                local a = "DISABLED"
                if CONFIG.aim.enabled then a = (n == 0) and "IN PROGRESS" or "WORKING" end
                st_aim.Set(a)
                local e = "DISABLED"
                if CONFIG.esp.enabled then e = (n == 0) and "IN PROGRESS" or "WORKING" end
                st_esp.Set(e)
                local r = "DISABLED"
                if R.Enabled then
                    if R.applied then r = "WORKING"
                    elseif (R.tries or 0) < 30 then r = "IN PROGRESS"
                    else r = "NOT WORKING" end
                end
                st_rec.Set(r)
                st_trk.Set("WORKING")
            end) end
            sleep_running(0.5)
        end
    end)
    sStat:AddLabel("Green: working. Yellow: in progress. Red: not working. Grey: turned off.")
    local DISCORD_URL = "https://discord.com/users/1583799688660910132"
    local sWhat = new_section(tAbout.right, "What is inside")
    sWhat:AddKV("Soft aim", "Smooth pull, never a flick")
    sWhat:AddKV("Outline ESP", "Outlines, HP bar, names")
    sWhat:AddKV("Recoil control", "Dropzone only")
    sWhat:AddKV("Theme", "Colors, border, background")
    sWhat:AddKV("Configs", "Auto save, named, shareable")
    local sCred = new_section(tAbout.right, "Credits and notice")
    sCred:AddKV("Owner / original", "6asp.")
    sCred:AddKV("Discord name", "6asp.")
    sCred:AddKV("Discord ID", "1583799688660910132")
    sCred:AddKV("made by", "mon")
    do
        local w = sCred:AddInfo("")
        w.Set("NOTICE: this script belongs to 6asp. Do not re-upload, resell, rename or claim it as your own without the owner's permission. All rights reserved.", Color3.fromRGB(255, 200, 0))
    end
    local credNote = sCred:AddInfo("")
    sCred:AddButton({ Name = "Copy Discord profile link", Callback = function()
        local clip = setclipboard or toclipboard
        if type(clip) == "function" and pcall(clip, DISCORD_URL) then
            credNote.Set("Copied. Paste it in your browser.")
        else
            print("[DZ] discord:", DISCORD_URL)
            credNote.Set("No clipboard support - link printed in the console (F9).")
        end
    end })
    local sGen = new_section(tStat.right, "General")
    sGen:AddLabel("Everything is saved to SYMBIOTE_ui.json in your executor's workspace folder. Named configs and sharing are in the SETTINGS tab.")
    sGen:AddButton({ Name = "Unload script", Risky = true, Callback = unload })

    local sKeys = new_section(tKeys.left, "Keybinds")
    sKeys:AddLabel("Click a key button, then press the key you want. Esc cancels. The menu stays on screen while you play; hold the Free cursor key to click it when your mouse is locked.")
    local function bind_key(name, id, get, set)
        sKeys:AddKeybind({ Name = name, Get = get,
            Set = function(k)
                set(k)
                saved.keys[id] = k.Name
                save_cfg()
                refresh_hint()
            end })
    end
    bind_key("Hide / show UI", "hide", function() return Window.HideKey end, function(k) Window.HideKey = k end)
    bind_key("Aim toggle", "aim", function() return CONFIG.aim.key end, function(k) CONFIG.aim.key = k end)
    bind_key("Recoil toggle", "recoil", function() return R.key end, function(k) R.key = k end)
    bind_key("ESP toggle", "esp", function() return CONFIG.esp.key end, function(k) CONFIG.esp.key = k end)
    bind_key("Free cursor (hold)", "cursor", function() return CONFIG.cursor_key end, function(k) CONFIG.cursor_key = k end)
    bind_key("Unload", "unload", function() return CONFIG.unload_key end, function(k) CONFIG.unload_key = k end)

    -- ================= THEME =================
    local STYLES = {
        Navy  = { bg = Color3.fromRGB(9, 13, 25), panel = Color3.fromRGB(16, 23, 43), elem = Color3.fromRGB(27, 38, 68),
                  stroke = Color3.fromRGB(38, 54, 96), text = Color3.fromRGB(230, 237, 252), muted = Color3.fromRGB(125, 140, 176) },
        Black = { bg = Color3.fromRGB(5, 5, 7), panel = Color3.fromRGB(13, 13, 16), elem = Color3.fromRGB(26, 26, 32),
                  stroke = Color3.fromRGB(44, 44, 54), text = Color3.fromRGB(236, 236, 242), muted = Color3.fromRGB(138, 138, 152) },
    }
    local function apply_style(name)
        local to = STYLES[name]
        if not to then return end
        local from = {}
        for k, v in pairs(C) do from[k] = v end
        for k, v in pairs(to) do C[k] = v end
        local function remap(c)
            for k, old in pairs(from) do
                if near(c, old) then return C[k] end
            end
            return nil
        end
        for _, d in ipairs(win:GetDescendants()) do
            if d:IsA("GuiObject") then
                for _, p in ipairs({ "BackgroundColor3", "TextColor3", "PlaceholderColor3" }) do
                    local ok, cur = pcall(function() return d[p] end)
                    if ok and typeof(cur) == "Color3" then
                        local n = remap(cur)
                        if n then d[p] = n end
                    end
                end
            elseif d:IsA("UIStroke") then
                local n = remap(d.Color)
                if n then d.Color = n end
            end
        end
        win.BackgroundColor3 = C.bg
    end

    local sAcc = new_section(tTheme.left, "Style and accent")
    sAcc:AddSlider({ Name = "Window opacity", Min = 10, Max = 100, Step = 5, Suffix = " %", Default = win_alpha,
        Callback = function(v)
            win_alpha = v
            Window.Alpha = v
            neon_apply()
            if Window.Toggle then win.GroupTransparency = 1 - v / 100 end
        end,
        Commit = function() saved.win_alpha = win_alpha save_cfg() end })
    sAcc:AddDropdown({ Name = "Style", Values = { "Black", "Navy" }, Default = saved.style or "Black",
        Callback = function(v)
            apply_style(v)
            saved.style = v
            save_cfg()
        end })
    sAcc:AddDropdown({ Name = "Font", Values = { "Terminal", "Clean" }, Default = TERM and "Terminal" or "Clean",
        Callback = function(v)
            saved.ui_font = (v == "Clean") and "Clean" or "Terminal"
            save_cfg()
            task.spawn(rebuild_menu)
        end })
    sAcc:AddSwatches({ Name = "Accent color", Colors = ACCENTS, Default = accent,
        Done = function() save_cfg() end,
        Callback = function(c, i)
            set_accent(c)
            if i and i > 0 then
                saved.accent = i
                saved.accent_rgb = nil
                save_cfg()
            else
                saved.accent = 0
                saved.accent_rgb = { math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5) }
            end
        end })
    local panel_alpha = tonumber(saved.panel) or 75
    local function apply_panels()
        for _, p in ipairs(panels) do p.BackgroundTransparency = 1 - panel_alpha / 100 end
    end
    sAcc:AddSlider({ Name = "Panel opacity", Min = 0, Max = 100, Step = 5, Suffix = " %", Default = panel_alpha,
        Callback = function(v) panel_alpha = v apply_panels() end,
        Commit = function() saved.panel = panel_alpha save_cfg() end })

    local DEFAULT_BG = "12397071053"   -- default background (its store thumbnail is used when the asset is not a plain image)
    local bg_vis = tonumber(saved.bg_vis) or 40
    local bg_text = type(saved.bg) == "string" and saved.bg or DEFAULT_BG
    local function apply_bg_vis()
        if bgimg.Image ~= "" then bgimg.ImageTransparency = 1 - bg_vis / 100 end
    end
    local function resolve_image(text)
        text = tostring(text or ""):gsub("%s", "")
        if text == "" then return "" end
        if text:sub(1, 5) == "file:" then
            local ok, asset = pcall(function() return getcustomasset(text:sub(6)) end)
            return (ok and asset) or ""
        end
        local id = text:match("%d+")
        if not id then return "" end
        local okO, objs = pcall(function() return game:GetObjects("rbxassetid://" .. id) end)
        if okO and type(objs) == "table" and objs[1] then
            local o = objs[1]
            local tex = nil
            if o:IsA("Decal") or o:IsA("Texture") then tex = o.Texture end
            pcall(function() o:Destroy() end)
            if tex and tex ~= "" then return tex end
            -- not an image asset (a model / mesh): show its store thumbnail instead
            return "rbxthumb://type=Asset&id=" .. id .. "&w=420&h=420"
        end
        return "rbxassetid://" .. id
    end
    local function set_bg(text, quiet)
        bg_text = text or ""
        if not quiet and saved.bg ~= bg_text then      -- only write the file when the background really changed
            saved.bg = bg_text
            save_cfg()
        end
        task.spawn(function()
            local img = resolve_image(bg_text)
            bgimg.Image = img
            if img == "" then bgimg.ImageTransparency = 1 else apply_bg_vis() end
        end)
    end

    local sBg = new_section(tTheme.right, "Background")
    local bgBox = sBg:AddTextBox({ Name = "Decal / image ID", Default = bg_text,
        Placeholder = "123456789  |  rbxassetid://...  |  file:name.png",
        Callback = function(text) set_bg(text) end })
    sBg:AddSlider({ Name = "Background visibility", Min = 5, Max = 100, Step = 5, Suffix = " %", Default = bg_vis,
        Callback = function(v) bg_vis = v apply_bg_vis() end,
        Commit = function() saved.bg_vis = bg_vis save_cfg() end })
    sBg:AddButton({ Name = "Clear background", Callback = function() bgBox.Text = "" set_bg("") end })
    local sBor = new_section(tTheme.right, "Border")
    sBor:AddDropdown({ Name = "Border style", Values = { "Neon", "Glowing", "Not glowing", "Off" }, Default = bmode,
        Callback = function(v)
            bmode = v
            saved.border_mode = v
            save_cfg()
            neon_apply()
        end })
    local function bc_save(key, c) saved[key] = { math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5) } end
    sBor:AddSwatches({ Name = "Border color 1", Colors = SWATCH, Default = bc1,
        Done = function() save_cfg() end,
        Callback = function(c, i)
            bc1 = c bc_save("bc1", c) neon_apply()
            if i and i > 0 then save_cfg() end
        end })
    sBor:AddSwatches({ Name = "Border color 2", Colors = SWATCH, Default = bc2,
        Done = function() save_cfg() end,
        Callback = function(c, i)
            bc2 = c bc_save("bc2", c) neon_apply()
            if i and i > 0 then save_cfg() end
        end })
    sBor:AddLabel("Neon: sharp stripes that turn. Glowing: a smooth glow that turns and breathes. Not glowing: one steady line in color 1. Off: no border.")
    sBg:AddLabel("Paste a Roblox image or decal ID and press Enter. Use file:name.png to load an image from your executor's workspace folder (needs getcustomasset support).")

    -- ================= SETTINGS =================
    local sAuto = new_section(tSet.left, "Auto save / load")
    sAuto:AddToggle({ Name = "Auto save", Default = SAVED.auto_save ~= false,
        Callback = function(v)
            SAVED.auto_save = v
            if v then SAVED.cfg = dump_settings() end
            save_cfg()
        end })
    sAuto:AddToggle({ Name = "Auto load on inject", Default = SAVED.auto_load ~= false,
        Callback = function(v) SAVED.auto_load = v save_cfg() end })
    sAuto:AddLabel("With both switched on, your last setup (sliders, switches, colors, keybinds and theme) comes back in every game and after every rejoin.")

    local sSize = new_section(tSet.left, "Interface")
    sSize:AddSlider({ Name = "UI size", Min = 50, Max = 130, Step = 5, Suffix = " %",
        Default = math.floor(uiScale.Scale * 100 + 0.5),
        Callback = function(v) uiScale.Scale = v / 100 end,
        Commit = function() saved.scale = uiScale.Scale save_cfg() end })

    local sCfg = new_section(tSet.right, "Saved configs")
    local cfg_status = sCfg:AddInfo("Click a config in the list to select it, then use Load, Save or Delete.")
    local cfgBox
    local selected_cfg = nil
    local picker = sCfg:AddPicker({ Height = 124, Empty = "No saved configs yet. Type a name below and press Save.",
        Callback = function(n)
            selected_cfg = n
            cfg_status.Set("Selected: " .. n)
        end })
    cfgBox = sCfg:AddTextBox({ Name = "New config name", Placeholder = "Type a name, or leave empty to overwrite the selected one" })
    local function cfg_names()
        local n = {}
        for k in pairs(SAVED.configs) do n[#n + 1] = k end
        table.sort(n, function(x, y) return x:lower() < y:lower() end)
        return n
    end
    local function typed_name()
        return ((cfgBox.Text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    local function refresh_cfg_list()
        if selected_cfg and SAVED.configs[selected_cfg] == nil then selected_cfg = nil end
        picker.Refresh(cfg_names(), selected_cfg)
    end
    refresh_cfg_list()
    sCfg:AddButton({ Name = "Save", Callback = function()
        local name = typed_name()
        if name == "" then name = selected_cfg or "" end
        if name == "" then cfg_status.Set("Type a name first, or select a config to overwrite.") return end
        SAVED.configs[name] = snapshot()
        selected_cfg = name
        cfgBox.Text = ""
        save_cfg()
        refresh_cfg_list()
        cfg_status.Set("Saved '" .. name .. "'.")
    end })
    sCfg:AddButton({ Name = "Load selected", Callback = function()
        local c = selected_cfg and SAVED.configs[selected_cfg]
        if not c then cfg_status.Set("Select a config in the list first.") return end
        apply_snapshot(c)
        task.spawn(rebuild_menu)
    end })
    sCfg:AddButton({ Name = "Delete selected", Risky = true, Callback = function()
        if not selected_cfg or SAVED.configs[selected_cfg] == nil then cfg_status.Set("Select a config in the list first.") return end
        local gone = selected_cfg
        SAVED.configs[gone] = nil
        selected_cfg = nil
        save_cfg()
        refresh_cfg_list()
        cfg_status.Set("Deleted '" .. gone .. "'.")
    end })

    local sShare = new_section(tSet.right, "Move to another device")
    sShare:AddLabel("Executor files stay on one computer. Copy your code here and import it on your other device.")
    local share_status = sShare:AddInfo("")
    sShare:AddButton({ Name = "Copy config code", Callback = function()
        local ok, js = pcall(function() return HttpService:JSONEncode(snapshot()) end)
        if not ok then share_status.Set("Could not build the code.") return end
        local clip = setclipboard or toclipboard
        if type(clip) == "function" and pcall(clip, js) then
            share_status.Set("Copied. Paste it into 'Import config code' on the other device.")
        else
            print("[DZ] config code:", js)
            share_status.Set("No clipboard support - the code was printed to the console (F9).")
        end
    end })
    sShare:AddTextBox({ Name = "Import config code", Placeholder = "paste code, press Enter",
        Callback = function(text)
            text = tostring(text or "")
            if text:gsub("%s", "") == "" then return end
            local ok, d = pcall(function() return HttpService:JSONDecode(text) end)
            if ok and type(d) == "table" and apply_snapshot(d) then
                share_status.Set("Imported. Rebuilding UI...")
                task.spawn(rebuild_menu)
            else
                share_status.Set("That code is not valid.")
            end
        end })

    -- finish
    apply_panels()
    local style_name = saved.style or "Black"
    if STYLES[style_name] and style_name ~= "Navy" then apply_style(style_name) end
    if bg_text ~= "" then set_bg(bg_text, true) end
    local ia = tonumber(saved.accent)
    if type(saved.accent_rgb) == "table" and #saved.accent_rgb == 3 then
        set_accent(Color3.fromRGB(saved.accent_rgb[1], saved.accent_rgb[2], saved.accent_rgb[3]))
    elseif ia and ACCENTS[ia] then set_accent(ACCENTS[ia]) end
    select_tab(tabs[1])
    tab_ready = true
    if start_visible then Window:SetVisible(true) end

    -- autosave: it only ever writes when something really changed.
    --   * right after loading it just remembers the current state (no write) when a saved config already exists
    --   * after that it compares a cheap signature once per second and stays quiet while nothing changes
    local function sig(v)
        if type(v) ~= "table" then return tostring(v) end
        local items = {}
        for k, x in pairs(v) do items[#items + 1] = { tostring(k), x } end
        table.sort(items, function(p, q) return p[1] < q[1] end)
        local out = {}
        for _, it in ipairs(items) do out[#out + 1] = it[1] .. "=" .. sig(it[2]) end
        return "{" .. table.concat(out, ",") .. "}"
    end
    local last_sig = nil
    task.spawn(function()
        while running and my_gen == menu_gen do
            if SAVED.auto_save ~= false then
                local ok, cur = pcall(function() return sig(dump_settings()) end)
                if ok then
                    if last_sig == nil then
                        last_sig = cur
                        if SAVED.cfg == nil then          -- first run ever: create the file once
                            SAVED.cfg = dump_settings()
                            save_cfg()
                        end
                    elseif cur ~= last_sig then
                        last_sig = cur
                        SAVED.cfg = dump_settings()
                        save_cfg()
                    end
                end
            end
            sleep_running(1)
        end
    end)
    return true
end

do
    local ok, err = pcall(build_menu, false)
    if ok then
        print("[DZ] SYMBIOTE " .. DZ_VERSION .. " loaded - UI is hidden, press " .. (ui_window and ui_window.HideKey.Name or "Insert") .. " to open it")
    else
        print("[DZ] menu build failed:", err)
    end
end

-- ==== loops ====

task.spawn(function()
    while running do
        pcall(resolve_team)
        sleep_running((TEAM.squad or TEAM.faction) and 15 or 4)
    end
end)

bind(RunService.RenderStepped:Connect(function()
    if not running then return end
    local camera = Workspace.CurrentCamera
    if not camera then return end

    -- menu stays visible while playing; hold the cursor key to free the mouse and click it
    if ui_window ~= nil and ui_window.Toggle == true and UserInputService:IsKeyDown(CONFIG.cursor_key) then
        UserInputService.MouseBehavior = Enum.MouseBehavior.Default
        UserInputService.MouseIconEnabled = true
    end

    local viewport = camera.ViewportSize
    fov_circle.Visible = CONFIG.aim.enabled and CONFIG.aim.show_fov
    if fov_circle.Visible then
        fov_circle.Position = UDim2.fromOffset(viewport.X * 0.5, viewport.Y * 0.5)
        fov_circle.Size = UDim2.fromOffset(CONFIG.aim.fov * 2, CONFIG.aim.fov * 2)
        fov_stroke.Color = fov_color_now()
    end

end))

bind(Players.PlayerRemoving:Connect(function()
    resolve_team()
end))

bind(Players.PlayerAdded:Connect(function()
    resolve_team()
end))

bind(UserInputService.InputBegan:Connect(function(input, game_processed)
    if not running then return end
    if ui_window and (ui_window.Binding or ui_window.Consumed == input) then return end
    if game_processed then return end
    local k = input.KeyCode
    if k == Enum.KeyCode.Unknown then return end
    if ui_window and k == ui_window.HideKey then
        ui_window:SetVisible(not ui_window.Toggle)
    elseif k == CONFIG.esp.key then
        CONFIG.esp.enabled = not CONFIG.esp.enabled
        if not CONFIG.esp.enabled then hide_outlines() end
        if ui_refs.esp then ui_refs.esp.Set(CONFIG.esp.enabled) end
        print("[DZ] ESP:", CONFIG.esp.enabled and "on" or "off")
    elseif k == CONFIG.aim.key then
        CONFIG.aim.enabled = not CONFIG.aim.enabled
        if ui_refs.aim then ui_refs.aim.Set(CONFIG.aim.enabled) end
        print("[DZ] AIM:", CONFIG.aim.enabled and "on" or "off")
    elseif k == R.key then
        R.Enabled = not R.Enabled
        if R.Enabled then pcall(recoilApply) else recoilRestore() end
        if ui_refs.recoil then ui_refs.recoil.Set(R.Enabled) end
        print("[DZ] recoil:", R.Enabled and "on" or "off")
    elseif k == CONFIG.unload_key then
        unload()
    end
end))

-- ==== export ====

local genv = (type(getgenv) == "function" and getgenv()) or _G
genv.DZ_METHODS = {
    config = CONFIG,
    unload = unload,
    team = TEAM,
    resolve_team = resolve_team,
    dump_team = dump_team,
    toggle_menu = function()
        if ui_window then ui_window:SetVisible(not ui_window.Toggle) end
    end,
}

pcall(resolve_team)

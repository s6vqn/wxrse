-- =============================================================
--  SYMBIOTE LOADER + SILENT AIM  (all-in-one, isang paste)
--  Intro → SYMBIOTE menu → SILENT tab auto-injected
-- =============================================================

if type(getgenv) ~= "function" or type(loadstring) ~= "function" then
	warn("[SYMBIOTE]: ur executor is missing getgenv/loadstring so SYMBIOTE cant run at all :(")
	return
end
if getgenv().SYMBIOTE_SELECTOR_LOADED then return end
getgenv().SYMBIOTE_SELECTOR_LOADED = true

local Players = game:GetService("Players")
if not game:IsLoaded() then game.Loaded:Wait() end
repeat task.wait() until Players.LocalPlayer
repeat task.wait() until game:GetService("Workspace").CurrentCamera

----------------------------------------------------------------
-- CONFIG
----------------------------------------------------------------
local CONFIG = {
	DisplayOrder = 2147483646,
	Target = {
		title = "SYMBIOTE",
		desc  = "soft aim, esp, recoil, silent aim",
		url   = "https://raw.githubusercontent.com/s6vqn/wxrse/main/script.lua",
	},
	MainImage = "rbxassetid://107415934558527",
	GlitchImages = {
		"rbxassetid://126903901230171",
		"rbxassetid://108334175828481",
		"rbxassetid://76083829320576",
		"rbxassetid://77937445438901",
	},
	HoverSound = "rbxassetid://9120299810",
	ClickSound = "rbxassetid://139246456147301",
	GlitchSounds = {
		"rbxassetid://131507757356742",
		"rbxassetid://140043289814504",
		"rbxassetid://129687541350237",
	},
	WallImageUrl  = "https://raw.githubusercontent.com/hm5650/HBSS_C/refs/heads/main/assets/imgs/occlusionwall.png",
	WallImagePath = "SYMBIOTE_Saves/assets/imgs/occlusionwall.png",
	Titles = {
		"SYMBIOTE.cc", "SYMB10TE.cc", "5YMBIOTE.cc", "S_MBIOTE",
		"SYMBIOTE :3", "SYMBIOTE >:D", "symbiote go brr",
		"the symbiote experience", "SYMBIOTE.lua",
	},
	LoaderSize = UDim2.new(0, 557, 0, 254),
}

-- ================================================================
--  SILENT AIM ADDON (source, i-lo-load pagkatapos ng SYMBIOTE)
-- ================================================================
local SILENT_ADDON = [==[
local Players   = game:GetService("Players")
local RunService= game:GetService("RunService")
local UIS       = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local LP        = Players.LocalPlayer
local camera    = Workspace.CurrentCamera

local SA = {
	Enabled = false, Activation = "Hold Right Click",
	Key = Enum.KeyCode.E, fovsize = 120, hitchance = 100,
	bodypart = "Head", wallcheck = true, teamcheck = true,
	includenpcs = true, showring = true, maxExpansion = math.huge,
	toggled = false, rightheld = false,
	orig = {}, applied = {}, sizes = {}, locked = {}, deaths = {},
}

local services = setmetatable({}, { __index = function(t, k)
	local s = game:GetService(k)
	if cloneref then pcall(function() s = cloneref(s) end) end
	rawset(t, k, s)
	return s
end })
local CoreGui = services.CoreGui

local function isTeammate(p)
	return p and p:IsA("Player") and LP.Team and p.Team and LP.Team == p.Team
end
local function charOf(t) return t:IsA("Player") and t.Character or t end
local function alive(t)
	local c = charOf(t)
	local h = c and c:FindFirstChildOfClass("Humanoid")
	return h and h.Health > 0
end
local function targets()
	local list = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= LP then table.insert(list, pl) end
	end
	if SA.includenpcs then
		for _, m in ipairs(Workspace:GetDescendants()) do
			if m:IsA("Model") and not Players:GetPlayerFromCharacter(m)
				and m:FindFirstChildOfClass("Humanoid")
				and (m:FindFirstChild("HumanoidRootPart") or m:FindFirstChild("Head")) then
				table.insert(list, m)
			end
		end
	end
	return list
end
local function shouldTarget(t)
	if t == LP or not alive(t) then return false end
	if t:IsA("Model") then return true end
	if SA.teamcheck and isTeammate(t) then return false end
	return true
end
local function wallOK(targetPos, src)
	if not SA.wallcheck then return true end
	local dir = targetPos - src
	if dir.Magnitude <= 0 then return true end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ig = {}
	if LP.Character then ig[#ig+1] = LP.Character end
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then ig[#ig+1] = p.Character end
	end
	params.FilterDescendantsInstances = ig
	local hit = Workspace:Raycast(src, dir.Unit * dir.Magnitude, params)
	return not hit or (hit.Position - src).Magnitude >= (dir.Magnitude - 2)
end
local function pickPart(char)
	local bp = SA.bodypart
	if bp == "Head" then return char:FindFirstChild("Head") end
	if bp == "Torso" then return char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso") end
	if bp == "HumanoidRootPart" then return char:FindFirstChild("HumanoidRootPart") end
	if bp == "Both" then
		local primary = (math.random(1, 100) <= 85) and "HumanoidRootPart" or "Head"
		return char:FindFirstChild(primary) or char:FindFirstChild(primary == "Head" and "HumanoidRootPart" or "Head")
	end
	return char:FindFirstChild("Head")
end
local function restore(t)
	local c = charOf(t)
	local o = SA.orig[t]
	if o and c then
		local part = c:FindFirstChild(o.partName) or c:FindFirstChild("Head")
		if part then
			pcall(function()
				part.Size = o.size
				part.Transparency = 1
				part.CanCollide = false
				part.Massless = false
			end)
		end
	end
	SA.orig[t] = nil; SA.applied[t] = nil; SA.sizes[t] = nil; SA.locked[t] = nil
end
local function restoreAll() for t in pairs(SA.applied) do restore(t) end end

RunService.Heartbeat:Connect(function()
	for t, targetSize in pairs(SA.sizes) do
		if t and t ~= LP and alive(t) then
			local c = charOf(t)
			local part = nil
			if SA.orig[t] then part = c:FindFirstChild(SA.orig[t].partName) end
			part = part or pickPart(c) or c:FindFirstChild("Head")
			if part then
				pcall(function()
					part.Size = targetSize
					part.Transparency = 1
					part.CanCollide = false
					part.Massless = (part.Name ~= "HumanoidRootPart")
				end)
			end
		else
			restore(t)
		end
	end
end)

local function aimActive()
	if not SA.Enabled then return false end
	if SA.Activation == "Always On" then return true end
	if SA.Activation == "Hold Right Click" then return SA.rightheld end
	return SA.toggled
end

local ringGui = Instance.new("ScreenGui")
ringGui.Name = "SYMBIOTE_SA_Ring"
ringGui.ResetOnSpawn = false
ringGui.IgnoreGuiInset = true
ringGui.DisplayOrder = 2147483645
local ringHolder = Instance.new("Frame")
ringHolder.AnchorPoint = Vector2.new(0.5, 0.5)
ringHolder.Position = UDim2.new(0.5, 0, 0.5, -28)
ringHolder.BackgroundTransparency = 1
ringHolder.Visible = false
Instance.new("UICorner", ringHolder).CornerRadius = UDim.new(1, 0)
local ringStroke = Instance.new("UIStroke")
ringStroke.Thickness = 1
ringStroke.LineJoinMode = Enum.LineJoinMode.Miter
ringStroke.Color = Color3.fromRGB(200, 200, 255)
ringStroke.Parent = ringHolder
local ringTag = Instance.new("TextLabel")
ringTag.BackgroundTransparency = 1
ringTag.Text = "[ SA ]"
ringTag.Font = Enum.Font.Code
ringTag.TextSize = 10
ringTag.TextColor3 = Color3.fromRGB(200, 200, 255)
ringTag.Size = UDim2.new(0, 40, 0, 14)
ringTag.Position = UDim2.new(0.5, -20, 1, 4)
ringTag.Parent = ringHolder
do
	local placed = false
	if type(gethui) == "function" then
		local ok, h = pcall(gethui)
		if ok and h then placed = pcall(function() ringGui.Parent = h end) end
	end
	if not placed then placed = pcall(function() ringGui.Parent = CoreGui end) end
	if not placed then ringGui.Parent = LP:WaitForChild("PlayerGui") end
	ringHolder.Parent = ringGui
end

RunService.RenderStepped:Connect(function()
	if not camera or not camera.Parent then
		camera = Workspace.CurrentCamera
		if not camera then return end
	end
	local active = aimActive()
	ringHolder.Visible = SA.showring and SA.Enabled
	if not active then
		ringStroke.Color = Color3.fromRGB(200, 200, 255)
		restoreAll()
		return
	end
	local vs = camera.ViewportSize
	local center = Vector2.new(vs.X/2, vs.Y/2)
	local radius = SA.fovsize
	ringHolder.Size = UDim2.new(0, radius*2, 0, radius*2)
	local camPos = camera.CFrame.Position
	local best, bestDist = nil, math.huge
	for _, t in ipairs(targets()) do
		if shouldTarget(t) then
			local c = charOf(t)
			local part = c and pickPart(c)
			if part then
				local sp, on = camera:WorldToViewportPoint(part.Position)
				if on and sp.Z > 0 then
					local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
					if d <= radius and wallOK(part.Position, camPos) then
						local wd = (camPos - part.Position).Magnitude
						if wd < bestDist then bestDist = wd best = { t = t, part = part, wd = wd, sd = d, sp = Vector2.new(sp.X, sp.Y) } end
					end
				end
			end
		end
	end
	ringStroke.Color = best and Color3.fromRGB(255, 255, 0) or Color3.fromRGB(200, 200, 255)
	ringTag.TextColor3 = ringStroke.Color
	for t in pairs(SA.applied) do
		if (not best) or t ~= best.t or not alive(t) then restore(t) end
	end
	if not best then return end

	local halfVFov = math.rad(camera.FieldOfView) / 2
	local alpha = (radius / (vs.Y/2)) * halfVFov
	local diameter = math.max(0.01, best.wd * math.tan(alpha) * 2)
	local chance = math.clamp(SA.hitchance, 0, 100)
	local use = (chance >= 100) or (chance > 0 and math.random(1,100) <= chance)
	if best.sd <= 1 then
		if not SA.locked[best.t] then
			SA.locked[best.t] = true
			if not SA.orig[best.t] then SA.orig[best.t] = { partName = best.part.Name, size = best.part.Size } end
			SA.sizes[best.t] = use and Vector3.new(diameter, diameter, diameter)
				or ((SA.orig[best.t] and SA.orig[best.t].size) or Vector3.new(0.05,0.05,0.05))
			SA.applied[best.t] = true
		else
			local prev = SA.sizes[best.t]
			if prev then diameter = prev.X end
			SA.sizes[best.t] = Vector3.new(diameter, diameter, diameter)
		end
	else
		local ok, pr = pcall(function()
			local r = camera.CFrame:VectorToWorldSpace(Vector3.new(1,0,0)).Unit
			local u = camera.CFrame:VectorToWorldSpace(Vector3.new(0,1,0)).Unit
			local half = diameter/2 local mx = 0
			for i = 0, 15 do
				local a = (i/16)*2*math.pi
				local p = best.part.Position + r*math.cos(a)*half + u*math.sin(a)*half
				local sp = camera:WorldToViewportPoint(p)
				if sp.Z > 0 then
					local d = (Vector2.new(sp.X, sp.Y) - best.sp).Magnitude
					if d > mx then mx = d end
				end
			end
			return mx > 0 and mx or nil
		end)
		if ok and pr then
			local scale = math.clamp(best.sd / pr, 1/SA.maxExpansion, SA.maxExpansion)
			diameter = math.max(0.01, diameter * scale)
		end
		if not SA.orig[best.t] then SA.orig[best.t] = { partName = best.part.Name, size = best.part.Size } end
		SA.sizes[best.t] = use and Vector3.new(diameter, diameter, diameter)
			or ((SA.orig[best.t] and SA.orig[best.t].size) or Vector3.new(0.05,0.05,0.05))
		SA.applied[best.t] = true
	end
end)

local function hookDeath(t)
	local c = charOf(t)
	local h = c and c:FindFirstChildOfClass("Humanoid")
	if h and not SA.deaths[t] then
		SA.deaths[t] = h.HealthChanged:Connect(function(v)
			if v <= 0 then restore(t) end
		end)
	end
end
Players.PlayerAdded:Connect(function(pl)
	pl.CharacterAdded:Connect(function() task.wait(0.3) hookDeath(pl) end)
	hookDeath(pl)
end)

UIS.InputBegan:Connect(function(input, gp)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then SA.rightheld = true end
	if gp then return end
	if input.KeyCode == SA.Key and SA.Activation == "Toggle Key (E)" then
		SA.toggled = not SA.toggled
	end
end)
UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then SA.rightheld = false end
end)

-- ============ UI: SILENT tab inject sa SYMBIOTE menu ============
local myConns = {}
local function cleanUI()
	for _, c in ipairs(myConns) do pcall(function() c:Disconnect() end) end
	myConns = {}
end
local function findMenu()
	local roots = {}
	if type(gethui) == "function" then
		local ok, h = pcall(gethui)
		if ok and h then roots[#roots+1] = h end
	end
	roots[#roots+1] = CoreGui
	pcall(function() roots[#roots+1] = LP.PlayerGui end)
	for _, r in ipairs(roots) do
		local g = r:FindFirstChild("UI_Menu")
		if g then return g end
	end
	return nil
end

local function inject()
	local menu = findMenu()
	if not menu then return false end
	local win = menu:FindFirstChild("Window")
	local content = win and win:FindFirstChild("Content")
	if not content then return false end
	local side, pages
	for _, f in ipairs(content:GetChildren()) do
		if f:IsA("Frame") then
			if f.Size == UDim2.new(0, 132, 1, -44) then side = f end
			if f.Position == UDim2.fromOffset(144, 82) then pages = f end
		end
	end
	if not side or not pages then return false end
	local refBtn
	for _, b in ipairs(side:GetChildren()) do
		if b:IsA("TextButton") then refBtn = refBtn or b end
	end
	local refSec
	for _, p in ipairs(pages:GetChildren()) do
		if p:IsA("Frame") then
			for _, col in ipairs(p:GetChildren()) do
				if col:IsA("ScrollingFrame") then
					for _, sec in ipairs(col:GetChildren()) do
						if sec:IsA("Frame") and sec:FindFirstChildOfClass("UIStroke") then
							refSec = refSec or sec
						end
					end
				end
			end
		end
	end
	local elemCol  = refBtn and refBtn.BackgroundColor3 or Color3.fromRGB(26,26,32)
	local textCol  = refBtn and refBtn.TextColor3 or Color3.new(1,1,1)
	local mutedCol = Color3.fromRGB(138,138,152)
	local panelCol = refSec and refSec.BackgroundColor3 or Color3.fromRGB(13,13,16)
	local secStroke= refSec and refSec:FindFirstChildOfClass("UIStroke").Color or Color3.fromRGB(44,44,54)
	local accent = Color3.fromRGB(255,255,255)
	if refSec then
		for _, l in ipairs(refSec:GetChildren()) do
			if l:IsA("TextLabel") and l.TextSize <= 13 and l.Font == Enum.Font.GothamBold then
				accent = l.TextColor3 break
			end
		end
	end

	local tab = Instance.new("TextButton")
	tab.Text = " > SILENT"
	tab.Font = refBtn.Font
	tab.TextSize = refBtn.TextSize
	tab.TextXAlignment = Enum.TextXAlignment.Left
	tab.BackgroundTransparency = 1
	tab.TextColor3 = mutedCol
	tab.Size = UDim2.new(1, 0, 0, 31)
	tab.AutoButtonColor = false
	tab.Parent = side
	pcall(function() Instance.new("UICorner", tab).CornerRadius = UDim.new(0, 7) end)

	local page = Instance.new("Frame")
	page.Size = UDim2.fromScale(1, 1)
	page.BackgroundTransparency = 1
	page.Visible = false
	page.Parent = pages

	local col = Instance.new("ScrollingFrame")
	col.BackgroundTransparency = 1
	col.BorderSizePixel = 0
	col.Size = UDim2.new(0.5, -5, 1, 0)
	col.ScrollBarThickness = 4
	col.CanvasSize = UDim2.new()
	col.AutomaticCanvasSize = Enum.AutomaticSize.Y
	col.Parent = page
	Instance.new("UIListLayout", col).Padding = UDim.new(0, 10)
	local pad = Instance.new("UIPadding", col)
	pad.PaddingRight = UDim.new(0, 6) pad.PaddingBottom = UDim.new(0, 6)

	local sec = Instance.new("Frame")
	sec.Size = UDim2.new(1, 0, 0, 0)
	sec.AutomaticSize = Enum.AutomaticSize.Y
	sec.BackgroundColor3 = panelCol
	sec.BackgroundTransparency = refSec and refSec.BackgroundTransparency or 0.25
	sec.BorderSizePixel = 0
	sec.Parent = col
	Instance.new("UICorner", sec).CornerRadius = UDim.new(0, 9)
	local sst = Instance.new("UIStroke", sec)
	sst.Color = secStroke sst.Transparency = 0.2
	Instance.new("UIListLayout", sec).Padding = UDim.new(0, 7)
	local sp = Instance.new("UIPadding", sec)
	sp.PaddingTop = UDim.new(0,10) sp.PaddingBottom = UDim.new(0,11)
	sp.PaddingLeft = UDim.new(0,12) sp.PaddingRight = UDim.new(0,12)

	local head = Instance.new("TextLabel")
	head.BackgroundTransparency = 1
	head.Text = "> SILENT AIM"
	head.Font = Enum.Font.Code
	head.TextSize = 12
	head.TextColor3 = accent
	head.TextXAlignment = Enum.TextXAlignment.Left
	head.Size = UDim2.new(1, 0, 0, 18)
	head.Parent = sec

	local z = 0
	local function row(h)
		z = z + 1
		local r = Instance.new("Frame")
		r.Size = UDim2.new(1, 0, 0, h)
		r.BackgroundTransparency = 1
		r.LayoutOrder = z
		r.Parent = sec
		return r
	end
	local function tlabel(parent, text, props)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Text = text
		l.Font = Enum.Font.Code
		l.TextSize = 12
		l.TextColor3 = textCol
		l.TextXAlignment = Enum.TextXAlignment.Left
		for k, v in pairs(props or {}) do l[k] = v end
		l.Parent = parent
		return l
	end
	local function addToggle(name, get, set)
		local r = row(26)
		tlabel(r, name, { Size = UDim2.new(1, -70, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(0, 64, 0, 20)
		b.AnchorPoint = Vector2.new(1, 0.5)
		b.Position = UDim2.new(1, 0, 0.5, 0)
		b.BackgroundColor3 = elemCol
		b.Font = Enum.Font.Code
		b.TextSize = 11
		b.TextColor3 = textCol
		b.AutoButtonColor = false
		b.Parent = r
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 3)
		local st = Instance.new("UIStroke", b)
		st.Color = secStroke st.Transparency = 0.2
		local function paint()
			local on = get()
			b.Text = on and "[ ON ]" or "[ OFF ]"
			b.TextColor3 = on and accent or mutedCol
			st.Color = on and accent or secStroke
		end
		paint()
		b.MouseButton1Click:Connect(function() set(not get()) paint() end)
	end
	local function addCycler(name, values, getIdx, setIdx)
		local r = row(26)
		tlabel(r, name, { Size = UDim2.new(0.45, 0, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(0.55, 0, 0, 22)
		b.AnchorPoint = Vector2.new(1, 0.5)
		b.Position = UDim2.new(1, 0, 0.5, 0)
		b.BackgroundColor3 = elemCol
		b.Font = Enum.Font.Code
		b.TextSize = 11
		b.TextColor3 = textCol
		b.AutoButtonColor = false
		b.Parent = r
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 3)
		local st = Instance.new("UIStroke", b)
		st.Color = secStroke st.Transparency = 0.2
		local function paint() b.Text = "< " .. tostring(values[getIdx()]) .. " >" end
		paint()
		b.MouseButton1Click:Connect(function()
			setIdx(getIdx() % #values + 1)
			paint()
		end)
	end
	local function addStepper(name, min, max, step, get, set)
		local r = row(30)
		tlabel(r, name, { Size = UDim2.new(0.5, 0, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
		local val = tlabel(r, tostring(get()), {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.72, 0, 0.5, 0),
			Size = UDim2.new(0, 50, 1, 0), TextXAlignment = Enum.TextXAlignment.Center,
			Font = Enum.Font.Code, TextColor3 = accent,
		})
		local function mkBtn(txt, pos)
			local b = Instance.new("TextButton")
			b.Size = UDim2.new(0, 26, 0, 22)
			b.Position = pos
			b.BackgroundColor3 = elemCol
			b.Text = txt
			b.Font = Enum.Font.Code
			b.TextSize = 13
			b.TextColor3 = textCol
			b.AutoButtonColor = false
			b.Parent = r
			Instance.new("UICorner", b).CornerRadius = UDim.new(0, 3)
			local s = Instance.new("UIStroke", b) s.Color = secStroke s.Transparency = 0.2
			return b
		end
		local minus = mkBtn("-", UDim2.new(0, 0, 0.5, -11))
		local plus  = mkBtn("+", UDim2.new(1, -26, 0.5, -11))
		minus.MouseButton1Click:Connect(function()
			set(math.clamp(get() - step, min, max)) val.Text = tostring(get())
		end)
		plus.MouseButton1Click:Connect(function()
			set(math.clamp(get() + step, min, max)) val.Text = tostring(get())
		end)
	end

	addToggle("Silent Aim", function() return SA.Enabled end, function(v)
		SA.Enabled = v
		if not v then restoreAll() end
	end)
	addCycler("Activation", { "Always On", "Hold Right Click", "Toggle Key (E)" },
		function()
			for i, v in ipairs({ "Always On", "Hold Right Click", "Toggle Key (E)" }) do
				if v == SA.Activation then return i end
			end
			return 2
		end,
		function(i) SA.Activation = ({ "Always On", "Hold Right Click", "Toggle Key (E)" })[i] end)
	addCycler("Hit Part", { "Head", "Torso", "HumanoidRootPart", "Both" },
		function()
			for i, v in ipairs({ "Head", "Torso", "HumanoidRootPart", "Both" }) do
				if v == SA.bodypart then return i end
			end
			return 1
		end,
		function(i)
			restoreAll()
			SA.bodypart = ({ "Head", "Torso", "HumanoidRootPart", "Both" })[i]
		end)
	addStepper("FOV Size", 20, 500, 10, function() return SA.fovsize end, function(v) SA.fovsize = v end)
	addStepper("Hit Chance %", 0, 100, 5, function() return SA.hitchance end, function(v) SA.hitchance = v end)
	addToggle("Wall Check", function() return SA.wallcheck end, function(v) SA.wallcheck = v end)
	addToggle("Team Check", function() return SA.teamcheck end, function(v) SA.teamcheck = v end)
	addToggle("Include NPCs", function() return SA.includenpcs end, function(v) SA.includenpcs = v end)
	addToggle("Show FOV Ring", function() return SA.showring end, function(v) SA.showring = v end)
	tlabel(sec, "Targeting: FOV only. Yellow ring = may lock. Hitbox expansion style.", {
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		TextColor3 = mutedCol, TextWrapped = true,
	})

	local function selectMine()
		for _, b in ipairs(side:GetChildren()) do
			if b:IsA("TextButton") and b ~= tab then b.BackgroundTransparency = 1 end
		end
		tab.BackgroundTransparency = 0.1
		tab.TextColor3 = textCol
		for _, p in ipairs(pages:GetChildren()) do
			if p:IsA("Frame") and p ~= page then p.Visible = false end
		end
		page.Visible = true
	end
	local function deselectMine()
		tab.BackgroundTransparency = 1
		tab.TextColor3 = mutedCol
		page.Visible = false
	end
	tab.MouseButton1Click:Connect(selectMine)
	for _, b in ipairs(side:GetChildren()) do
		if b:IsA("TextButton") and b ~= tab then
			table.insert(myConns, b.MouseButton1Click:Connect(deselectMine))
		end
	end
	return true
end

task.spawn(function()
	while true do
		local menu = findMenu()
		local win = menu and menu:FindFirstChild("Window")
		local injected = win and win:FindFirstChild("SAInjected")
		if menu and win and not injected then
			local flag = Instance.new("BoolValue")
			flag.Name = "SAInjected"
			flag.Parent = win
			task.spawn(function()
				task.wait(0.2)
				if not inject() then flag:Destroy() end
			end)
		end
		task.wait(2)
	end
end)

task.spawn(function()
	local genv = (type(getgenv) == "function" and getgenv()) or _G
	while not genv.DZ_METHODS do task.wait(0.5) end
	local origUnload = genv.DZ_METHODS.unload
	genv.DZ_METHODS.unload = function()
		pcall(function()
			SA.Enabled = false
			restoreAll()
			for _, c in pairs(SA.deaths) do pcall(function() c:Disconnect() end) end
			pcall(function() ringGui:Destroy() end)
			cleanUI()
		end)
		if origUnload then pcall(origUnload) end
	end
	genv.DZ_METHODS.silent_aim = SA
end)

print("[SYMBIOTE] Silent aim ready - SILENT tab injected sa menu")
]==]

----------------------------------------------------------------
-- helpers
----------------------------------------------------------------
local rng = math.random
local services = setmetatable({}, {
	__index = function(t, name)
		local svc = game:GetService(name)
		if cloneref then
			local ok, ref = pcall(cloneref, svc)
			if ok and ref then svc = ref end
		end
		rawset(t, name, svc)
		return svc
	end,
})
local TweenService    = services.TweenService
local CoreGui         = services.CoreGui
local Lighting        = services.Lighting
local TextService     = services.TextService
local RunService      = services.RunService
local ContentProvider = services.ContentProvider

local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)

local function playOnce(id, vol, parent)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = vol or 0.2
	s.Parent = parent
	s:Play()
	task.delay(3, function() s:Destroy() end)
end

----------------------------------------------------------------
-- base gui
----------------------------------------------------------------
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "SYMBIOTE_Selector"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder = CONFIG.DisplayOrder
pcall(function() ScreenGui.ScreenInsets = Enum.ScreenInsets.None end)
pcall(function() ScreenGui.ClipToDeviceSafeArea = false end)
pcall(function() ScreenGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None end)

local blur = Instance.new("BlurEffect")
blur.Size = 0
blur.Parent = Lighting

local bg = Instance.new("Frame")
bg.Size = UDim2.fromScale(1, 1)
bg.BackgroundColor3 = BLACK
bg.BorderSizePixel = 0
bg.ZIndex = 0
bg.Parent = ScreenGui

local glitchFrame = Instance.new("Frame")
glitchFrame.Size = UDim2.fromScale(1, 1)
glitchFrame.BackgroundColor3 = BLACK
glitchFrame.BackgroundTransparency = 1
glitchFrame.ZIndex = 100
glitchFrame.Parent = ScreenGui

local mainImg = Instance.new("ImageLabel")
mainImg.AnchorPoint = Vector2.new(0.5, 0.5)
mainImg.Position = UDim2.fromScale(0.5, 0.5)
mainImg.Size = UDim2.new(0, 370, 0, 320)
mainImg.Image = CONFIG.MainImage
mainImg.ScaleType = Enum.ScaleType.Fit
mainImg.BackgroundTransparency = 1
mainImg.ImageTransparency = 1
mainImg.BorderSizePixel = 0
mainImg.ZIndex = 1
mainImg.Parent = ScreenGui

-- isang selector lang (a second copy would grab the camera mid-turn and leave it stuck)
do
	local shared = getgenv()
	if shared.SYMBIOTE_Selector and shared.SYMBIOTE_Selector.Parent then
		ScreenGui:Destroy()
		blur:Destroy()
		return
	end
	shared.SYMBIOTE_Selector = ScreenGui
	ScreenGui.Parent = CoreGui
end

----------------------------------------------------------------
-- glitch core
----------------------------------------------------------------
local originalPos = mainImg.Position
local morphing = false

local function glitch(offset)
	if morphing then return end
	if offset and offset > 0 then
		mainImg.Position = UDim2.new(
			0.5, (rng(0, 1) == 0 and -offset or offset),
			0.5, (rng(0, 1) == 0 and -offset or offset)
		)
		mainImg.Image = CONFIG.GlitchImages[rng(1, #CONFIG.GlitchImages)]
	else
		mainImg.Position = originalPos
		mainImg.Image = CONFIG.MainImage
	end
end

local glitchPool, hoverPool = {}, {}
for i, id in ipairs(CONFIG.GlitchSounds) do
	local s1 = Instance.new("Sound"); s1.SoundId = id; s1.Volume = 0.12; s1.Parent = ScreenGui
	local s2 = Instance.new("Sound"); s2.SoundId = id; s2.Volume = 0.04; s2.Parent = ScreenGui
	glitchPool[i], hoverPool[i] = s1, s2
end
local function playGlitch()
	glitchPool[rng(1, #glitchPool)]:Play()
end
local hoverIndex = 0
local function playHoverGlitch()
	hoverIndex = hoverIndex % #hoverPool + 1
	hoverPool[hoverIndex]:Stop()
	hoverPool[hoverIndex]:Play()
end

----------------------------------------------------------------
-- labels / buttons
----------------------------------------------------------------
local function makeLabel(name, pos, size, text, align, parent)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.TextColor3 = WHITE
	l.TextSize = 12
	l.Font = Enum.Font.Code
	l.TextXAlignment = align or Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Top
	l.Text = text
	l.TextTransparency = 1
	l.Size = UDim2.new(0, size.X, 0, size.Y)
	l.Position = UDim2.new(0, pos.X, 0, pos.Y)
	l.ZIndex = 2
	l.Parent = parent
	return l
end

local titleLabel = makeLabel("Title", Vector2.new(120, 26), Vector2.new(200, 16), CONFIG.Target.title .. ".cc", Enum.TextXAlignment.Right, mainImg)
titleLabel.TextSize = 14
local subtitleLabel = makeLabel("Subtitle", Vector2.new(80, 44), Vector2.new(240, 14), CONFIG.Target.desc, Enum.TextXAlignment.Right, mainImg)
subtitleLabel.TextSize = 10
subtitleLabel.TextColor3 = Color3.fromRGB(180, 180, 180)

local closeBtn = Instance.new("TextButton")
closeBtn.Text = "X"
closeBtn.Font = Enum.Font.Code
closeBtn.TextSize = 15
closeBtn.TextColor3 = WHITE
closeBtn.BackgroundTransparency = 1
closeBtn.Size = UDim2.new(0, 43, 0, 25)
closeBtn.Position = UDim2.new(0, 315, 0, 15)
closeBtn.TextXAlignment = Enum.TextXAlignment.Center
closeBtn.TextYAlignment = Enum.TextYAlignment.Center
closeBtn.TextTransparency = 1
closeBtn.BorderSizePixel = 0
closeBtn.ZIndex = 5
closeBtn.Parent = mainImg
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 10)
local closeGradient = Instance.new("UIGradient")
closeGradient.Color = ColorSequence.new(WHITE, BLACK)
closeGradient.Rotation = 180
closeGradient.Parent = closeBtn

local startBtn = Instance.new("TextButton")
startBtn.Text = ""
startBtn.AutoButtonColor = false
startBtn.BackgroundTransparency = 1
startBtn.Size = UDim2.new(0, 200, 0, 40)
startBtn.Position = UDim2.new(0, 12, 0, 120)
startBtn.ZIndex = 3
startBtn.Parent = mainImg

local lStart1 = Instance.new("TextLabel")
lStart1.BackgroundTransparency = 1
lStart1.Text = "> " .. CONFIG.Target.title
lStart1.TextColor3 = WHITE
lStart1.TextSize = 12
lStart1.Font = Enum.Font.Code
lStart1.TextXAlignment = Enum.TextXAlignment.Left
lStart1.Size = UDim2.new(1, 0, 0, 14)
lStart1.TextTransparency = 1
lStart1.ZIndex = 4
lStart1.Parent = startBtn

local lStart2 = Instance.new("TextLabel")
lStart2.BackgroundTransparency = 1
lStart2.Text = "  " .. CONFIG.Target.desc
lStart2.TextColor3 = Color3.fromRGB(140, 140, 140)
lStart2.TextSize = 10
lStart2.Font = Enum.Font.Code
lStart2.TextXAlignment = Enum.TextXAlignment.Left
lStart2.TextYAlignment = Enum.TextYAlignment.Top
lStart2.Size = UDim2.new(1, 0, 0, 24)
lStart2.Position = UDim2.new(0, 0, 0, 16)
lStart2.TextWrapped = true
lStart2.TextTransparency = 1
lStart2.ZIndex = 4
lStart2.Parent = startBtn

----------------------------------------------------------------
-- hover wiring
----------------------------------------------------------------
local function onHover(hovered)
	TweenService:Create(lStart1, TweenInfo.new(0.15), {
		TextColor3 = hovered and Color3.fromRGB(120, 255, 120) or WHITE
	}):Play()
	TweenService:Create(lStart2, TweenInfo.new(0.15), {
		TextColor3 = hovered and Color3.fromRGB(180, 255, 180) or Color3.fromRGB(140, 140, 140)
	}):Play()
end
startBtn.MouseEnter:Connect(function()
	onHover(true)
	playOnce(CONFIG.HoverSound, 0.15, ScreenGui)
	playHoverGlitch()
	glitch(rng(2, 6))
	task.delay(0.1, function() glitch(0) end)
end)
startBtn.MouseLeave:Connect(function() onHover(false) end)

closeBtn.MouseEnter:Connect(function()
	playOnce(CONFIG.HoverSound, 0.15, ScreenGui)
	playHoverGlitch()
	glitch(rng(2, 6))
	task.delay(0.1, function() glitch(0) end)
	TweenService:Create(closeBtn, TweenInfo.new(0.15), { BackgroundTransparency = 0.7 }):Play()
end)
closeBtn.MouseLeave:Connect(function()
	TweenService:Create(closeBtn, TweenInfo.new(0.15), { BackgroundTransparency = 1 }):Play()
end)

----------------------------------------------------------------
-- background loops
----------------------------------------------------------------
task.spawn(function()
	local last = 0
	while ScreenGui.Parent do
		if tick() - last > rng(4, 9) then
			local t = TweenService:Create(titleLabel, TweenInfo.new(0.3), { TextTransparency = 1 })
			t:Play()
			t.Completed:Wait()
			titleLabel.Text = CONFIG.Titles[rng(1, #CONFIG.Titles)]
			TweenService:Create(titleLabel, TweenInfo.new(0.3), { TextTransparency = 0 }):Play()
			last = tick()
		end
		task.wait(0.5)
	end
end)

task.spawn(function()
	while ScreenGui.Parent do
		if rng() < 0.55 then
			glitch(rng(2, 8))
			playGlitch()
			task.wait(rng(1, 4) / 10)
			glitch(0)
		end
		task.wait(1.5)
	end
end)

----------------------------------------------------------------
-- intro: camera turns around (or noclips into the backrooms)
----------------------------------------------------------------
local wallId
task.spawn(function()
	pcall(function()
		local gca = getcustomasset or getsynasset
		if not (gca and writefile and isfile and isfolder and makefolder) then return end
		for _, d in ipairs({ "SYMBIOTE_Saves", "SYMBIOTE_Saves/assets", "SYMBIOTE_Saves/assets/imgs" }) do
			if not isfolder(d) then makefolder(d) end
		end
		if not isfile(CONFIG.WallImagePath) then
			local body = game:HttpGet(CONFIG.WallImageUrl)
			if body:sub(1, 4) ~= "\137PNG" then return end
			writefile(CONFIG.WallImagePath, body)
		end
		wallId = gca(CONFIG.WallImagePath)
	end)
end)

local function makeEdge(parent, rightSide)
	local edge
	if wallId then
		local img = Instance.new("ImageLabel")
		img.Image = wallId
		img.ImageRectSize = Vector2.new(512, 1024)
		img.ImageRectOffset = Vector2.new(rightSide and 512 or 0, 0)
		img.BackgroundTransparency = 1
		pcall(function() ContentProvider:PreloadAsync({ img }) end)
		edge = img
	else
		local f = Instance.new("Frame")
		f.BackgroundColor3 = BLACK
		local g = Instance.new("UIGradient")
		g.Transparency = NumberSequence.new(rightSide and 0 or 1, rightSide and 1 or 0)
		g.Parent = f
		edge = f
	end
	edge.BorderSizePixel = 0
	edge.AnchorPoint = Vector2.new(0.5, 0.5)
	edge.ZIndex = 200
	edge.Parent = parent
	return edge
end

local function block(parent, color, z)
	local f = Instance.new("Frame")
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.ZIndex = z
	f.Parent = parent
	return f
end

local function animate(length, step)
	local t = 0
	while t < length do
		t = t + math.min(RunService.RenderStepped:Wait(), 1 / 20)
		step(math.min(t / length, 1))
	end
end
local function ease(a)
	return a < 0.5 and 4 * a * a * a or 1 - (-2 * a + 2) ^ 3 / 2
end

local function intro()
	bg.BackgroundTransparency = 1
	blur.Size = 0
	mainImg.Visible = false

	local t0 = os.clock()
	while not wallId and os.clock() - t0 < 2.5 do task.wait() end

	-- getgenv().SYMBIOTE_TransitionTest = "backrooms" | "turn"
	local test = getgenv().SYMBIOTE_TransitionTest
	local backrooms = test == "backrooms" or (test ~= "turn" and math.random() < 0.25)

	local screen = ScreenGui.AbsoluteSize
	local W, H = screen.X, screen.Y
	local stage = Instance.new("Frame")
	stage.BackgroundTransparency = 1
	stage.Size = UDim2.fromScale(1, 1)
	stage.ZIndex = 200
	stage.Parent = ScreenGui

	local cam = services.Workspace.CurrentCamera
	local oldType, start = nil, nil
	local pose
	local bindName = tostring(rng(1e8, 9e8))
	if cam then
		oldType, start = cam.CameraType, cam.CFrame
		cam.CameraType = Enum.CameraType.Scriptable
		pose = start
		RunService:BindToRenderStep(bindName, Enum.RenderPriority.Camera.Value + 10, function()
			cam.CFrame = pose
		end)
	end
	local function restore()
		if not start then return end
		RunService:UnbindFromRenderStep(bindName)
		cam.CFrame = start
		cam.CameraType = oldType
		start = nil
	end
	local function turned(yaw)
		return CFrame.new(start.Position) * CFrame.Angles(0, yaw, 0) * (start - start.Position)
	end

	local ok, err = pcall(function()
		if not backrooms then
			local thick, body = H / 2, W + 160
			local bar = Instance.new("Frame")
			bar.BackgroundTransparency = 1
			bar.Size = UDim2.fromOffset(body, H + 160)
			bar.ZIndex = 200
			bar.Parent = stage
			local solid = block(bar, BLACK, 200)
			solid.Size = UDim2.fromScale(1, 1)
			for side = 1, 2 do
				local edge = makeEdge(bar, side == 2)
				edge.Size = UDim2.fromOffset(thick, H + 160)
				edge.Position = UDim2.new(side == 1 and 0 or 1, side == 1 and -thick / 2 + 1 or thick / 2 - 1, 0.5, 0)
			end
			local from, mid, to = W + thick, -80, -body - thick
			bar.Position = UDim2.fromOffset(from, -80)
			playGlitch()
			animate(0.9, function(a)
				local e = ease(a)
				if start then pose = turned(math.pi * e) end
				bar.Position = UDim2.fromOffset(from + (mid - from) * e, -80)
				blur.Size = 16 * math.sin(a * math.pi)
			end)
			bg.BackgroundTransparency = 0
			restore()
			mainImg.Visible = true
			mainImg.ImageTransparency = 0
			animate(0.7, function(a)
				bar.Position = UDim2.fromOffset(mid + (to - mid) * ease(a), -80)
			end)
		else
			local floorY, floorColor = nil, Color3.fromRGB(115, 105, 0)
			if start then
				local params = RaycastParams.new()
				params.FilterType = Enum.RaycastFilterType.Exclude
				local me = Players.LocalPlayer.Character
				params.FilterDescendantsInstances = me and { me } or {}
				local hit = services.Workspace:Raycast(start.Position, Vector3.new(0, -500, 0), params)
				if hit then
					floorY = hit.Position.Y
					local c = hit.Instance:IsA("Terrain") and hit.Instance:GetMaterialColor(hit.Material) or hit.Instance.Color
					floorColor = Color3.new(c.R * 0.75, c.G * 0.75, c.B * 0.75)
				end
				floorY = floorY or start.Position.Y - 8
			end

			local band = H * 0.45
			local ground = Instance.new("Frame")
			ground.BackgroundTransparency = 1
			ground.Size = UDim2.fromOffset(W + 160, H * 3)
			ground.Position = UDim2.fromOffset(-80, H + 100)
			ground.ZIndex = 200
			ground.Parent = stage

			local lip = block(ground, BLACK, 200)
			lip.Size = UDim2.new(1, 0, 0, H * 0.07)
			lip.Position = UDim2.fromOffset(0, -H * 0.07)
			local shade = Instance.new("UIGradient")
			shade.Rotation = 90
			shade.Transparency = NumberSequence.new(1, 0.85)
			shade.Parent = lip

			local cut = block(ground, floorColor, 200)
			cut.Size = UDim2.new(1, 0, 0, band)

			local dark = makeEdge(ground, false)
			dark.Rotation = 90
			dark.ZIndex = 201
			dark.Size = UDim2.fromOffset(band, W + 160)
			dark.Position = UDim2.new(0.5, 0, 0, band / 2)

			local below = block(ground, BLACK, 202)
			below.Size = UDim2.new(1, 0, 0, H * 2.5)
			below.Position = UDim2.fromOffset(0, band - 1)

			playGlitch()
			animate(0.7, function(a)
				if not start then return end
				local k = 0.04 + 0.3 * a
				pose = start * CFrame.new((math.random() - 0.5) * k, (math.random() - 0.5) * k, 0)
					* CFrame.Angles(0, 0, (math.random() - 0.5) * k * 0.15)
			end)
			playGlitch()
			local flat, level
			if start then
				flat = Vector3.new(start.LookVector.X, 0, start.LookVector.Z)
				flat = flat.Magnitude > 0.05 and flat.Unit or Vector3.new(0, 0, -1)
				level = CFrame.lookAt(start.Position, start.Position + flat).Rotation
			end
			animate(2.4, function(a)
				if start then
					local f = math.min(a / 0.55, 1)
					local y = start.Position.Y + (floorY + 0.35 - start.Position.Y) * f * f
					pose = CFrame.new(start.Position.X, y, start.Position.Z)
						* start.Rotation:Lerp(level, math.min(a * 3, 1))
				end
				local p = math.clamp((a - 0.38) / 0.62, 0, 1)
				p = p * p * (3 - 2 * p)
				ground.Position = UDim2.fromOffset(-80, (H + 100) - p * (H + 100 + band + 100))
			end)
			bg.BackgroundTransparency = 0
			restore()
			task.wait(0.8)
		end
	end)
	restore()
	bg.BackgroundTransparency = 0
	stage:Destroy()
	mainImg.Visible = true
	if not ok then warn("[SYMBIOTE] intro transition failed: " .. tostring(err)) end
end

----------------------------------------------------------------
-- reveal
----------------------------------------------------------------
local function reveal()
	intro()
	blur.Size = 24
	glitchFrame.BackgroundTransparency = mainImg.ImageTransparency == 0 and 1 or 0
	task.wait(0.05)
	for _ = 1, 6 do
		glitch(rng(4, 12))
		playGlitch()
		task.wait(0.05)
		glitch(0)
		task.wait(0.03)
	end
	TweenService:Create(glitchFrame, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
	task.wait(0.2)
	TweenService:Create(mainImg, TweenInfo.new(0.4), { ImageTransparency = 0 }):Play()
	task.wait(0.1)
	TweenService:Create(titleLabel, TweenInfo.new(0.4), { TextTransparency = 0 }):Play()
	TweenService:Create(subtitleLabel, TweenInfo.new(0.4), { TextTransparency = 0 }):Play()
	TweenService:Create(closeBtn, TweenInfo.new(0.4), { TextTransparency = 0 }):Play()
	TweenService:Create(lStart1, TweenInfo.new(0.4), { TextTransparency = 0 }):Play()
	TweenService:Create(lStart2, TweenInfo.new(0.4), { TextTransparency = 0 }):Play()
end

----------------------------------------------------------------
-- morph-to-loader + launch SYMBIOTE + silent aim
----------------------------------------------------------------
local function morphToLoader()
	morphing = true
	mainImg.Position = originalPos
	local fade = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, v in ipairs(mainImg:GetDescendants()) do
		if v:IsA("TextLabel") or v:IsA("TextButton") then
			TweenService:Create(v, fade, { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
		elseif v:IsA("ImageLabel") then
			TweenService:Create(v, fade, { ImageTransparency = 1 }):Play()
		end
	end
	mainImg.BackgroundColor3 = BLACK
	local stroke = Instance.new("UIStroke")
	stroke.Color = WHITE
	stroke.Thickness = 2
	stroke.LineJoinMode = Enum.LineJoinMode.Miter
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Transparency = 1
	stroke.Parent = mainImg
	TweenService:Create(mainImg, fade, { ImageTransparency = 1, BackgroundTransparency = 0 }):Play()
	TweenService:Create(stroke, fade, { Transparency = 0 }):Play()
	TweenService:Create(blur, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = 0 }):Play()
	task.wait(0.28)
	for _, v in ipairs(mainImg:GetDescendants()) do
		if v:IsA("GuiObject") then v.Visible = false end
	end
	local grow = TweenService:Create(mainImg, TweenInfo.new(0.6, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut), {
		Size = CONFIG.LoaderSize,
		Position = originalPos,
	})
	grow:Play()
	grow.Completed:Wait()
end

local busy = false
startBtn.MouseButton1Click:Connect(function()
	if busy then return end
	busy = true
	playOnce(CONFIG.ClickSound, 0.3, ScreenGui)

	-- download habang nagmo-morph
	local src, srcErr
	task.spawn(function()
		local ok, res = pcall(function() return game:HttpGet(CONFIG.Target.url) end)
		if ok then src = res else srcErr = res end
	end)
	morphToLoader()
	while not src and not srcErr do task.wait() end
	if srcErr then
		warn("[SYMBIOTE] download failed: " .. tostring(srcErr))
		ScreenGui:Destroy()
		blur:Destroy()
		return
	end

	-- (1) i-execute ang buong SYMBIOTE (soft aim, ESP, recoil, menu, lahat)
	loadstring(src)()
	-- (2) tapos i-execute ang silent aim add-on (mag-i-inject ng SILENT tab sa menu)
	task.delay(1, function()
		local ok, err = pcall(function() loadstring(SILENT_ADDON)() end)
		if not ok then warn("[SYMBIOTE] silent aim failed: " .. tostring(err)) end
	end)

	-- handoff: hintayin ang SYMBIOTE overlay/menu, tapos mag-clean up
	local handed = false
	local conn
	conn = CoreGui.ChildAdded:Connect(function(c)
		if c:IsA("ScreenGui") and c ~= ScreenGui and (c.Name == "UI_Menu" or c.Name == "UI_Overlay") then
			handed = true
		end
	end)
	task.spawn(function()
		local t0 = tick()
		while not handed and tick() - t0 < 20 do task.wait() end
		task.wait(0.25)
		conn:Disconnect()
		ScreenGui:Destroy()
		blur:Destroy()
	end)
end)

local function closeGui()
	local info = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(blur, info, { Size = 0 }):Play()
	TweenService:Create(mainImg, info, { ImageTransparency = 1 }):Play()
	TweenService:Create(bg, info, { BackgroundTransparency = 1 }):Play()
	for _, v in ipairs(mainImg:GetDescendants()) do
		if v:IsA("TextLabel") or v:IsA("TextButton") then
			TweenService:Create(v, info, { TextTransparency = 1 }):Play()
		elseif v:IsA("ImageLabel") then
			TweenService:Create(v, info, { ImageTransparency = 1 }):Play()
		end
	end
	task.wait(0.4)
	ScreenGui:Destroy()
	blur:Destroy()
end
closeBtn.MouseButton1Click:Connect(function()
	playOnce(CONFIG.ClickSound, 0.3, ScreenGui)
	closeGui()
end)

reveal()

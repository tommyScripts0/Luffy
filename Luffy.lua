-- WindUI only + FOV drag/lock + Wall Check + ESP + Skeleton ESP (no exploit/aimbot bypass logic)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer

local FOV_PRESETS = {
	{ Name = "Cyan", Color = Color3.fromRGB(0, 225, 255) },
	{ Name = "Red", Color = Color3.fromRGB(255, 65, 65) },
	{ Name = "Green", Color = Color3.fromRGB(60, 255, 130) },
	{ Name = "Amber", Color = Color3.fromRGB(255, 195, 0) },
	{ Name = "Purple", Color = Color3.fromRGB(185, 95, 255) },
	{ Name = "White", Color = Color3.fromRGB(245, 248, 255) },
}

local HIT_PARTS = {
	"Head",
	"HumanoidRootPart",
	"UpperTorso",
	"LowerTorso",
}

local SKELETON_BONES_R15 = {
	{ "Head", "UpperTorso" },
	{ "UpperTorso", "LowerTorso" },
	{ "UpperTorso", "LeftUpperArm" },
	{ "LeftUpperArm", "LeftLowerArm" },
	{ "LeftLowerArm", "LeftHand" },
	{ "UpperTorso", "RightUpperArm" },
	{ "RightUpperArm", "RightLowerArm" },
	{ "RightLowerArm", "RightHand" },
	{ "LowerTorso", "LeftUpperLeg" },
	{ "LeftUpperLeg", "LeftLowerLeg" },
	{ "LeftLowerLeg", "LeftFoot" },
	{ "LowerTorso", "RightUpperLeg" },
	{ "RightUpperLeg", "RightLowerLeg" },
	{ "RightLowerLeg", "RightFoot" },
}

local SKELETON_BONES_R6 = {
	{ "Head", "Torso" },
	{ "Torso", "Left Arm" },
	{ "Torso", "Right Arm" },
	{ "Torso", "Left Leg" },
	{ "Torso", "Right Leg" },
}

local MAX_BONE_COUNT = math.max(#SKELETON_BONES_R15, #SKELETON_BONES_R6)

local PANEL_COLORS = {
	{ Name = "Azul", Color = Color3.fromRGB(25, 95, 210) },
	{ Name = "Vermelho", Color = Color3.fromRGB(185, 32, 42) },
	{ Name = "Roxo", Color = Color3.fromRGB(108, 42, 185) },
	{ Name = "Preto", Color = Color3.fromRGB(14, 15, 19) },
	{ Name = "Amarelo", Color = Color3.fromRGB(190, 152, 18) },
	{ Name = "Branco", Color = Color3.fromRGB(228, 232, 240) },
	{ Name = "Verde", Color = Color3.fromRGB(26, 148, 78) },
}

local DISCORD_INVITE = "https://discord.gg/luffycommunity"

local Config = {
	AimbotEnabled = false,
	ShowFov = true,
	LockFov = true,
	WallCheck = true,
	StickToTarget = true,
	FovRadius = 140,
	FovOffset = Vector2.zero,
	FovColor = Color3.fromRGB(0, 225, 255),
	FovPresetIndex = 1,
	Smoothing = 0.65,
	TargetPart = "Head",
	MaxDistance = 600,

	EspEnabled = false,
	EspBoxes = true,
	EspNames = true,
	EspSkeleton = true,
	EspColor = Color3.fromRGB(255, 70, 70),

	PanelColorIndex = 4,
	PanelColor = Color3.fromRGB(14, 15, 19),
}

local lockedTargetPart = nil
local isDraggingFov = false
local dragHandle = nil
local fovRingGui = nil
local fovRingStroke = nil
local windWindow = nil

local espGui = nil
local espEntries = {}

local function resolveGuiParent()
	local pg = LocalPlayer and (LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 5))
	local candidates = {
		function() return type(gethui) == "function" and gethui() or nil end,
		function() return CoreGui end,
		function() return pg end,
	}
	for _, fn in ipairs(candidates) do
		local ok, container = pcall(fn)
		if ok and typeof(container) == "Instance" then
			return container
		end
	end
	return nil
end

local function loadWindUI()
	local ok, lib = pcall(function()
		local WindUI = loadstring(game:HttpGet("https://github.com/Footagesus/WindUI/releases/latest/download/main.lua"))()
		return WindUI
	end)
	if ok and type(lib) == "table" and type(lib.CreateWindow) == "function" then
		return lib
	end
	return nil
end

local function cycleFovColor()
	Config.FovPresetIndex = (Config.FovPresetIndex % #FOV_PRESETS) + 1
	Config.FovColor = FOV_PRESETS[Config.FovPresetIndex].Color
end

local function cycleHitPart()
	local currentIdx = 1
	for i, partName in ipairs(HIT_PARTS) do
		if partName == Config.TargetPart then
			currentIdx = i
			break
		end
	end
	Config.TargetPart = HIT_PARTS[(currentIdx % #HIT_PARTS) + 1]
	lockedTargetPart = nil
	return Config.TargetPart
end

local function applyPanelColor(colorOrName)
	local chosen = nil
	if type(colorOrName) == "string" then
		for i, preset in ipairs(PANEL_COLORS) do
			if preset.Name == colorOrName then
				Config.PanelColorIndex = i
				chosen = preset
				break
			end
		end
	elseif type(colorOrName) == "number" then
		local idx = math.clamp(colorOrName, 1, #PANEL_COLORS)
		Config.PanelColorIndex = idx
		chosen = PANEL_COLORS[idx]
	end
	if not chosen then
		chosen = PANEL_COLORS[Config.PanelColorIndex] or PANEL_COLORS[4]
	end
	Config.PanelColor = chosen.Color

	if windWindow then
		pcall(function()
			if type(windWindow.SetBackgroundColor) == "function" then
				windWindow:SetBackgroundColor(chosen.Color)
			end
		end)
		pcall(function()
			local root = windWindow.UIElements and (windWindow.UIElements.Main or windWindow.UIElements.Window)
			if typeof(root) == "Instance" then
				for _, d in ipairs(root:GetDescendants()) do
					if d:IsA("Frame") and d.BackgroundTransparency < 0.45 and d.AbsoluteSize.X > 180 and d.AbsoluteSize.Y > 120 then
						d.BackgroundColor3 = chosen.Color
					end
				end
			end
		end)
	end

	return chosen.Name
end

local function cyclePanelColor()
	local nextIdx = (Config.PanelColorIndex % #PANEL_COLORS) + 1
	return applyPanelColor(nextIdx)
end

local function copyDiscordInvite()
	pcall(function()
		if type(setclipboard) == "function" then
			setclipboard(DISCORD_INVITE)
		elseif type(toclipboard) == "function" then
			toclipboard(DISCORD_INVITE)
		end
	end)
end

local function createFovOverlay(parent)
	if not parent then return end

	local old = parent:FindFirstChild("AxiomFovOverlay")
	if old then old:Destroy() end

	local gui = Instance.new("ScreenGui")
	gui.Name = "AxiomFovOverlay"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 100
	gui.Parent = parent

	local ring = Instance.new("Frame")
	ring.Name = "FovCircle"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.BackgroundTransparency = 1
	ring.Visible = false
	ring.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = ring

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Config.FovColor
	stroke.Parent = ring

	local handle = Instance.new("TextButton")
	handle.Name = "DragHandle"
	handle.Size = UDim2.fromOffset(38, 38)
	handle.Position = UDim2.new(0.5, -19, 0, -19)
	handle.BackgroundColor3 = Config.FovColor
	handle.TextColor3 = Color3.fromRGB(10, 14, 20)
	handle.Text = "FOV"
	handle.Font = Enum.Font.GothamBold
	handle.TextSize = 10
	handle.Active = true
	handle.Parent = ring

	local hCorner = Instance.new("UICorner")
	hCorner.CornerRadius = UDim.new(1, 0)
	hCorner.Parent = handle

	handle.InputBegan:Connect(function(input)
		if Config.LockFov then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			isDraggingFov = true
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			isDraggingFov = false
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if not isDraggingFov or Config.LockFov then return end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			local cam = workspace.CurrentCamera
			if not cam then return end
			local center = Vector2.new(cam.ViewportSize.X * 0.5, cam.ViewportSize.Y * 0.5)
			local pos = Vector2.new(input.Position.X, input.Position.Y)
			Config.FovOffset = pos - center
		end
	end)

	dragHandle = handle
	fovRingGui = ring
	fovRingStroke = stroke
end

local function createEspOverlay(parent)
	if not parent then return end

	local old = parent:FindFirstChild("AxiomEspOverlay")
	if old then old:Destroy() end

	local gui = Instance.new("ScreenGui")
	gui.Name = "AxiomEspOverlay"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 90
	gui.Parent = parent
	espGui = gui
end

local function getOrCreateEspEntry(player)
	if espEntries[player] then return espEntries[player] end
	if not espGui then return nil end

	local box = Instance.new("Frame")
	box.Name = "EspBox_" .. player.Name
	box.BackgroundTransparency = 1
	box.Visible = false
	box.ZIndex = 2
	box.Parent = espGui

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.6
	stroke.Color = Config.EspColor
	stroke.Parent = box

	local label = Instance.new("TextLabel")
	label.Name = "EspName_" .. player.Name
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.BackgroundTransparency = 1
	label.Text = player.DisplayName or player.Name
	label.TextColor3 = Config.EspColor
	label.TextStrokeTransparency = 0.25
	label.Font = Enum.Font.GothamBold
	label.TextSize = 12
	label.Visible = false
	label.ZIndex = 4
	label.Parent = espGui

	local bones = {}
	for i = 1, MAX_BONE_COUNT do
		local line = Instance.new("Frame")
		line.Name = "EspBone_" .. player.Name .. "_" .. i
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.BorderSizePixel = 0
		line.BackgroundColor3 = Config.EspColor
		line.Visible = false
		line.ZIndex = 3
		line.Parent = espGui
		bones[i] = line
	end

	local entry = { Box = box, Stroke = stroke, Label = label, Bones = bones }
	espEntries[player] = entry
	return entry
end

local function hideEspEntry(entry)
	if not entry then return end
	entry.Box.Visible = false
	entry.Label.Visible = false
	if entry.Bones then
		for _, line in ipairs(entry.Bones) do
			line.Visible = false
		end
	end
end

local function getSkeletonBones(char, hum)
	if char:FindFirstChild("UpperTorso") and char:FindFirstChild("LowerTorso") then
		return SKELETON_BONES_R15
	end
	if char:FindFirstChild("Torso") then
		return SKELETON_BONES_R6
	end
	if hum and hum.RigType == Enum.HumanoidRigType.R6 then
		return SKELETON_BONES_R6
	end
	return SKELETON_BONES_R15
end

local function getBoneEndpoint(char, partName)
	local part = char:FindFirstChild(partName)
	if part and part:IsA("BasePart") then
		return part.Position
	end
	if partName == "LeftHand" then
		local p = char:FindFirstChild("LeftLowerArm")
		return p and p:IsA("BasePart") and p.Position or nil
	elseif partName == "RightHand" then
		local p = char:FindFirstChild("RightLowerArm")
		return p and p:IsA("BasePart") and p.Position or nil
	elseif partName == "LeftFoot" then
		local p = char:FindFirstChild("LeftLowerLeg")
		return p and p:IsA("BasePart") and p.Position or nil
	elseif partName == "RightFoot" then
		local p = char:FindFirstChild("RightLowerLeg")
		return p and p:IsA("BasePart") and p.Position or nil
	end
	return nil
end

local function updateSkeleton(entry, char, hum, cam)
	if not entry or not entry.Bones then return end
	if not Config.EspSkeleton or not char then
		for _, line in ipairs(entry.Bones) do
			line.Visible = false
		end
		return
	end

	local bones = getSkeletonBones(char, hum)
	for i = 1, #entry.Bones do
		local line = entry.Bones[i]
		local pair = bones[i]
		if not pair then
			line.Visible = false
			continue
		end

		local posA3 = getBoneEndpoint(char, pair[1])
		local posB3 = getBoneEndpoint(char, pair[2])
		if posA3 and posB3 then
			local posA, visA = cam:WorldToViewportPoint(posA3)
			local posB, visB = cam:WorldToViewportPoint(posB3)
			if posA.Z > 0.05 and posB.Z > 0.05 and (visA or visB or (posA.X >= -200 and posA.X <= cam.ViewportSize.X + 200 and posB.X >= -200 and posB.X <= cam.ViewportSize.X + 200)) then
				local delta = Vector2.new(posB.X - posA.X, posB.Y - posA.Y)
				local length = delta.Magnitude
				if length >= 1 and length <= 1600 then
					line.BackgroundColor3 = Config.EspColor
					line.Size = UDim2.fromOffset(length, 2)
					line.Position = UDim2.fromOffset((posA.X + posB.X) * 0.5, (posA.Y + posB.Y) * 0.5)
					line.Rotation = math.deg(math.atan2(delta.Y, delta.X))
					line.Visible = true
				else
					line.Visible = false
				end
			else
				line.Visible = false
			end
		else
			line.Visible = false
		end
	end
end

local function updateEsp(cam)
	if not espGui then return end
	for player, entry in pairs(espEntries) do
		if not player.Parent then
			entry.Box:Destroy()
			entry.Label:Destroy()
			if entry.Bones then
				for _, line in ipairs(entry.Bones) do line:Destroy() end
			end
			espEntries[player] = nil
		end
	end
	if not Config.EspEnabled then
		for _, entry in pairs(espEntries) do hideEspEntry(entry) end
		return
	end
	for _, player in ipairs(Players:GetPlayers()) do
		if player == LocalPlayer then hideEspEntry(espEntries[player]); continue end
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not root or not hum or hum.Health <= 0 then
			hideEspEntry(espEntries[player]); continue
		end
		local entry = getOrCreateEspEntry(player)
		if not entry then continue end
		local topPos, topVis = cam:WorldToViewportPoint(root.Position + Vector3.new(0, 3.1, 0))
		local botPos, botVis = cam:WorldToViewportPoint(root.Position - Vector3.new(0, 3.5, 0))
		if not (topVis or botVis) or topPos.Z <= 0 then
			hideEspEntry(entry); continue
		end
		local height = math.clamp(math.abs(botPos.Y - topPos.Y), 18, 500)
		local width = math.clamp(height * 0.58, 12, 320)
		local cx = topPos.X
		local cy = (topPos.Y + botPos.Y) * 0.5
		entry.Box.Visible = Config.EspBoxes
		entry.Box.Size = UDim2.fromOffset(width, height)
		entry.Box.Position = UDim2.fromOffset(cx - width * 0.5, cy - height * 0.5)
		entry.Stroke.Color = Config.EspColor
		entry.Label.Visible = Config.EspNames
		entry.Label.Size = UDim2.fromOffset(math.max(width + 40, 90), 18)
		entry.Label.Position = UDim2.fromOffset(cx, cy - height * 0.5 - 3)
		entry.Label.TextColor3 = Config.EspColor
		updateSkeleton(entry, char, hum, cam)
	end
end

local function hasLineOfSight(cam, targetPart, targetChar)
	if not Config.WallCheck then return true end
	local origin = cam.CFrame.Position
	local direction = targetPart.Position - origin
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	if LocalPlayer.Character then params.FilterDescendantsInstances = { LocalPlayer.Character } end
	local result = workspace:Raycast(origin, direction, params)
	return not result or result.Instance:IsDescendantOf(targetChar)
end

local function resolveTargetPart(char)
	if not char then return nil end
	local preferred = char:FindFirstChild(Config.TargetPart)
	if preferred and preferred:IsA("BasePart") then
		return preferred
	end
	local fallback = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Head")
	return (fallback and fallback:IsA("BasePart")) and fallback or nil
end

local function isWithinMaxDistance(cam, part)
	if not Config.MaxDistance or Config.MaxDistance <= 0 then return true end
	local origin = cam and cam.CFrame.Position or (LocalPlayer.Character and LocalPlayer.Character:GetPivot().Position)
	if not origin then return true end
	return (part.Position - origin).Magnitude <= Config.MaxDistance
end

local function isValidTarget(player, cam)
	if player == LocalPlayer then return false end
	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	local part = resolveTargetPart(char)
	if not (humanoid and humanoid.Health > 0 and part and part:IsA("BasePart")) then return false end
	if not isWithinMaxDistance(cam, part) then return false end
	return hasLineOfSight(cam, part, char)
end

local function getFovCenter(cam)
	local base = Vector2.new(cam.ViewportSize.X * 0.5, cam.ViewportSize.Y * 0.5)
	return base + Config.FovOffset
end

local function findClosestInFov(cam)
	local center = getFovCenter(cam)
	local bestPart, bestDist = nil, Config.FovRadius
	for _, player in ipairs(Players:GetPlayers()) do
		if isValidTarget(player, cam) then
			local char = player.Character
			local part = resolveTargetPart(char)
			if part then
				local screenPos, onScreen = cam:WorldToViewportPoint(part.Position)
				if onScreen and screenPos.Z > 0 then
					local dist = (Vector2.new(screenPos.X, screenPos.Y) - center).Magnitude
					if dist <= bestDist then bestDist = dist; bestPart = part end
				end
			end
		end
	end
	return bestPart
end

local function mountWindUI(windUI)
	local isMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local okWin, window = pcall(function()
		return windUI:CreateWindow({
			Title = "luffy community",
			Icon = "sliders",
			Folder = "luffy community",
			Size = isMobile and UDim2.fromOffset(400, 310) or UDim2.fromOffset(520, 380),
		})
	end)
	if not okWin or not window then
		return
	end

	windWindow = window

	local function makeTab(title, icon)
		local okTab, tab = pcall(function()
			if type(window.Tab) == "function" then return window:Tab({ Title = title, Icon = icon })
			elseif type(window.AddTab) == "function" then return window:AddTab({ Title = title }) end
			return nil
		end)
		return okTab and tab or nil
	end

	local aimTab = makeTab("Aimbot", "crosshair")
	local espTab = makeTab("ESP", "eye")
	local miscTab = makeTab("luffy community", "users")
	if not aimTab then
		return
	end

	if type(aimTab.Toggle) == "function" then
		pcall(function()
			aimTab:Toggle({ Title = "Aimbot", Value = Config.AimbotEnabled, Callback = function(v) Config.AimbotEnabled = not not v; lockedTargetPart = nil end })
			aimTab:Toggle({ Title = "Wall Check", Value = Config.WallCheck, Callback = function(v) Config.WallCheck = not not v; lockedTargetPart = nil end })
			aimTab:Toggle({ Title = "Show FOV", Value = Config.ShowFov, Callback = function(v) Config.ShowFov = not not v end })
			aimTab:Toggle({ Title = "Lock FOV Position", Value = Config.LockFov, Callback = function(v) Config.LockFov = not not v end })
		end)
	end

	if type(aimTab.Dropdown) == "function" then
		pcall(function()
			aimTab:Dropdown({
				Title = "Hit Part",
				Values = HIT_PARTS,
				Value = Config.TargetPart,
				Callback = function(v)
					if type(v) == "table" then
						v = v.Value or v[1]
					end
					if type(v) == "string" and table.find(HIT_PARTS, v) then
						Config.TargetPart = v
						lockedTargetPart = nil
					end
				end,
			})
		end)
	end

	if type(aimTab.Button) == "function" then
		pcall(function()
			aimTab:Button({ Title = "Change Color", Callback = function() cycleFovColor() end })
			aimTab:Button({ Title = "Reset FOV to Center", Callback = function() Config.FovOffset = Vector2.zero end })
		end)
	end

	if type(aimTab.Slider) == "function" then
		pcall(function()
			aimTab:Slider({ Title = "FOV Radius", Value = { Min = 30, Max = 450, Default = Config.FovRadius }, Step = 1, Callback = function(v) Config.FovRadius = tonumber(v) or Config.FovRadius end })
			aimTab:Slider({ Title = "Aim Lock Strength", Value = { Min = 0.05, Max = 1.0, Default = Config.Smoothing }, Step = 0.01, Callback = function(v) Config.Smoothing = tonumber(v) or Config.Smoothing end })
			aimTab:Slider({ Title = "Max Distance", Value = { Min = 50, Max = 3000, Default = Config.MaxDistance }, Step = 10, Callback = function(v) Config.MaxDistance = tonumber(v) or Config.MaxDistance; lockedTargetPart = nil end })
		end)
	end

	if espTab and type(espTab.Toggle) == "function" then
		pcall(function()
			espTab:Toggle({ Title = "ESP", Value = Config.EspEnabled, Callback = function(v) Config.EspEnabled = not not v end })
			espTab:Toggle({ Title = "ESP Boxes", Value = Config.EspBoxes, Callback = function(v) Config.EspBoxes = not not v end })
			espTab:Toggle({ Title = "ESP Names", Value = Config.EspNames, Callback = function(v) Config.EspNames = not not v end })
			espTab:Toggle({ Title = "Skeleton ESP", Value = Config.EspSkeleton, Callback = function(v) Config.EspSkeleton = not not v end })
		end)
	end

	if miscTab then
		if type(miscTab.Dropdown) == "function" then
			pcall(function()
				local names = {}
				for _, p in ipairs(PANEL_COLORS) do table.insert(names, p.Name) end
				miscTab:Dropdown({
					Title = "Cor do Painel",
					Values = names,
					Value = PANEL_COLORS[Config.PanelColorIndex].Name,
					Callback = function(v)
						if type(v) == "table" then v = v.Value or v[1] end
						if type(v) == "string" then applyPanelColor(v) end
					end,
				})
			end)
		end
		if type(miscTab.Button) == "function" then
			pcall(function()
				miscTab:Button({ Title = "Trocar Cor do Painel", Callback = function() cyclePanelColor() end })
				miscTab:Button({ Title = "Discord: " .. DISCORD_INVITE, Callback = function() copyDiscordInvite() end })
			end)
		end
	end

	applyPanelColor(Config.PanelColorIndex)
end

local function updateOverlay(cam)
	if not fovRingGui then return end
	local center = getFovCenter(cam)
	fovRingGui.Visible = Config.ShowFov
	fovRingGui.Size = UDim2.fromOffset(Config.FovRadius * 2, Config.FovRadius * 2)
	fovRingGui.Position = UDim2.fromOffset(center.X, center.Y)
	if dragHandle then
		dragHandle.Visible = not Config.LockFov
		dragHandle.BackgroundColor3 = Config.FovColor
	end
	if fovRingStroke then
		fovRingStroke.Color = Config.LockFov and Config.FovColor or Color3.fromRGB(255, 195, 0)
	end
end

pcall(function() RunService:UnbindFromRenderStep("AxiomCameraAssist") end)

RunService:BindToRenderStep("AxiomCameraAssist", Enum.RenderPriority.Camera.Value + 2, function()
	local cam = workspace.CurrentCamera
	if not cam then return end
	updateOverlay(cam)
	updateEsp(cam)
	if not Config.AimbotEnabled then lockedTargetPart = nil; return end

	local targetPart = nil
	if Config.StickToTarget and lockedTargetPart and lockedTargetPart.Parent then
		local char = lockedTargetPart.Parent
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 and isWithinMaxDistance(cam, lockedTargetPart) and hasLineOfSight(cam, lockedTargetPart, char) then
			targetPart = lockedTargetPart
		end
	end
	if not targetPart then
		targetPart = findClosestInFov(cam)
		lockedTargetPart = targetPart
	end
	if targetPart then
		local desired = CFrame.lookAt(cam.CFrame.Position, targetPart.Position)
		local alpha = math.clamp(Config.Smoothing, 0.05, 1)
		cam.CFrame = cam.CFrame:Lerp(desired, alpha)
	end
end)

task.spawn(function()
	local parent = resolveGuiParent()
	createFovOverlay(parent)
	createEspOverlay(parent)
	local oldFallback = parent and parent:FindFirstChild("AxiomFallbackGui")
	if oldFallback then oldFallback:Destroy() end
	local windUI = loadWindUI()
	if windUI then
		mountWindUI(windUI)
	end
end)

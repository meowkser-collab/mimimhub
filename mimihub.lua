local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local LocalizationService = game:GetService("LocalizationService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Stats = game:GetService("Stats")

local player = Players.LocalPlayer
if not player then
	warn("MIMI HUB: Place this code inside a LocalScript in StarterPlayer -> StarterPlayerScripts.")
	return
end

-- ==========================================
-- ENVIRONMENT & RE-EXECUTION CLEANUP
-- ==========================================
local sharedEnv = _G
if type(getgenv) == "function" then
	local ok, env = pcall(getgenv)
	if ok and type(env) == "table" then
		sharedEnv = env
	end
end

if type(sharedEnv.MimiHub_Cleanup) == "function" then
	pcall(sharedEnv.MimiHub_Cleanup)
end

local connections = {}
local function trackConn(conn)
	table.insert(connections, conn)
	return conn
end

local function getEnvFunc(name)
	if type(sharedEnv[name]) == "function" then
		return sharedEnv[name]
	end
	if type(_G[name]) == "function" then
		return _G[name]
	end
	if name == "writefile" and type(writefile) == "function" then return writefile end
	if name == "readfile" and type(readfile) == "function" then return readfile end
	if name == "isfile" and type(isfile) == "function" then return isfile end
	if name == "delfile" and type(delfile) == "function" then return delfile end
	if name == "mousemoverel" and type(mousemoverel) == "function" then return mousemoverel end
	if name == "setfpscap" and type(setfpscap) == "function" then return setfpscap end
	return nil
end

-- ==========================================
-- COLOR THEMES & SETTINGS (HALO + WINGS)
-- ==========================================
local THEMES = {
	Heavenly = {
		name = "Heavenly",
		main = Color3.fromRGB(255, 220, 110),
		white = Color3.fromRGB(255, 253, 242),
		warm = Color3.fromRGB(255, 178, 65),
		glint = Color3.fromRGB(220, 245, 255),
		dot = Color3.fromRGB(255, 210, 95),
	},
	Sky = {
		name = "Sky",
		main = Color3.fromRGB(95, 205, 255),
		white = Color3.fromRGB(235, 250, 255),
		warm = Color3.fromRGB(45, 135, 255),
		glint = Color3.fromRGB(165, 245, 255),
		dot = Color3.fromRGB(95, 205, 255),
	},
	Fire = {
		name = "Fire",
		main = Color3.fromRGB(255, 120, 35),
		white = Color3.fromRGB(255, 240, 185),
		warm = Color3.fromRGB(235, 45, 25),
		glint = Color3.fromRGB(255, 195, 70),
		dot = Color3.fromRGB(255, 105, 35),
	},
	Purple = {
		name = "Purple",
		main = Color3.fromRGB(180, 95, 255),
		white = Color3.fromRGB(245, 232, 255),
		warm = Color3.fromRGB(125, 45, 235),
		glint = Color3.fromRGB(255, 145, 245),
		dot = Color3.fromRGB(185, 100, 255),
	},
	Dark = {
		name = "Dark",
		main = Color3.fromRGB(22, 22, 28),
		white = Color3.fromRGB(75, 78, 92),
		warm = Color3.fromRGB(10, 10, 14),
		glint = Color3.fromRGB(130, 138, 160),
		dot = Color3.fromRGB(32, 34, 42),
	},
	Blood = {
		name = "Blood",
		main = Color3.fromRGB(175, 12, 22),
		white = Color3.fromRGB(255, 55, 65),
		warm = Color3.fromRGB(85, 5, 12),
		glint = Color3.fromRGB(255, 110, 110),
		dot = Color3.fromRGB(190, 18, 28),
	},
}

local THEME_ORDER = {"Heavenly", "Sky", "Fire", "Purple", "Dark", "Blood"}

local HEIGHT_OFFSET = 2.75
local FOLLOW_SPEED = 7.5
local FADE_IN_TIME = 0.45
local WING_SCALE = 1.0
local FLY_SPEED_BASE = 60
local AIM_FOV_RADIUS = 450

local fadeTweenInfo = TweenInfo.new(FADE_IN_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- Default config (all disabled until enabled or loaded)
local config = {
	noclip = false,
	fly = false,
	speed2x = false,
	esp = false,
	autoAim = false,
	aimMode = "Sniper", -- "Sniper" (Head) or "Shot" (Torso)
	halo = false,
	wings = false,
	theme = "Heavenly",
	autoSave = false,
	tab = "Main",
	posXScale = 0.5,
	posXOffset = -300,
	posYScale = 0.5,
	posYOffset = -225,
}

local function getActiveTheme()
	return THEMES[config.theme] or THEMES.Heavenly
end

-- Runtime character state
local currentCharacter = nil
local currentAnchor = nil
local currentTorso = nil
local currentRoot = nil
local currentHumanoid = nil
local currentExtraY = 0
local stateConn = nil
local charDescAddedConn = nil
local charDescRemovingConn = nil
local cachedCharParts = {}

local haloRuntime = nil
local wingsRuntime = nil

local startTime = os.clock()
local virtualTime = 0
local idlePhase = 0
local birdPhase = 0
local runBlend = 0
local airBlend = 0

-- Main features runtime state
local originalCollide = {}
local flyAttachment = nil
local flyVelocity = nil
local flyOrientation = nil
local espEntries = {}
local espPlayerConns = {}
local isRightMouseHeld = false

local function lerp(a, b, alpha)
	return a + (b - a) * alpha
end

-- ==========================================
-- CLEANUP OLD INSTANCES
-- ==========================================
pcall(function()
	RunService:UnbindFromRenderStep("MimiHub_AutoAim")
end)

local oldEspFolder = workspace:FindFirstChild("MimiHub_ESP")
if oldEspFolder then oldEspFolder:Destroy() end

local oldHalo = workspace:FindFirstChild("MimiHub_Halo_" .. player.Name)
if oldHalo then oldHalo:Destroy() end

local oldWings = workspace:FindFirstChild("MimiHub_Wings_" .. player.Name)
if oldWings then oldWings:Destroy() end

local espFolder = Instance.new("Folder")
espFolder.Name = "MimiHub_ESP"
espFolder.Parent = workspace

-- ==========================================
-- MAIN FEATURES: NOCLIP, FLY, 2X SPEED, ESP, AUTO AIM
-- ==========================================
local function applySpeedState()
	local mult = config.speed2x and 2 or 1
	if currentHumanoid and currentHumanoid.Parent then
		currentHumanoid.WalkSpeed = 16 * mult
	end

	-- Global environment flag for other running scripts
	sharedEnv.MimiHub_SpeedMultiplier = mult
	if rawget(sharedEnv, "task") and type(sharedEnv.task.wait) == "function" then
		if not sharedEnv.__mimi_orig_wait then
			sharedEnv.__mimi_orig_wait = sharedEnv.task.wait
		end
		if config.speed2x then
			sharedEnv.task.wait = function(t)
				return sharedEnv.__mimi_orig_wait((t or 0.033) / 2)
			end
		else
			sharedEnv.task.wait = sharedEnv.__mimi_orig_wait
		end
	end

	local fpsCap = getEnvFunc("setfpscap")
	if fpsCap then
		pcall(fpsCap, config.speed2x and 240 or 60)
	end
end

local function applyNoclipToCharacter(char)
	if not char or not char:IsDescendantOf(workspace) then
		return
	end

	if char == currentCharacter and #cachedCharParts > 0 then
		for i = 1, #cachedCharParts do
			local part = cachedCharParts[i]
			if part and part.Parent and part.CanCollide then
				if originalCollide[part] == nil then
					originalCollide[part] = true
				end
				part.CanCollide = false
			end
		end
	else
		for _, desc in ipairs(char:GetDescendants()) do
			if desc:IsA("BasePart") and desc.CanCollide then
				if originalCollide[desc] == nil then
					originalCollide[desc] = true
				end
				desc.CanCollide = false
			end
		end
	end
end

local function restoreNoclipCollisions()
	for part, wasCollidable in pairs(originalCollide) do
		if part and part.Parent and part:IsA("BasePart") then
			part.CanCollide = wasCollidable
		end
	end
	table.clear(originalCollide)
end

local function applyNoclipState()
	if config.noclip then
		applyNoclipToCharacter(currentCharacter or player.Character)
	else
		restoreNoclipCollisions()
	end
end

local function disableFly()
	if flyVelocity then
		flyVelocity:Destroy()
		flyVelocity = nil
	end
	if flyOrientation then
		flyOrientation:Destroy()
		flyOrientation = nil
	end
	if flyAttachment then
		flyAttachment:Destroy()
		flyAttachment = nil
	end
	if currentRoot and currentRoot.Parent then
		for _, name in ipairs({"MimiHubFlyAtt", "MimiHubFlyVel", "MimiHubFlyGyro"}) do
			local old = currentRoot:FindFirstChild(name)
			if old then old:Destroy() end
		end
	end
	if currentHumanoid and currentHumanoid.Parent then
		currentHumanoid.PlatformStand = false
	end
end

local function enableFly()
	disableFly()
	if not currentRoot or not currentRoot.Parent or not currentHumanoid then
		return
	end

	flyAttachment = Instance.new("Attachment")
	flyAttachment.Name = "MimiHubFlyAtt"
	flyAttachment.Parent = currentRoot

	flyVelocity = Instance.new("LinearVelocity")
	flyVelocity.Name = "MimiHubFlyVel"
	flyVelocity.Attachment0 = flyAttachment
	flyVelocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	flyVelocity.RelativeTo = Enum.ActuatorRelativeTo.World
	flyVelocity.MaxForce = 1e6
	flyVelocity.VectorVelocity = Vector3.zero
	flyVelocity.Parent = currentRoot

	flyOrientation = Instance.new("AlignOrientation")
	flyOrientation.Name = "MimiHubFlyGyro"
	flyOrientation.Attachment0 = flyAttachment
	flyOrientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
	flyOrientation.MaxTorque = 1e6
	flyOrientation.Responsiveness = 45
	flyOrientation.CFrame = currentRoot.CFrame
	flyOrientation.Parent = currentRoot

	currentHumanoid.PlatformStand = true
end

local function applyFlyState()
	if config.fly then
		enableFly()
	else
		disableFly()
	end
end

-- AUTO AIM HELPERS
local function isTeammate(otherPlayer)
	if player.Neutral or otherPlayer.Neutral then
		return false
	end
	if not player.Team or not otherPlayer.Team then
		return false
	end
	if player.Team ~= otherPlayer.Team then
		return false
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Team and p.Team ~= player.Team then
			return true
		end
	end
	return false
end

local function getAimTargetPart(char)
	if config.aimMode == "Shot" then
		return char:FindFirstChild("UpperTorso")
			or char:FindFirstChild("Torso")
			or char:FindFirstChild("HumanoidRootPart")
	else
		return char:FindFirstChild("Head")
	end
end

local function findClosestAimTarget(cam)
	local mousePos = UserInputService:GetMouseLocation()
	local bestPart = nil
	local bestDist = AIM_FOV_RADIUS

	for _, targetPlayer in ipairs(Players:GetPlayers()) do
		if targetPlayer ~= player and not isTeammate(targetPlayer) then
			local char = targetPlayer.Character
			if char and char:IsDescendantOf(workspace) then
				local hum = char:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 then
					local part = getAimTargetPart(char)
					if part and part:IsA("BasePart") then
						local screenPos, onScreen = cam:WorldToViewportPoint(part.Position)
						if onScreen and screenPos.Z > 0 then
							local dist = (Vector2.new(screenPos.X, screenPos.Y) - mousePos).Magnitude
							if dist < bestDist then
								bestDist = dist
								bestPart = part
							end
						end
					end
				end
			end
		end
	end

	return bestPart
end

-- ESP helpers
local espGuiContainer = nil

local function removeEspForPlayer(targetPlayer)
	local entry = espEntries[targetPlayer]
	if entry then
		if entry.highlight and entry.highlight.Parent then
			entry.highlight:Destroy()
		end
		if entry.billboard and entry.billboard.Parent then
			entry.billboard:Destroy()
		end
		espEntries[targetPlayer] = nil
	end
end

local function attachEspToCharacter(targetPlayer, char)
	removeEspForPlayer(targetPlayer)
	if not config.esp or not char or not char:IsDescendantOf(workspace) or not espGuiContainer then
		return
	end

	local head = char:FindFirstChild("Head") or char:WaitForChild("Head", 3)
	local root = char:FindFirstChild("HumanoidRootPart") or head
	if not head or not root or not config.esp then
		return
	end

	local hl = Instance.new("Highlight")
	hl.Name = "ESP_" .. targetPlayer.Name
	hl.Adornee = char
	hl.FillColor = Color3.fromRGB(255, 255, 255)
	hl.FillTransparency = 0.78
	hl.OutlineColor = Color3.fromRGB(255, 255, 255)
	hl.OutlineTransparency = 0
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Parent = espFolder

	local bb = Instance.new("BillboardGui")
	bb.Name = "ESP_Tag_" .. targetPlayer.Name
	bb.Adornee = head
	bb.Size = UDim2.fromOffset(180, 36)
	bb.StudsOffset = Vector3.new(0, 2.5, 0)
	bb.AlwaysOnTop = true
	bb.Parent = espGuiContainer

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Text = targetPlayer.Name
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 13
	lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	lbl.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	lbl.TextStrokeTransparency = 0.25
	lbl.Parent = bb

	espEntries[targetPlayer] = {
		highlight = hl,
		billboard = bb,
		label = lbl,
		root = root,
		character = char,
	}
end

local function watchPlayerForEsp(targetPlayer)
	if targetPlayer == player or espPlayerConns[targetPlayer] then
		return
	end
	espPlayerConns[targetPlayer] = targetPlayer.CharacterAdded:Connect(function(char)
		task.defer(function()
			local w = 0
			while not char:IsDescendantOf(workspace) and w < 4 do
				w += task.wait()
			end
			if config.esp then
				attachEspToCharacter(targetPlayer, char)
			end
		end)
	end)
end

local function applyEspState()
	if not config.esp then
		for targetPlayer in pairs(espEntries) do
			removeEspForPlayer(targetPlayer)
		end
		return
	end

	for _, targetPlayer in ipairs(Players:GetPlayers()) do
		if targetPlayer ~= player then
			watchPlayerForEsp(targetPlayer)
			if targetPlayer.Character then
				task.spawn(attachEspToCharacter, targetPlayer, targetPlayer.Character)
			end
		end
	end
end

trackConn(Players.PlayerAdded:Connect(function(targetPlayer)
	watchPlayerForEsp(targetPlayer)
end))

trackConn(Players.PlayerRemoving:Connect(function(targetPlayer)
	removeEspForPlayer(targetPlayer)
	if espPlayerConns[targetPlayer] then
		espPlayerConns[targetPlayer]:Disconnect()
		espPlayerConns[targetPlayer] = nil
	end
end))

-- ==========================================
-- VISUALS HELPERS (HALO & WINGS)
-- ==========================================
local function createNeonPart(size, color, parent, targetTransparency, startCFrame, shape, useFeatherMesh)
	local finalTrans = targetTransparency or 0
	local part = Instance.new("Part")
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Transparency = 1
	part.Shape = shape or Enum.PartType.Block
	part.CFrame = startCFrame
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Parent = parent

	if useFeatherMesh then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	end

	if finalTrans < 1 then
		TweenService:Create(part, fadeTweenInfo, {Transparency = finalTrans}):Play()
	end

	return part
end

local function createRing(parent, radius, thickness, segments, color, targetTransparency, startCFrame)
	local parts = {}
	local circumference = 2 * math.pi * radius
	local segmentLength = (circumference / segments) + 0.03

	for i = 1, segments do
		local angle = (i / segments) * math.pi * 2
		local seg = createNeonPart(
			Vector3.new(thickness, thickness, segmentLength),
			color,
			parent,
			targetTransparency,
			startCFrame
		)
		table.insert(parts, {part = seg, angle = angle, radius = radius})
	end
	return parts
end

local function createSquare(parent, apothem, thickness, color, targetTransparency, startCFrame)
	local bars = {}
	local sideLength = (apothem * 2) + thickness
	for i = 1, 4 do
		local angle = (i / 4) * math.pi * 2
		local bar = createNeonPart(
			Vector3.new(thickness, thickness, sideLength),
			color,
			parent,
			targetTransparency,
			startCFrame
		)
		table.insert(bars, {part = bar, angle = angle, apothem = apothem})
	end
	return bars
end

local function createGodRays(centerPart, theme)
	local topAtt = Instance.new("Attachment")
	topAtt.Position = Vector3.new(0, 0.35, 0)
	topAtt.Parent = centerPart

	local botAtt = Instance.new("Attachment")
	botAtt.Position = Vector3.new(0, -2.5, 0)
	botAtt.Parent = centerPart

	local innerBeam = Instance.new("Beam")
	innerBeam.Attachment0 = topAtt
	innerBeam.Attachment1 = botAtt
	innerBeam.Color = ColorSequence.new(theme.white, theme.main)
	innerBeam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.92),
		NumberSequenceKeypoint.new(0.2, 0.72),
		NumberSequenceKeypoint.new(1, 1)
	})
	innerBeam.Width0 = 1.1
	innerBeam.Width1 = 1.9
	innerBeam.LightEmission = 1
	innerBeam.LightInfluence = 0
	innerBeam.FaceCamera = true
	innerBeam.Parent = centerPart

	local outerBeam = Instance.new("Beam")
	outerBeam.Attachment0 = topAtt
	outerBeam.Attachment1 = botAtt
	outerBeam.Color = ColorSequence.new(theme.main, theme.warm)
	outerBeam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.95),
		NumberSequenceKeypoint.new(0.3, 0.82),
		NumberSequenceKeypoint.new(1, 1)
	})
	outerBeam.Width0 = 2.0
	outerBeam.Width1 = 3.2
	outerBeam.LightEmission = 1
	outerBeam.LightInfluence = 0
	outerBeam.FaceCamera = true
	outerBeam.Parent = centerPart
end

local function attachTrail(part, colorStart, colorEnd, halfWidth, lifetime)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, halfWidth, 0)
	a0.Parent = part

	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -halfWidth, 0)
	a1.Parent = part

	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = ColorSequence.new(colorStart, colorEnd)
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(0.5, 0.6),
		NumberSequenceKeypoint.new(1, 1)
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0)
	})
	trail.Lifetime = lifetime
	trail.MinLength = 0.05
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.FaceCamera = true
	trail.Enabled = false
	trail.Parent = part

	return trail
end

local function addFeatherFan(targetList, parent, startCF, cfg)
	for i = 1, cfg.count do
		local k = (cfg.count == 1) and 0.5 or ((i - 1) / (cfg.count - 1))
		local tPos = lerp(cfg.tStart, cfg.tEnd, k)
		local len = lerp(cfg.lenStart, cfg.lenEnd, k) * WING_SCALE
		local width = lerp(cfg.wStart, cfg.wEnd, k) * WING_SCALE
		local angleDeg = lerp(cfg.angStart, cfg.angEnd, k)
		local trans = lerp(cfg.transStart, cfg.transEnd, k)

		local col = cfg.colorA
		if cfg.colorB and (i % 3 == 0 or (cfg.tipAccent and i == cfg.count)) then
			col = cfg.colorB
		end

		local featherPart = createNeonPart(
			Vector3.new(len, width, cfg.thickness * WING_SCALE),
			col,
			parent,
			trans,
			startCF,
			nil,
			true
		)

		table.insert(targetList, {
			part = featherPart,
			arm = cfg.arm,
			t = tPos,
			len = len,
			angle = math.rad(angleDeg),
			zBase = cfg.zBase,
			pitch = math.rad(cfg.pitchDeg),
			sweepBias = math.rad(cfg.sweepBiasDeg or 0),
			index = #targetList + 1,
			isTip = (cfg.markLastAsTip and i == cfg.count) or false
		})
	end
end

-- ==========================================
-- SPAWN / DESTROY HALO
-- ==========================================
local function destroyHalo()
	if haloRuntime then
		if haloRuntime.model and haloRuntime.model.Parent then
			haloRuntime.model:Destroy()
		end
		haloRuntime = nil
	end
end

local function spawnHalo()
	destroyHalo()
	if not currentCharacter or not currentCharacter:IsDescendantOf(workspace) or not currentAnchor then
		return
	end

	local theme = getActiveTheme()
	local startPos = currentAnchor.Position + Vector3.new(0, HEIGHT_OFFSET + currentExtraY, 0)
	local startCF = CFrame.new(startPos)
	local look = currentAnchor.CFrame.LookVector
	local startYaw = math.atan2(-look.X, -look.Z)

	local model = Instance.new("Model")
	model.Name = "MimiHub_Halo_" .. player.Name
	model.Parent = workspace

	local center = createNeonPart(Vector3.new(0.2, 0.2, 0.2), theme.white, model, 1, startCF)
	createGodRays(center, theme)

	local haloLight = Instance.new("PointLight")
	haloLight.Color = theme.main
	haloLight.Brightness = 0
	haloLight.Range = 20
	haloLight.Parent = center

	local sparks = Instance.new("ParticleEmitter")
	sparks.Color = ColorSequence.new(theme.white, theme.warm)
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.04),
		NumberSequenceKeypoint.new(0.35, 0.2),
		NumberSequenceKeypoint.new(1, 0)
	})
	sparks.Transparency = NumberSequence.new(0.05, 1)
	sparks.Lifetime = NumberRange.new(1.0, 1.9)
	sparks.Rate = 26
	sparks.Speed = NumberRange.new(0.7, 2.0)
	sparks.Acceleration = Vector3.new(0, 1.4, 0)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rotation = NumberRange.new(0, 360)
	sparks.RotSpeed = NumberRange.new(-90, 90)
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Parent = center

	local glowMotes = Instance.new("ParticleEmitter")
	glowMotes.Color = ColorSequence.new(theme.white, theme.main)
	glowMotes.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(1, 0)
	})
	glowMotes.Transparency = NumberSequence.new(0.45, 1)
	glowMotes.Lifetime = NumberRange.new(1.2, 2.2)
	glowMotes.Rate = 12
	glowMotes.Speed = NumberRange.new(0.25, 0.8)
	glowMotes.Acceleration = Vector3.new(0, -1.0, 0)
	glowMotes.SpreadAngle = Vector2.new(180, 180)
	glowMotes.LightEmission = 1
	glowMotes.LightInfluence = 0
	glowMotes.Parent = center

	local starDust = Instance.new("ParticleEmitter")
	starDust.Color = ColorSequence.new(theme.glint, theme.white)
	starDust.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.5, 0.12),
		NumberSequenceKeypoint.new(1, 0)
	})
	starDust.Transparency = NumberSequence.new(0.1, 1)
	starDust.Lifetime = NumberRange.new(0.6, 1.2)
	starDust.Rate = 16
	starDust.Speed = NumberRange.new(0.2, 0.9)
	starDust.SpreadAngle = Vector2.new(180, 180)
	starDust.LightEmission = 1
	starDust.LightInfluence = 0
	starDust.Parent = center

	local mainRing = createRing(model, 1.48, 0.13, 28, theme.main, 0, startCF)
	local innerRing = createRing(model, 1.12, 0.07, 22, theme.white, 0.05, startCF)
	local auraRing = createRing(model, 1.85, 0.045, 24, theme.warm, 0.48, startCF)

	local starSquareA = createSquare(model, 0.72, 0.04, theme.white, 0.25, startCF)
	local starSquareB = createSquare(model, 0.72, 0.04, theme.main, 0.25, startCF)

	local coreDiamond = createNeonPart(Vector3.new(0.22, 0.22, 0.22), theme.white, model, 0, startCF)
	local coreAura = createNeonPart(Vector3.new(0.42, 0.42, 0.42), theme.main, model, 0.62, startCF, Enum.PartType.Ball)
	local gyroRingA = createRing(model, 0.46, 0.032, 14, theme.white, 0.12, startCF)
	local gyroRingB = createRing(model, 0.58, 0.028, 14, theme.warm, 0.22, startCF)

	local rays = {}
	local rayCount = 16
	for i = 1, rayCount do
		local isMajor = (i % 4 == 0)
		local isMid = (i % 2 == 0) and not isMajor
		local len = isMajor and 0.78 or (isMid and 0.5 or 0.28)
		local thick = isMajor and 0.05 or 0.035
		local col = isMajor and theme.white or (isMid and theme.main or theme.warm)
		local ray = createNeonPart(Vector3.new(len, thick, thick), col, model, 0.12, startCF)
		table.insert(rays, {
			part = ray,
			angle = (i / rayCount) * math.pi * 2,
			baseRadius = 1.56 + (len * 0.5),
			tilt = isMajor and math.rad(24) or math.rad(14)
		})
	end

	local crystals = {}
	local crystalCount = 8
	for i = 1, crystalCount do
		local isWhite = (i % 2 == 0)
		local size = isWhite and 0.16 or 0.11
		local col = isWhite and theme.glint or theme.warm
		local crystal = createNeonPart(Vector3.new(size, size, size), col, model, 0, startCF)
		table.insert(crystals, {
			part = crystal,
			angle = (i / crystalCount) * math.pi * 2,
			radius = isWhite and 2.12 or 1.78
		})
	end

	local wisps = {}
	local trails = {}
	for i = 1, 3 do
		local col = (i == 1) and theme.white or ((i == 2) and theme.main or theme.glint)
		local wisp = createNeonPart(Vector3.new(0.13, 0.13, 0.13), col, model, 0, startCF, Enum.PartType.Ball)
		table.insert(trails, attachTrail(wisp, col, theme.warm, 0.08, 0.65))
		table.insert(wisps, {
			part = wisp,
			phase = (i / 3) * math.pi * 2,
			radius = 1.65 + (i * 0.22),
			speed = 1.7 + (i * 0.25)
		})
	end

	local haloMiniFeathers = {}
	for _, side in ipairs({-1, 1}) do
		for j = 1, 6 do
			local k = (j - 1) / 5
			local len = lerp(1.38, 0.55, k)
			local thickY = lerp(0.17, 0.09, k)
			local col = (j <= 3) and theme.white or theme.main
			local trans = lerp(0.05, 0.24, k)
			local feather = createNeonPart(Vector3.new(len, thickY, 0.045), col, model, trans, startCF, nil, true)
			table.insert(haloMiniFeathers, {
				part = feather,
				side = side,
				index = j,
				length = len,
				fanAngle = math.rad(lerp(38, -24, k)),
				sweep = math.rad(20 + j * 4)
			})
		end
	end

	task.delay(0.18, function()
		if model.Parent then
			for _, tr in ipairs(trails) do
				tr.Enabled = true
			end
		end
	end)

	haloRuntime = {
		model = model,
		spawnTime = os.clock(),
		currentPos = startPos,
		currentYaw = startYaw,
		center = center,
		light = haloLight,
		mainRing = mainRing,
		innerRing = innerRing,
		auraRing = auraRing,
		starSquareA = starSquareA,
		starSquareB = starSquareB,
		coreDiamond = coreDiamond,
		coreAura = coreAura,
		gyroRingA = gyroRingA,
		gyroRingB = gyroRingB,
		rays = rays,
		crystals = crystals,
		wisps = wisps,
		miniFeathers = haloMiniFeathers,
	}
end

-- ==========================================
-- SPAWN / DESTROY WINGS (130 FEATHERS + BIRD FLIGHT)
-- ==========================================
local function destroyWings()
	if wingsRuntime then
		if wingsRuntime.model and wingsRuntime.model.Parent then
			wingsRuntime.model:Destroy()
		end
		wingsRuntime = nil
	end
end

local function spawnWings()
	destroyWings()
	if not currentCharacter or not currentCharacter:IsDescendantOf(workspace) or not currentTorso then
		return
	end

	local theme = getActiveTheme()
	local wingStartCF = currentTorso.CFrame

	local model = Instance.new("Model")
	model.Name = "MimiHub_Wings_" .. player.Name
	model.Parent = workspace

	local backCrestCore = createNeonPart(Vector3.new(0.32, 0.45, 0.14) * WING_SCALE, theme.white, model, 0, wingStartCF, nil, true)
	local backCrestFrame = createNeonPart(Vector3.new(0.46, 0.62, 0.10) * WING_SCALE, theme.main, model, 0.25, wingStartCF, nil, true)
	local backCrestRing = createRing(model, 0.42 * WING_SCALE, 0.04 * WING_SCALE, 12, theme.warm, 0.18, wingStartCF)

	local backLight = Instance.new("PointLight")
	backLight.Color = theme.main
	backLight.Brightness = 0
	backLight.Range = 16
	backLight.Parent = backCrestCore

	local trails = {}
	local upperWings = {}

	for _, side in ipairs({-1, 1}) do
		local wing = {
			side = side,
			arm1Len = 1.72 * WING_SCALE,
			arm2Len = 2.25 * WING_SCALE,
			primaries = {},
			secondaries = {},
			coverts = {},
			crystals = {},
		}

		wing.bone1 = createNeonPart(Vector3.new(wing.arm1Len * 1.08, 0.17 * WING_SCALE, 0.13 * WING_SCALE), theme.main, model, 0.04, wingStartCF, nil, true)
		wing.bone2 = createNeonPart(Vector3.new(wing.arm2Len * 1.05, 0.14 * WING_SCALE, 0.11 * WING_SCALE), theme.main, model, 0.06, wingStartCF, nil, true)
		wing.elbowGem = createNeonPart(Vector3.new(0.25, 0.25, 0.25) * WING_SCALE, theme.white, model, 0, wingStartCF)

		local wingSparks = Instance.new("ParticleEmitter")
		wingSparks.Color = ColorSequence.new(theme.white, theme.main)
		wingSparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.06),
			NumberSequenceKeypoint.new(0.4, 0.22),
			NumberSequenceKeypoint.new(1, 0)
		})
		wingSparks.Transparency = NumberSequence.new(0.15, 1)
		wingSparks.Lifetime = NumberRange.new(1.0, 1.8)
		wingSparks.Rate = 12
		wingSparks.Speed = NumberRange.new(0.3, 1.1)
		wingSparks.Acceleration = Vector3.new(0, -1.2, 0)
		wingSparks.SpreadAngle = Vector2.new(180, 180)
		wingSparks.LightEmission = 1
		wingSparks.LightInfluence = 0
		wingSparks.Parent = wing.elbowGem
		wing.sparks = wingSparks

		addFeatherFan(wing.primaries, model, wingStartCF, {
			arm = 1, count = 7,
			tStart = 0.12, tEnd = 0.96,
			lenStart = 1.65, lenEnd = 2.90,
			wStart = 0.30, wEnd = 0.38,
			angStart = -84, angEnd = -49,
			transStart = 0.08, transEnd = 0.03,
			thickness = 0.055, zBase = 0.015, pitchDeg = 9,
			colorA = theme.white, colorB = theme.glint
		})
		addFeatherFan(wing.primaries, model, wingStartCF, {
			arm = 2, count = 11,
			tStart = 0.08, tEnd = 1.00,
			lenStart = 3.00, lenEnd = 4.05,
			wStart = 0.38, wEnd = 0.27,
			angStart = -45, angEnd = 8,
			transStart = 0.03, transEnd = 0.02,
			thickness = 0.055, zBase = 0.02, pitchDeg = 10,
			colorA = theme.white, colorB = theme.glint,
			tipAccent = true, markLastAsTip = true
		})

		addFeatherFan(wing.secondaries, model, wingStartCF, {
			arm = 1, count = 5,
			tStart = 0.15, tEnd = 0.95,
			lenStart = 1.25, lenEnd = 2.15,
			wStart = 0.29, wEnd = 0.34,
			angStart = -76, angEnd = -44,
			transStart = 0.10, transEnd = 0.05,
			thickness = 0.06, zBase = 0.09, pitchDeg = 12, sweepBiasDeg = 3,
			colorA = theme.main, colorB = theme.white
		})
		addFeatherFan(wing.secondaries, model, wingStartCF, {
			arm = 2, count = 8,
			tStart = 0.10, tEnd = 0.94,
			lenStart = 2.25, lenEnd = 2.75,
			wStart = 0.34, wEnd = 0.25,
			angStart = -40, angEnd = 4,
			transStart = 0.05, transEnd = 0.08,
			thickness = 0.06, zBase = 0.095, pitchDeg = 12, sweepBiasDeg = 3,
			colorA = theme.white, colorB = theme.main
		})

		addFeatherFan(wing.coverts, model, wingStartCF, {
			arm = 1, count = 4,
			tStart = 0.18, tEnd = 0.94,
			lenStart = 0.85, lenEnd = 1.35,
			wStart = 0.26, wEnd = 0.30,
			angStart = -68, angEnd = -38,
			transStart = 0.12, transEnd = 0.06,
			thickness = 0.065, zBase = 0.16, pitchDeg = 15, sweepBiasDeg = 6,
			colorA = theme.warm, colorB = theme.main
		})
		addFeatherFan(wing.coverts, model, wingStartCF, {
			arm = 2, count = 6,
			tStart = 0.12, tEnd = 0.88,
			lenStart = 1.40, lenEnd = 1.55,
			wStart = 0.29, wEnd = 0.22,
			angStart = -34, angEnd = 0,
			transStart = 0.06, transEnd = 0.12,
			thickness = 0.065, zBase = 0.165, pitchDeg = 15, sweepBiasDeg = 6,
			colorA = theme.main, colorB = theme.warm
		})

		for i = 1, 3 do
			local sz = (0.17 - i * 0.02) * WING_SCALE
			local col = (i == 2) and theme.glint or theme.main
			local gem = createNeonPart(Vector3.new(sz, sz, sz), col, model, 0.05, wingStartCF)
			table.insert(wing.crystals, {part = gem, t = 0.26 + (i - 1) * 0.34, index = i})
		end

		wing.tipNode = createNeonPart(Vector3.new(0.1, 0.1, 0.1), theme.white, model, 1, wingStartCF)
		table.insert(trails, attachTrail(wing.tipNode, theme.glint, theme.main, 0.16 * WING_SCALE, 0.55))

		table.insert(upperWings, wing)
	end

	local lowerWings = {}
	for _, side in ipairs({-1, 1}) do
		local lw = {
			side = side,
			armLen = 1.32 * WING_SCALE,
			primaries = {},
			coverts = {}
		}
		lw.bone = createNeonPart(Vector3.new(lw.armLen * 1.08, 0.11 * WING_SCALE, 0.09 * WING_SCALE), theme.warm, model, 0.10, wingStartCF, nil, true)

		addFeatherFan(lw.primaries, model, wingStartCF, {
			arm = 1, count = 11,
			tStart = 0.10, tEnd = 1.00,
			lenStart = 1.15, lenEnd = 2.40,
			wStart = 0.24, wEnd = 0.22,
			angStart = -76, angEnd = -4,
			transStart = 0.12, transEnd = 0.05,
			thickness = 0.05, zBase = 0.015, pitchDeg = 8,
			colorA = theme.white, colorB = theme.glint,
			tipAccent = true
		})

		addFeatherFan(lw.coverts, model, wingStartCF, {
			arm = 1, count = 7,
			tStart = 0.14, tEnd = 0.94,
			lenStart = 0.72, lenEnd = 1.40,
			wStart = 0.22, wEnd = 0.20,
			angStart = -68, angEnd = -10,
			transStart = 0.14, transEnd = 0.08,
			thickness = 0.055, zBase = 0.085, pitchDeg = 12, sweepBiasDeg = 4,
			colorA = theme.main, colorB = theme.warm
		})

		table.insert(lowerWings, lw)
	end

	task.delay(0.18, function()
		if model.Parent then
			for _, tr in ipairs(trails) do
				tr.Enabled = true
			end
		end
	end)

	wingsRuntime = {
		model = model,
		spawnTime = os.clock(),
		backCrestCore = backCrestCore,
		backCrestFrame = backCrestFrame,
		backCrestRing = backCrestRing,
		backLight = backLight,
		upperWings = upperWings,
		lowerWings = lowerWings,
	}
end

local function applyVisualsState(forceRespawn)
	if config.halo then
		if forceRespawn or not haloRuntime or not haloRuntime.model.Parent then
			spawnHalo()
		end
	else
		destroyHalo()
	end

	if config.wings then
		if forceRespawn or not wingsRuntime or not wingsRuntime.model.Parent then
			spawnWings()
		end
	else
		destroyWings()
	end
end

local function applyAllStates(forceVisualRespawn)
	applyNoclipState()
	applyFlyState()
	applySpeedState()
	applyEspState()
	applyVisualsState(forceVisualRespawn)
end

-- ==========================================
-- CHARACTER BINDING
-- ==========================================
local function disconnectCharacterConns()
	if stateConn then
		stateConn:Disconnect()
		stateConn = nil
	end
	if charDescAddedConn then
		charDescAddedConn:Disconnect()
		charDescAddedConn = nil
	end
	if charDescRemovingConn then
		charDescRemovingConn:Disconnect()
		charDescRemovingConn = nil
	end
end

local function onCharacterAdded(character)
	destroyHalo()
	destroyWings()
	disableFly()
	restoreNoclipCollisions()
	disconnectCharacterConns()
	table.clear(cachedCharParts)

	local waited = 0
	while not character:IsDescendantOf(workspace) and waited < 5 do
		waited += task.wait()
	end
	if not character:IsDescendantOf(workspace) then return end

	local anchor = character:FindFirstChild("Head")
		or character:WaitForChild("Head", 3)
		or character:WaitForChild("HumanoidRootPart", 3)
	if not anchor then return end

	currentCharacter = character
	currentAnchor = anchor
	currentTorso = character:FindFirstChild("UpperTorso")
		or character:FindFirstChild("Torso")
		or character:FindFirstChild("HumanoidRootPart")
		or anchor
	currentRoot = character:FindFirstChild("HumanoidRootPart") or currentTorso
	currentHumanoid = character:FindFirstChildOfClass("Humanoid")
	currentExtraY = (anchor.Name == "HumanoidRootPart") and 1.5 or 0

	for _, desc in ipairs(character:GetDescendants()) do
		if desc:IsA("BasePart") then
			table.insert(cachedCharParts, desc)
		end
	end

	charDescAddedConn = character.DescendantAdded:Connect(function(desc)
		if desc:IsA("BasePart") then
			table.insert(cachedCharParts, desc)
			if config.noclip and desc.CanCollide then
				if originalCollide[desc] == nil then
					originalCollide[desc] = true
				end
				desc.CanCollide = false
			end
		end
	end)

	charDescRemovingConn = character.DescendantRemoving:Connect(function(desc)
		if desc:IsA("BasePart") then
			originalCollide[desc] = nil
			local idx = table.find(cachedCharParts, desc)
			if idx then
				table.remove(cachedCharParts, idx)
			end
		end
	end)

	if currentHumanoid then
		stateConn = currentHumanoid.StateChanged:Connect(function(_, newState)
			if newState == Enum.HumanoidStateType.Jumping and wingsRuntime then
				birdPhase = 0.15
				for _, w in ipairs(wingsRuntime.upperWings) do
					if w.sparks then
						w.sparks:Emit(14)
					end
				end
			end
		end)
	end

	applyAllStates(true)
end

-- ==========================================
-- PERSISTENT CONFIG SAVE / LOAD / RESET
-- ==========================================
local CONFIG_FILE = "MimiHub_Config.json"
local LEGACY_CONFIG_PATH = "MimiHub/config.json"

local mainFrame
local currentTab = "Main"

local function applyLoadedData(data)
	config.noclip = data.noclip == true
	config.fly = data.fly == true
	config.speed2x = data.speed2x == true
	config.esp = data.esp == true
	config.autoAim = data.autoAim == true
	if data.aimMode == "Shot" or data.aimMode == "Sniper" then
		config.aimMode = data.aimMode
	else
		config.aimMode = "Sniper"
	end
	config.halo = data.halo == true
	config.wings = data.wings == true
	config.autoSave = data.autoSave == true
	if type(data.theme) == "string" and THEMES[data.theme] then
		config.theme = data.theme
	else
		config.theme = "Heavenly"
	end
	if data.tab == "Main" or data.tab == "Visuals" or data.tab == "Settings" then
		config.tab = data.tab
		currentTab = data.tab
	end
	if type(data.posXScale) == "number" and type(data.posXOffset) == "number"
		and type(data.posYScale) == "number" and type(data.posYOffset) == "number" then
		config.posXScale = data.posXScale
		config.posXOffset = data.posXOffset
		config.posYScale = data.posYScale
		config.posYOffset = data.posYOffset
		if mainFrame then
			mainFrame.Position = UDim2.new(config.posXScale, config.posXOffset, config.posYScale, config.posYOffset)
		end
	end
end

local function decodeConfigJson(raw)
	if type(raw) ~= "string" or #raw == 0 then
		return nil
	end
	local ok, decoded = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if ok and type(decoded) == "table" then
		return decoded
	end
	return nil
end

local function readConfigFileSafe(path)
	local fsRead = getEnvFunc("readfile")
	if not fsRead then return nil end

	local fsIsFile = getEnvFunc("isfile")
	if fsIsFile then
		local okExists, exists = pcall(fsIsFile, path)
		if not okExists or not exists then
			return nil
		end
	end

	local okRead, content = pcall(fsRead, path)
	if okRead and type(content) == "string" and #content > 0 then
		return content
	end
	return nil
end

local function loadSavedConfig()
	local rawFile = readConfigFileSafe(CONFIG_FILE) or readConfigFileSafe(LEGACY_CONFIG_PATH)
	if rawFile then
		local decoded = decodeConfigJson(rawFile)
		if decoded then
			applyLoadedData(decoded)
			return true, "Loaded from file (" .. CONFIG_FILE .. ")"
		end
	end

	local remote = ReplicatedStorage:FindFirstChild("MimiHub_ConfigRemote")
	if remote and remote:IsA("RemoteFunction") then
		local ok, rawRemote = pcall(function()
			return remote:InvokeServer("Load")
		end)
		if ok then
			local decoded = type(rawRemote) == "table" and rawRemote or decodeConfigJson(rawRemote)
			if decoded then
				applyLoadedData(decoded)
				return true, "Loaded from DataStore"
			end
		end
	end

	local envDecoded = decodeConfigJson(sharedEnv.MimiHub_SavedConfig)
	if envDecoded then
		applyLoadedData(envDecoded)
		return true, "Loaded from session"
	end

	local attrDecoded = decodeConfigJson(player:GetAttribute("MimiHub_Config"))
	if attrDecoded then
		applyLoadedData(attrDecoded)
		return true, "Loaded from session"
	end

	return false, "No saved config found"
end

local function saveCurrentConfig()
	if mainFrame then
		config.posXScale = mainFrame.Position.X.Scale
		config.posXOffset = mainFrame.Position.X.Offset
		config.posYScale = mainFrame.Position.Y.Scale
		config.posYOffset = mainFrame.Position.Y.Offset
	end
	config.tab = currentTab

	local payload = {
		noclip = config.noclip,
		fly = config.fly,
		speed2x = config.speed2x,
		esp = config.esp,
		autoAim = config.autoAim,
		aimMode = config.aimMode,
		halo = config.halo,
		wings = config.wings,
		theme = config.theme,
		autoSave = config.autoSave,
		tab = config.tab,
		posXScale = config.posXScale,
		posXOffset = config.posXOffset,
		posYScale = config.posYScale,
		posYOffset = config.posYOffset,
	}

	local okEncode, encoded = pcall(function()
		return HttpService:JSONEncode(payload)
	end)
	if not okEncode or type(encoded) ~= "string" then
		return false, "JSON encode error"
	end

	sharedEnv.MimiHub_SavedConfig = encoded
	player:SetAttribute("MimiHub_Config", encoded)

	local fsWrite = getEnvFunc("writefile")
	if fsWrite then
		local okWrite = pcall(fsWrite, CONFIG_FILE, encoded)
		if okWrite then
			local verified = readConfigFileSafe(CONFIG_FILE)
			if verified and #verified > 0 then
				return true, "Saved to file (" .. CONFIG_FILE .. ")"
			end
			return true, "Saved to file!"
		else
			return false, "File write failed (saved in session)"
		end
	end

	local remote = ReplicatedStorage:FindFirstChild("MimiHub_ConfigRemote")
	if remote and remote:IsA("RemoteFunction") then
		local okRemote = pcall(function()
			return remote:InvokeServer("Save", encoded)
		end)
		if okRemote then
			return true, "Saved to DataStore!"
		end
	end

	return true, "Session only (no file API in Studio)"
end

local function resetConfigToDefaults()
	config.noclip = false
	config.fly = false
	config.speed2x = false
	config.esp = false
	config.autoAim = false
	config.aimMode = "Sniper"
	config.halo = false
	config.wings = false
	config.theme = "Heavenly"
	config.autoSave = false
	config.tab = "Main"
	config.posXScale = 0.5
	config.posXOffset = -300
	config.posYScale = 0.5
	config.posYOffset = -225

	if mainFrame then
		mainFrame.Position = UDim2.new(0.5, -300, 0.5, -225)
	end

	sharedEnv.MimiHub_SavedConfig = nil
	player:SetAttribute("MimiHub_Config", nil)

	local fsDel = getEnvFunc("delfile")
	local fsIsFile = getEnvFunc("isfile")
	if fsDel then
		for _, path in ipairs({CONFIG_FILE, LEGACY_CONFIG_PATH}) do
			pcall(function()
				if not fsIsFile or fsIsFile(path) then
					fsDel(path)
				end
			end)
		end
	else
		saveCurrentConfig()
	end

	applyAllStates(true)
	return true, "Config reset to defaults"
end

-- ==========================================
-- GUI: MIMI HUB
-- ==========================================
local playerGui = player:WaitForChild("PlayerGui")
local oldGui = playerGui:FindFirstChild("MimiHubGUI")
if oldGui then oldGui:Destroy() end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "MimiHubGUI"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

espGuiContainer = Instance.new("Folder")
espGuiContainer.Name = "ESP_Tags"
espGuiContainer.Parent = screenGui

local UI_WALL = Color3.fromRGB(16, 18, 24)
local UI_WHITE = Color3.fromRGB(255, 255, 255)
local UI_SOFT = Color3.fromRGB(220, 224, 232)
local UI_DARK_TEXT = Color3.fromRGB(20, 22, 28)

local function addCorner(obj, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = obj
end

local function addStroke(obj, color, thickness, trans)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 1
	s.Transparency = trans or 0
	s.Parent = obj
	return s
end

-- Main semi-transparent wall window
mainFrame = Instance.new("Frame")
mainFrame.Name = "MainFrame"
mainFrame.Size = UDim2.fromOffset(600, 450)
mainFrame.Position = UDim2.new(0.5, -300, 0.5, -225)
mainFrame.BackgroundColor3 = UI_WALL
mainFrame.BackgroundTransparency = 0.28
mainFrame.BorderSizePixel = 0
mainFrame.Parent = screenGui
addCorner(mainFrame, 14)
addStroke(mainFrame, UI_WHITE, 1.4, 0.2)

-- Minimized pill button
local openPill = Instance.new("TextButton")
openPill.Name = "OpenPill"
openPill.Size = UDim2.fromOffset(130, 34)
openPill.Position = UDim2.new(0, 16, 0, 16)
openPill.BackgroundColor3 = UI_WALL
openPill.BackgroundTransparency = 0.28
openPill.Text = "MIMI HUB"
openPill.Font = Enum.Font.GothamBold
openPill.TextSize = 14
openPill.TextColor3 = UI_WHITE
openPill.Visible = false
openPill.Parent = screenGui
addCorner(openPill, 8)
addStroke(openPill, UI_WHITE, 1.2, 0.2)

-- Top header bar
local topBar = Instance.new("Frame")
topBar.Size = UDim2.new(1, 0, 0, 68)
topBar.BackgroundColor3 = UI_WHITE
topBar.BackgroundTransparency = 0.92
topBar.BorderSizePixel = 0
topBar.Parent = mainFrame
addCorner(topBar, 14)

local topDivider = Instance.new("Frame")
topDivider.Size = UDim2.new(1, 0, 0, 1)
topDivider.Position = UDim2.new(0, 0, 1, -1)
topDivider.BackgroundColor3 = UI_WHITE
topDivider.BackgroundTransparency = 0.65
topDivider.BorderSizePixel = 0
topDivider.Parent = topBar

-- Top-left brand
local brandTitle = Instance.new("TextLabel")
brandTitle.Size = UDim2.fromOffset(140, 24)
brandTitle.Position = UDim2.fromOffset(16, 12)
brandTitle.BackgroundTransparency = 1
brandTitle.Text = "MIMI HUB"
brandTitle.Font = Enum.Font.GothamBlack
brandTitle.TextSize = 18
brandTitle.TextColor3 = UI_WHITE
brandTitle.TextXAlignment = Enum.TextXAlignment.Left
brandTitle.Parent = topBar

local brandSub = Instance.new("TextLabel")
brandSub.Size = UDim2.fromOffset(140, 16)
brandSub.Position = UDim2.fromOffset(16, 37)
brandSub.BackgroundTransparency = 1
brandSub.Text = "ALL GAME"
brandSub.Font = Enum.Font.GothamBold
brandSub.TextSize = 11
brandSub.TextColor3 = UI_SOFT
brandSub.TextXAlignment = Enum.TextXAlignment.Left
brandSub.Parent = topBar

-- Top-center Info
local infoBlock = Instance.new("Frame")
infoBlock.Size = UDim2.fromOffset(340, 54)
infoBlock.AnchorPoint = Vector2.new(0.5, 0.5)
infoBlock.Position = UDim2.new(0.54, 0, 0.5, 0)
infoBlock.BackgroundTransparency = 1
infoBlock.Parent = topBar

local pingLabel = Instance.new("TextLabel")
pingLabel.Size = UDim2.fromOffset(96, 22)
pingLabel.Position = UDim2.new(0, 0, 0, 6)
pingLabel.BackgroundTransparency = 1
pingLabel.Text = "PING: --"
pingLabel.Font = Enum.Font.GothamBold
pingLabel.TextSize = 12
pingLabel.TextColor3 = UI_WHITE
pingLabel.TextXAlignment = Enum.TextXAlignment.Right
pingLabel.Parent = infoBlock

local nameLabel = Instance.new("TextLabel")
nameLabel.Size = UDim2.fromOffset(142, 22)
nameLabel.AnchorPoint = Vector2.new(0.5, 0)
nameLabel.Position = UDim2.new(0.5, 0, 0, 5)
nameLabel.BackgroundTransparency = 1
nameLabel.Text = player.Name
nameLabel.Font = Enum.Font.GothamBlack
nameLabel.TextSize = 14
nameLabel.TextColor3 = UI_WHITE
nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
nameLabel.Parent = infoBlock

local fpsLabel = Instance.new("TextLabel")
fpsLabel.Size = UDim2.fromOffset(96, 22)
fpsLabel.Position = UDim2.new(1, -96, 0, 6)
fpsLabel.BackgroundTransparency = 1
fpsLabel.Text = "FPS: --"
fpsLabel.Font = Enum.Font.GothamBold
fpsLabel.TextSize = 12
fpsLabel.TextColor3 = UI_WHITE
fpsLabel.TextXAlignment = Enum.TextXAlignment.Left
fpsLabel.Parent = infoBlock

local countryLabel = Instance.new("TextLabel")
countryLabel.Size = UDim2.new(1, 0, 0, 18)
countryLabel.Position = UDim2.new(0, 0, 0, 30)
countryLabel.BackgroundTransparency = 1
countryLabel.Text = "Country: Detecting..."
countryLabel.Font = Enum.Font.GothamMedium
countryLabel.TextSize = 11
countryLabel.TextColor3 = UI_SOFT
countryLabel.Parent = infoBlock

-- Minimize button
local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.fromOffset(28, 28)
minBtn.Position = UDim2.new(1, -40, 0.5, -14)
minBtn.BackgroundColor3 = UI_WHITE
minBtn.BackgroundTransparency = 0.85
minBtn.Text = "-"
minBtn.Font = Enum.Font.GothamBold
minBtn.TextSize = 16
minBtn.TextColor3 = UI_WHITE
minBtn.Parent = topBar
addCorner(minBtn, 7)
addStroke(minBtn, UI_WHITE, 1, 0.5)

-- Left sidebar
local sideBar = Instance.new("Frame")
sideBar.Size = UDim2.new(0, 148, 1, -68)
sideBar.Position = UDim2.new(0, 0, 0, 68)
sideBar.BackgroundColor3 = UI_WHITE
sideBar.BackgroundTransparency = 0.94
sideBar.BorderSizePixel = 0
sideBar.Parent = mainFrame

local sideDivider = Instance.new("Frame")
sideDivider.Size = UDim2.new(0, 1, 1, 0)
sideDivider.Position = UDim2.new(1, -1, 0, 0)
sideDivider.BackgroundColor3 = UI_WHITE
sideDivider.BackgroundTransparency = 0.65
sideDivider.BorderSizePixel = 0
sideDivider.Parent = sideBar

local function createTabButton(text, yOffset)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -24, 0, 40)
	btn.Position = UDim2.fromOffset(12, yOffset)
	btn.BackgroundColor3 = UI_WHITE
	btn.BackgroundTransparency = 0.9
	btn.Text = text
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 14
	btn.TextColor3 = UI_SOFT
	btn.AutoButtonColor = false
	btn.Parent = sideBar
	addCorner(btn, 8)
	local stroke = addStroke(btn, UI_WHITE, 1.2, 0.85)
	return btn, stroke
end

local mainTabBtn, mainTabStroke = createTabButton("Main", 16)
local visualsTabBtn, visualsTabStroke = createTabButton("Visuals", 66)
local settingsTabBtn, settingsTabStroke = createTabButton("Settings", 116)

local hintLabel = Instance.new("TextLabel")
hintLabel.Size = UDim2.new(1, -16, 0, 28)
hintLabel.Position = UDim2.new(0, 8, 1, -36)
hintLabel.BackgroundTransparency = 1
hintLabel.Text = "RightShift - Hide"
hintLabel.Font = Enum.Font.Gotham
hintLabel.TextSize = 11
hintLabel.TextColor3 = UI_SOFT
hintLabel.Parent = sideBar

-- Right content area
local contentArea = Instance.new("Frame")
contentArea.Size = UDim2.new(1, -148, 1, -68)
contentArea.Position = UDim2.new(0, 148, 0, 68)
contentArea.BackgroundTransparency = 1
contentArea.Parent = mainFrame

local function createPageHeader(parent, text)
	local h = Instance.new("TextLabel")
	h.Size = UDim2.new(1, -32, 0, 22)
	h.Position = UDim2.fromOffset(16, 12)
	h.BackgroundTransparency = 1
	h.Text = text
	h.Font = Enum.Font.GothamBold
	h.TextSize = 16
	h.TextColor3 = UI_WHITE
	h.TextXAlignment = Enum.TextXAlignment.Left
	h.Parent = parent
	return h
end

local function createToggleCard(parent, title, subtitle, yOffset, onToggle, heightOverride)
	local cardHeight = heightOverride or 48
	local card = Instance.new("TextButton")
	card.Size = UDim2.new(1, -32, 0, cardHeight)
	card.Position = UDim2.fromOffset(16, yOffset)
	card.BackgroundColor3 = UI_WHITE
	card.BackgroundTransparency = 0.88
	card.Text = ""
	card.AutoButtonColor = false
	card.Parent = parent
	addCorner(card, 10)
	local cardStroke = addStroke(card, UI_WHITE, 1.2, 0.65)

	local tLabel = Instance.new("TextLabel")
	tLabel.Size = UDim2.new(1, -90, 0, 18)
	tLabel.Position = UDim2.fromOffset(14, cardHeight <= 50 and 6 or 8)
	tLabel.BackgroundTransparency = 1
	tLabel.Text = title
	tLabel.Font = Enum.Font.GothamBold
	tLabel.TextSize = 14
	tLabel.TextColor3 = UI_WHITE
	tLabel.TextXAlignment = Enum.TextXAlignment.Left
	tLabel.Parent = card

	local sLabel = Instance.new("TextLabel")
	sLabel.Size = UDim2.new(1, -90, 0, 15)
	sLabel.Position = UDim2.fromOffset(14, cardHeight <= 50 and 26 or 30)
	sLabel.BackgroundTransparency = 1
	sLabel.Text = subtitle
	sLabel.Font = Enum.Font.Gotham
	sLabel.TextSize = 10
	sLabel.TextColor3 = UI_SOFT
	sLabel.TextXAlignment = Enum.TextXAlignment.Left
	sLabel.Parent = card

	local pill = Instance.new("Frame")
	pill.Size = UDim2.fromOffset(48, 24)
	pill.Position = UDim2.new(1, -62, 0.5, -12)
	pill.BackgroundColor3 = UI_WHITE
	pill.BackgroundTransparency = 0.78
	pill.BorderSizePixel = 0
	pill.Parent = card
	addCorner(pill, 12)
	addStroke(pill, UI_WHITE, 1, 0.35)

	local knob = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(18, 18)
	knob.Position = UDim2.fromOffset(3, 3)
	knob.BackgroundColor3 = UI_WHITE
	knob.BorderSizePixel = 0
	knob.Parent = pill
	addCorner(knob, 9)

	local function setVisual(state)
		TweenService:Create(pill, TweenInfo.new(0.18), {
			BackgroundTransparency = state and 0.05 or 0.78
		}):Play()
		TweenService:Create(knob, TweenInfo.new(0.18), {
			Position = state and UDim2.fromOffset(27, 3) or UDim2.fromOffset(3, 3),
			BackgroundColor3 = state and UI_DARK_TEXT or UI_WHITE
		}):Play()
		TweenService:Create(cardStroke, TweenInfo.new(0.18), {
			Transparency = state and 0.1 or 0.65
		}):Play()
		TweenService:Create(card, TweenInfo.new(0.18), {
			BackgroundTransparency = state and 0.80 or 0.88
		}):Play()
	end

	card.MouseButton1Click:Connect(function()
		onToggle()
	end)

	return setVisual
end

local refreshUI
local cfgStatus

local function maybeAutoSave()
	if config.autoSave then
		local _, msg = saveCurrentConfig()
		if cfgStatus then
			cfgStatus.Text = "Status: Auto-saved (" .. msg .. ")"
		end
	end
end

-- PAGE 1: MAIN (Scrolling Frame для идеального умещения элементов)
local mainPage = Instance.new("ScrollingFrame")
mainPage.Size = UDim2.fromScale(1, 1)
mainPage.BackgroundTransparency = 1
mainPage.BorderSizePixel = 0
mainPage.ScrollBarThickness = 4
mainPage.ScrollBarImageColor3 = UI_WHITE
mainPage.ScrollBarImageTransparency = 0.5
mainPage.CanvasSize = UDim2.new(0, 0, 0, 440)
mainPage.Parent = contentArea
createPageHeader(mainPage, "Main")

local updateNoclipUI = createToggleCard(
	mainPage,
	"Noclip",
	"Walk through walls and solid objects",
	38,
	function()
		config.noclip = not config.noclip
		refreshUI()
		applyNoclipState()
		maybeAutoSave()
	end,
	48
)

local updateFlyUI = createToggleCard(
	mainPage,
	"Fly",
	"Free flight using camera direction",
	92,
	function()
		config.fly = not config.fly
		refreshUI()
		applyFlyState()
		maybeAutoSave()
	end,
	48
)

local updateSpeed2xUI = createToggleCard(
	mainPage,
	"2x Speed (All Scripts)",
	"Doubles move speed, fly velocity & script animations",
	146,
	function()
		config.speed2x = not config.speed2x
		refreshUI()
		applySpeedState()
		maybeAutoSave()
	end,
	48
)

local updateEspUI = createToggleCard(
	mainPage,
	"ESP",
	"White highlight and distance tags on all players",
	200,
	function()
		config.esp = not config.esp
		refreshUI()
		applyEspState()
		maybeAutoSave()
	end,
	48
)

local updateAutoAimUI = createToggleCard(
	mainPage,
	"Auto Aim",
	"Hold Right Click to lock cursor onto target",
	254,
	function()
		config.autoAim = not config.autoAim
		refreshUI()
		maybeAutoSave()
	end,
	48
)

-- Auto Aim mode buttons
local aimModesRow = Instance.new("Frame")
aimModesRow.Size = UDim2.new(1, -32, 0, 38)
aimModesRow.Position = UDim2.fromOffset(16, 308)
aimModesRow.BackgroundTransparency = 1
aimModesRow.Parent = mainPage

local function createAimModeBtn(text, subtext, isRight)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0.5, -5, 1, 0)
	btn.Position = isRight and UDim2.new(0.5, 5, 0, 0) or UDim2.new(0, 0, 0, 0)
	btn.BackgroundColor3 = UI_WHITE
	btn.BackgroundTransparency = 0.88
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.Parent = aimModesRow
	addCorner(btn, 9)
	local stroke = addStroke(btn, UI_WHITE, 1.2, 0.7)

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Size = UDim2.new(1, -16, 0, 18)
	titleLbl.Position = UDim2.fromOffset(10, 3)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Text = text
	titleLbl.Font = Enum.Font.GothamBold
	titleLbl.TextSize = 13
	titleLbl.TextColor3 = UI_WHITE
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.Parent = btn

	local subLbl = Instance.new("TextLabel")
	subLbl.Size = UDim2.new(1, -16, 0, 14)
	subLbl.Position = UDim2.fromOffset(10, 20)
	subLbl.BackgroundTransparency = 1
	subLbl.Text = subtext
	subLbl.Font = Enum.Font.Gotham
	subLbl.TextSize = 10
	subLbl.TextColor3 = UI_SOFT
	subLbl.TextXAlignment = Enum.TextXAlignment.Left
	subLbl.Parent = btn

	return {btn = btn, stroke = stroke, title = titleLbl, sub = subLbl}
end

local aimSniperBtn = createAimModeBtn("Aim Sniper", "Target: Head only (RMB)", false)
local aimShotBtn = createAimModeBtn("Aim Shot", "Target: Torso only (RMB)", true)

aimSniperBtn.btn.MouseButton1Click:Connect(function()
	config.aimMode = "Sniper"
	config.autoAim = true
	refreshUI()
	maybeAutoSave()
end)

aimShotBtn.btn.MouseButton1Click:Connect(function()
	config.aimMode = "Shot"
	config.autoAim = true
	refreshUI()
	maybeAutoSave()
end)

local mainControlsHint = Instance.new("TextLabel")
mainControlsHint.Size = UDim2.new(1, -32, 0, 22)
mainControlsHint.Position = UDim2.fromOffset(16, 354)
mainControlsHint.BackgroundTransparency = 1
mainControlsHint.Text = "Fly: WASD + Space / LeftCtrl  |  Auto Aim: Hold Right Mouse Button"
mainControlsHint.Font = Enum.Font.Gotham
mainControlsHint.TextSize = 11
mainControlsHint.TextColor3 = UI_SOFT
mainControlsHint.TextXAlignment = Enum.TextXAlignment.Left
mainControlsHint.Parent = mainPage

-- PAGE 2: VISUALS
local visualsPage = Instance.new("Frame")
visualsPage.Size = UDim2.fromScale(1, 1)
visualsPage.BackgroundTransparency = 1
visualsPage.Visible = false
visualsPage.Parent = contentArea
createPageHeader(visualsPage, "Visuals")

local updateHaloUI = createToggleCard(
	visualsPage,
	"Halo",
	"Detailed halo with astrolabe, rays, and stars",
	44,
	function()
		config.halo = not config.halo
		refreshUI()
		applyVisualsState(false)
		maybeAutoSave()
	end,
	58
)

local updateWingsUI = createToggleCard(
	visualsPage,
	"Wings",
	"130-feather seraphim wings with bird flight animation",
	112,
	function()
		config.wings = not config.wings
		refreshUI()
		applyVisualsState(false)
		maybeAutoSave()
	end,
	58
)

local themeHeader = Instance.new("TextLabel")
themeHeader.Size = UDim2.new(1, -32, 0, 20)
themeHeader.Position = UDim2.fromOffset(16, 184)
themeHeader.BackgroundTransparency = 1
themeHeader.Text = "Color Theme (Halo & Wings)"
themeHeader.Font = Enum.Font.GothamBold
themeHeader.TextSize = 13
themeHeader.TextColor3 = UI_WHITE
themeHeader.TextXAlignment = Enum.TextXAlignment.Left
themeHeader.Parent = visualsPage

local themeButtons = {}

for idx, themeKey in ipairs(THEME_ORDER) do
	local themeData = THEMES[themeKey]
	local col = (idx - 1) % 2
	local row = math.floor((idx - 1) / 2)

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0.5, -22, 0, 38)
	btn.Position = (col == 0)
		and UDim2.new(0, 16, 0, 212 + row * 46)
		or UDim2.new(0.5, 6, 0, 212 + row * 46)
	btn.BackgroundColor3 = UI_WHITE
	btn.BackgroundTransparency = 0.88
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.Parent = visualsPage
	addCorner(btn, 9)
	local stroke = addStroke(btn, UI_WHITE, 1.2, 0.7)

	local dot = Instance.new("Frame")
	dot.Size = UDim2.fromOffset(14, 14)
	dot.Position = UDim2.new(0, 12, 0.5, -7)
	dot.BackgroundColor3 = themeData.dot
	dot.BorderSizePixel = 0
	dot.Parent = btn
	addCorner(dot, 7)
	addStroke(dot, UI_WHITE, 1, 0.35)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -38, 1, 0)
	lbl.Position = UDim2.fromOffset(34, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = themeData.name
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 13
	lbl.TextColor3 = UI_WHITE
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = btn

	btn.MouseButton1Click:Connect(function()
		if config.theme ~= themeKey then
			config.theme = themeKey
			if refreshUI then refreshUI() end
			applyVisualsState(true)
			maybeAutoSave()
		end
	end)

	themeButtons[themeKey] = {button = btn, stroke = stroke, label = lbl}
end

-- PAGE 3: SETTINGS
local settingsPage = Instance.new("Frame")
settingsPage.Size = UDim2.fromScale(1, 1)
settingsPage.BackgroundTransparency = 1
settingsPage.Visible = false
settingsPage.Parent = contentArea
createPageHeader(settingsPage, "Settings - Configs")

local cfgCard = Instance.new("Frame")
cfgCard.Size = UDim2.new(1, -32, 0, 162)
cfgCard.Position = UDim2.fromOffset(16, 44)
cfgCard.BackgroundColor3 = UI_WHITE
cfgCard.BackgroundTransparency = 0.88
cfgCard.BorderSizePixel = 0
cfgCard.Parent = settingsPage
addCorner(cfgCard, 10)
addStroke(cfgCard, UI_WHITE, 1.1, 0.6)

local cfgDesc = Instance.new("TextLabel")
cfgDesc.Size = UDim2.new(1, -24, 0, 32)
cfgDesc.Position = UDim2.fromOffset(12, 8)
cfgDesc.BackgroundTransparency = 1
cfgDesc.Text = "Save all active settings and visuals. They will auto-load identically on next game launch."
cfgDesc.Font = Enum.Font.Gotham
cfgDesc.TextSize = 12
cfgDesc.TextColor3 = UI_SOFT
cfgDesc.TextWrapped = true
cfgDesc.TextXAlignment = Enum.TextXAlignment.Left
cfgDesc.Parent = cfgCard

local cfgPreview = Instance.new("TextLabel")
cfgPreview.Size = UDim2.new(1, -24, 0, 74)
cfgPreview.Position = UDim2.fromOffset(12, 46)
cfgPreview.BackgroundTransparency = 1
cfgPreview.Text = ""
cfgPreview.Font = Enum.Font.GothamBold
cfgPreview.TextSize = 12
cfgPreview.TextColor3 = UI_WHITE
cfgPreview.TextXAlignment = Enum.TextXAlignment.Left
cfgPreview.TextYAlignment = Enum.TextYAlignment.Top
cfgPreview.Parent = cfgCard

cfgStatus = Instance.new("TextLabel")
cfgStatus.Size = UDim2.new(1, -24, 0, 22)
cfgStatus.Position = UDim2.fromOffset(12, 130)
cfgStatus.BackgroundTransparency = 1
cfgStatus.Text = "Status: Ready"
cfgStatus.Font = Enum.Font.GothamMedium
cfgStatus.TextSize = 12
cfgStatus.TextColor3 = UI_WHITE
cfgStatus.TextXAlignment = Enum.TextXAlignment.Left
cfgStatus.TextTruncate = Enum.TextTruncate.AtEnd
cfgStatus.Parent = cfgCard

local updateAutoSaveUI = createToggleCard(
	settingsPage,
	"Auto-Save Config",
	"Automatically save every change and on exit",
	216,
	function()
		config.autoSave = not config.autoSave
		refreshUI()
		local _, msg = saveCurrentConfig()
		cfgStatus.Text = "Status: " .. msg
	end,
	52
)

local btnRow = Instance.new("Frame")
btnRow.Size = UDim2.new(1, -32, 0, 42)
btnRow.Position = UDim2.fromOffset(16, 280)
btnRow.BackgroundTransparency = 1
btnRow.Parent = settingsPage

local saveConfigBtn = Instance.new("TextButton")
saveConfigBtn.Size = UDim2.new(0.38, -6, 1, 0)
saveConfigBtn.Position = UDim2.new(0, 0, 0, 0)
saveConfigBtn.BackgroundColor3 = UI_WHITE
saveConfigBtn.Text = "Save Config"
saveConfigBtn.Font = Enum.Font.GothamBlack
saveConfigBtn.TextSize = 14
saveConfigBtn.TextColor3 = UI_DARK_TEXT
saveConfigBtn.Parent = btnRow
addCorner(saveConfigBtn, 9)

local loadConfigBtn = Instance.new("TextButton")
loadConfigBtn.Size = UDim2.new(0.34, -6, 1, 0)
loadConfigBtn.Position = UDim2.new(0.38, 3, 0, 0)
loadConfigBtn.BackgroundColor3 = UI_WHITE
loadConfigBtn.BackgroundTransparency = 0.85
loadConfigBtn.Text = "Load Config"
loadConfigBtn.Font = Enum.Font.GothamBold
loadConfigBtn.TextSize = 13
loadConfigBtn.TextColor3 = UI_WHITE
loadConfigBtn.Parent = btnRow
addCorner(loadConfigBtn, 9)
addStroke(loadConfigBtn, UI_WHITE, 1.1, 0.4)

local resetConfigBtn = Instance.new("TextButton")
resetConfigBtn.Size = UDim2.new(0.28, -4, 1, 0)
resetConfigBtn.Position = UDim2.new(0.72, 4, 0, 0)
resetConfigBtn.BackgroundColor3 = UI_WHITE
resetConfigBtn.BackgroundTransparency = 0.88
resetConfigBtn.Text = "Reset"
resetConfigBtn.Font = Enum.Font.GothamBold
resetConfigBtn.TextSize = 13
resetConfigBtn.TextColor3 = UI_WHITE
resetConfigBtn.Parent = btnRow
addCorner(resetConfigBtn, 9)
addStroke(resetConfigBtn, UI_WHITE, 1.1, 0.55)

local cfgFileHint = Instance.new("TextLabel")
cfgFileHint.Size = UDim2.new(1, -32, 0, 20)
cfgFileHint.Position = UDim2.fromOffset(16, 334)
cfgFileHint.BackgroundTransparency = 1
cfgFileHint.Text = "Config file: " .. CONFIG_FILE
cfgFileHint.Font = Enum.Font.Gotham
cfgFileHint.TextSize = 11
cfgFileHint.TextColor3 = UI_SOFT
cfgFileHint.TextXAlignment = Enum.TextXAlignment.Left
cfgFileHint.Parent = settingsPage

-- Tabs logic
local function updateTabs()
	mainPage.Visible = (currentTab == "Main")
	visualsPage.Visible = (currentTab == "Visuals")
	settingsPage.Visible = (currentTab == "Settings")

	local tabs = {
		{key = "Main", btn = mainTabBtn, stroke = mainTabStroke},
		{key = "Visuals", btn = visualsTabBtn, stroke = visualsTabStroke},
		{key = "Settings", btn = settingsTabBtn, stroke = settingsTabStroke},
	}

	for _, tab in ipairs(tabs) do
		local active = (tab.key == currentTab)
		tab.btn.BackgroundTransparency = active and 0.08 or 0.90
		tab.btn.TextColor3 = active and UI_DARK_TEXT or UI_WHITE
		tab.stroke.Transparency = active and 0.1 or 0.75
	end
end

mainTabBtn.MouseButton1Click:Connect(function()
	currentTab = "Main"
	updateTabs()
	maybeAutoSave()
end)

visualsTabBtn.MouseButton1Click:Connect(function()
	currentTab = "Visuals"
	updateTabs()
	maybeAutoSave()
end)

settingsTabBtn.MouseButton1Click:Connect(function()
	currentTab = "Settings"
	updateTabs()
	maybeAutoSave()
end)

local function styleAimModeButton(info, selected, active)
	local highlight = selected and active
	TweenService:Create(info.btn, TweenInfo.new(0.18), {
		BackgroundTransparency = highlight and 0.08 or (selected and 0.72 or 0.88)
	}):Play()
	TweenService:Create(info.stroke, TweenInfo.new(0.18), {
		Transparency = highlight and 0.05 or (selected and 0.30 or 0.72)
	}):Play()
	info.title.TextColor3 = highlight and UI_DARK_TEXT or UI_WHITE
	info.sub.TextColor3 = highlight and UI_DARK_TEXT or UI_SOFT
end

refreshUI = function()
	updateNoclipUI(config.noclip)
	updateFlyUI(config.fly)
	updateSpeed2xUI(config.speed2x)
	updateEspUI(config.esp)
	updateAutoAimUI(config.autoAim)
	updateHaloUI(config.halo)
	updateWingsUI(config.wings)
	updateAutoSaveUI(config.autoSave)

	styleAimModeButton(aimSniperBtn, config.aimMode == "Sniper", config.autoAim)
	styleAimModeButton(aimShotBtn, config.aimMode == "Shot", config.autoAim)

	for key, info in pairs(themeButtons) do
		local selected = (key == config.theme)
		TweenService:Create(info.button, TweenInfo.new(0.18), {
			BackgroundTransparency = selected and 0.12 or 0.88
		}):Play()
		TweenService:Create(info.stroke, TweenInfo.new(0.18), {
			Transparency = selected and 0.05 or 0.70
		}):Play()
		info.label.TextColor3 = selected and UI_DARK_TEXT or UI_WHITE
	end

	local function yn(v)
		return v and "ON" or "OFF"
	end

	local aimDesc = (config.aimMode == "Shot") and "Aim Shot (Torso)" or "Aim Sniper (Head)"
	cfgPreview.Text = string.format(
		"Noclip: %s  |  Fly: %s  |  2x: %s\nAuto Aim: %s (%s)\nHalo: %s  |  Wings: %s  |  Theme: %s",
		yn(config.noclip), yn(config.fly), yn(config.speed2x),
		yn(config.autoAim), aimDesc,
		yn(config.halo), yn(config.wings),
		getActiveTheme().name
	)

	updateTabs()
end

saveConfigBtn.MouseButton1Click:Connect(function()
	saveConfigBtn.Text = "Saving..."
	local ok, msg = saveCurrentConfig()
	cfgStatus.Text = "Status: " .. msg
	saveConfigBtn.Text = ok and "Saved!" or "Error"
	task.delay(1.5, function()
		if saveConfigBtn.Parent then
			saveConfigBtn.Text = "Save Config"
		end
	end)
end)

loadConfigBtn.MouseButton1Click:Connect(function()
	local ok, msg = loadSavedConfig()
	cfgStatus.Text = "Status: " .. msg
	refreshUI()
	if ok then
		applyAllStates(true)
	end
end)

resetConfigBtn.MouseButton1Click:Connect(function()
	local _, msg = resetConfigToDefaults()
	cfgStatus.Text = "Status: " .. msg
	refreshUI()
end)

local function setMenuVisible(visible)
	mainFrame.Visible = visible
	openPill.Visible = not visible
end

minBtn.MouseButton1Click:Connect(function()
	setMenuVisible(false)
end)

openPill.MouseButton1Click:Connect(function()
	setMenuVisible(true)
end)

trackConn(UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if input.UserInputType == Enum.UserInputType.MouseButton2 and not UserInputService:GetFocusedTextBox() then
		isRightMouseHeld = true
	end
	if not gameProcessed and not UserInputService:GetFocusedTextBox() and input.KeyCode == Enum.KeyCode.RightShift then
		setMenuVisible(not mainFrame.Visible)
	end
end))

trackConn(UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		isRightMouseHeld = false
	end
end))

local dragging = false
local dragStart, startWinPos

topBar.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		dragging = true
		dragStart = input.Position
		startWinPos = mainFrame.Position
	end
end)

trackConn(UserInputService.InputChanged:Connect(function(input)
	if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
		local delta = input.Position - dragStart
		mainFrame.Position = UDim2.new(
			startWinPos.X.Scale,
			startWinPos.X.Offset + delta.X,
			startWinPos.Y.Scale,
			startWinPos.Y.Offset + delta.Y
		)
	end
end))

trackConn(UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 and dragging then
		dragging = false
		maybeAutoSave()
	end
end))

local COUNTRY_NAMES = {
	RU = "Russia", UA = "Ukraine", BY = "Belarus", KZ = "Kazakhstan",
	DE = "Germany", US = "United States", GB = "United Kingdom", PL = "Poland",
	FR = "France", TR = "Turkey", UZ = "Uzbekistan", AZ = "Azerbaijan",
	GE = "Georgia", AM = "Armenia", KG = "Kyrgyzstan", MD = "Moldova",
	LV = "Latvia", LT = "Lithuania", EE = "Estonia", CA = "Canada",
	BR = "Brazil", JP = "Japan", KR = "South Korea", CN = "China",
	IT = "Italy", ES = "Spain", NL = "Netherlands", SE = "Sweden",
}

task.spawn(function()
	local ok, code = pcall(function()
		return LocalizationService:GetCountryRegionForPlayerAsync(player)
	end)
	if ok and type(code) == "string" and #code > 0 then
		local name = COUNTRY_NAMES[code]
		if name then
			countryLabel.Text = string.format("Country: %s (%s)", name, code)
		else
			countryLabel.Text = "Country: " .. code
		end
	else
		countryLabel.Text = "Country: Unknown"
	end
end)

-- ==========================================
-- NOCLIP LOOP (STEPPED)
-- ==========================================
trackConn(RunService.Stepped:Connect(function()
	if not config.noclip then
		return
	end
	local char = currentCharacter or player.Character
	if char then
		applyNoclipToCharacter(char)
	end
end))

-- ==========================================
-- AUTO AIM LOOP
-- ==========================================
RunService:BindToRenderStep("MimiHub_AutoAim", Enum.RenderPriority.Camera.Value + 1, function()
	if not config.autoAim then
		return
	end

	local rmbDown = isRightMouseHeld or UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
	if not rmbDown or UserInputService:GetFocusedTextBox() then
		return
	end

	local cam = workspace.CurrentCamera
	if not cam then
		return
	end

	local targetPart = findClosestAimTarget(cam)
	if not targetPart then
		return
	end

	cam.CFrame = CFrame.lookAt(cam.CFrame.Position, targetPart.Position)

	local moveRel = getEnvFunc("mousemoverel")
	if moveRel and UserInputService.MouseBehavior == Enum.MouseBehavior.Default then
		local screenPos, onScreen = cam:WorldToViewportPoint(targetPart.Position)
		if onScreen and screenPos.Z > 0 then
			local mousePos = UserInputService:GetMouseLocation()
			local dx = screenPos.X - mousePos.X
			local dy = screenPos.Y - mousePos.Y
			pcall(moveRel, dx, dy)
		end
	end
end)

-- ==========================================
-- MAIN RENDER LOOP: HUD, FLY, ESP, HALO, WINGS
-- ==========================================
local moveParts = {}
local moveCFrames = {}
local fpsFrames = 0
local lastHudUpdate = os.clock()
local lastEspUpdate = os.clock()

trackConn(RunService.RenderStepped:Connect(function(dt)
	local now = os.clock()
	fpsFrames += 1

	local speedMult = config.speed2x and 2.0 or 1.0
	local effectiveDt = dt * speedMult
	virtualTime += effectiveDt

	-- Update FPS and Ping
	if now - lastHudUpdate >= 0.4 then
		local fps = math.floor(fpsFrames / (now - lastHudUpdate) + 0.5)
		fpsLabel.Text = "FPS: " .. tostring(fps)

		local okPing, pingVal = pcall(function()
			return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
		end)
		if okPing and type(pingVal) == "number" then
			pingLabel.Text = "PING: " .. tostring(math.floor(pingVal + 0.5)) .. " ms"
		else
			pingLabel.Text = "PING: --"
		end

		fpsFrames = 0
		lastHudUpdate = now
	end

	-- Update ESP distance tags
	if config.esp and (now - lastEspUpdate >= 0.15) then
		lastEspUpdate = now
		local myPos = currentRoot and currentRoot.Parent and currentRoot.Position
		for targetPlayer, entry in pairs(espEntries) do
			if not entry.character or not entry.character:IsDescendantOf(workspace) or not entry.root or not entry.root.Parent then
				removeEspForPlayer(targetPlayer)
			elseif myPos then
				local dist = math.floor((entry.root.Position - myPos).Magnitude + 0.5)
				entry.label.Text = string.format("%s [%d]", targetPlayer.Name, dist)
			end
		end
	end

	-- Update Fly movement (акселерация x2 при включенном Speed 2x)
	if config.fly and flyVelocity and flyOrientation and currentRoot and currentRoot.Parent then
		local cam = workspace.CurrentCamera
		if cam then
			local moveDir = Vector3.zero
			if not UserInputService:GetFocusedTextBox() then
				if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveDir += cam.CFrame.LookVector end
				if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveDir -= cam.CFrame.LookVector end
				if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveDir += cam.CFrame.RightVector end
				if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveDir -= cam.CFrame.RightVector end
				if UserInputService:IsKeyDown(Enum.KeyCode.Space) then moveDir += Vector3.yAxis end
				if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then moveDir -= Vector3.yAxis end
			end
			if moveDir.Magnitude > 0 then
				moveDir = moveDir.Unit
			end
			flyVelocity.VectorVelocity = moveDir * (FLY_SPEED_BASE * speedMult)
			flyOrientation.CFrame = cam.CFrame
		end
	end

	if not haloRuntime and not wingsRuntime then
		return
	end

	if not currentCharacter or not currentCharacter:IsDescendantOf(workspace) then
		destroyHalo()
		destroyWings()
		return
	end

	local safeDt = math.clamp(effectiveDt, 0, 0.2)
	local t = virtualTime

	table.clear(moveParts)
	table.clear(moveCFrames)
	local idx = 0
	local function push(part, cf)
		idx += 1
		moveParts[idx] = part
		moveCFrames[idx] = cf
	end

	-- UPDATE HALO
	if haloRuntime and haloRuntime.model.Parent and currentAnchor and currentAnchor.Parent then
		local h = haloRuntime
		local fadeProgress = math.clamp((now - h.spawnTime) / FADE_IN_TIME, 0, 1)

		local bob = math.sin(t * 2.2) * 0.2
		local targetPos = currentAnchor.Position + Vector3.new(0, HEIGHT_OFFSET + currentExtraY + bob, 0)
		local alpha = 1 - math.exp(-FOLLOW_SPEED * safeDt)
		h.currentPos = h.currentPos:Lerp(targetPos, alpha)

		local curLook = currentAnchor.CFrame.LookVector
		local targetYaw = math.atan2(-curLook.X, -curLook.Z)
		local yawDiff = (targetYaw - h.currentYaw + math.pi) % (math.pi * 2) - math.pi
		h.currentYaw += yawDiff * alpha

		local moveOffset = targetPos - h.currentPos
		local velPitch = math.clamp(-moveOffset.Z * 0.12, -0.32, 0.32)
		local velRoll = math.clamp(moveOffset.X * 0.12, -0.32, 0.32)

		h.light.Brightness = (3.0 + math.sin(t * 2.8) * 0.6) * fadeProgress

		local idleTilt = CFrame.Angles(math.sin(t * 1.1) * 0.06, 0, math.cos(t * 1.1) * 0.06)
		local worldTilt = CFrame.Angles(velPitch, 0, velRoll)
		local baseCFrame = CFrame.new(h.currentPos) * worldTilt * CFrame.Angles(0, h.currentYaw, 0) * idleTilt

		push(h.center, baseCFrame)

		local coreCenter = baseCFrame * CFrame.new(0, 0.52 + math.sin(t * 3.0) * 0.09, 0)
		push(h.coreDiamond, coreCenter * CFrame.Angles(math.rad(45) + t * 0.7, t * 1.6, math.rad(45)))
		push(h.coreAura, coreCenter)

		local gyroRotA = coreCenter * CFrame.Angles(t * 1.5, t * 1.1, math.rad(35))
		for _, item in ipairs(h.gyroRingA) do
			push(item.part, gyroRotA * CFrame.Angles(0, item.angle, 0) * CFrame.new(item.radius, 0, 0))
		end

		local gyroRotB = coreCenter * CFrame.Angles(-t * 1.2, -t * 1.4, math.rad(-50))
		for _, item in ipairs(h.gyroRingB) do
			push(item.part, gyroRotB * CFrame.Angles(0, item.angle, 0) * CFrame.new(item.radius, 0, 0))
		end

		local mainRot = baseCFrame * CFrame.Angles(0, t * 0.45, 0)
		for _, item in ipairs(h.mainRing) do
			push(item.part, mainRot * CFrame.Angles(0, item.angle, 0) * CFrame.new(item.radius, 0, 0))
		end

		local innerRot = baseCFrame * CFrame.Angles(math.sin(t * 1.3) * 0.18, -t * 1.1, math.cos(t * 1.3) * 0.18)
		for _, item in ipairs(h.innerRing) do
			push(item.part, innerRot * CFrame.Angles(0, item.angle, 0) * CFrame.new(item.radius, 0, 0))
		end

		local auraPulse = math.sin(t * 2.4) * 0.09
		local auraRot = baseCFrame * CFrame.Angles(0, -t * 0.35, 0)
		for _, item in ipairs(h.auraRing) do
			push(item.part, auraRot * CFrame.Angles(0, item.angle, 0) * CFrame.new(item.radius + auraPulse, 0, 0))
		end

		local starRotA = baseCFrame * CFrame.new(0, 0.04, 0) * CFrame.Angles(0, t * 0.55, 0)
		for _, item in ipairs(h.starSquareA) do
			push(item.part, starRotA * CFrame.Angles(0, item.angle, 0) * CFrame.new(item.apothem, 0, 0))
		end

		local starRotB = baseCFrame * CFrame.new(0, 0.04, 0) * CFrame.Angles(0, -t * 0.55 + math.rad(45), 0)
		for _, item in ipairs(h.starSquareB) do
			push(item.part, starRotB * CFrame.Angles(0, item.angle, 0) * CFrame.new(item.apothem, 0, 0))
		end

		local raySpin = baseCFrame * CFrame.Angles(0, t * 0.35, 0)
		for i, item in ipairs(h.rays) do
			local pulse = math.sin(t * 3.2 + i) * 0.06
			push(
				item.part,
				raySpin
					* CFrame.Angles(0, item.angle, 0)
					* CFrame.new(item.baseRadius + pulse, 0.12, 0)
					* CFrame.Angles(0, 0, item.tilt)
			)
		end

		for i, item in ipairs(h.crystals) do
			local angle = item.angle + t * 0.85
			local waveY = math.sin(t * 2.6 + i) * 0.25
			local pos = baseCFrame * CFrame.Angles(0, angle, 0) * CFrame.new(item.radius, waveY, 0)
			push(item.part, pos * CFrame.Angles(t * 1.7, t * 2.1, math.rad(45)))
		end

		for i, item in ipairs(h.wisps) do
			local angle = item.phase + t * item.speed
			local waveY = math.sin(t * 3.0 + item.phase) * 0.55 + 0.15
			local radialWave = item.radius + math.cos(t * 2.2 + i) * 0.25
			local pos = baseCFrame * CFrame.Angles(0, angle, 0) * CFrame.new(radialWave, waveY, 0)
			push(item.part, pos)
		end

		for _, f in ipairs(h.miniFeathers) do
			local flap = math.sin(t * 2.6 - f.index * 0.22) * math.rad(11)
			local wingPivot = baseCFrame * CFrame.new(f.side * 1.52, 0.1, 0.12)
			local wingRot = wingPivot * CFrame.Angles(0, -f.side * (f.sweep + flap), f.side * f.fanAngle)
			push(f.part, wingRot * CFrame.new(f.side * (f.length * 0.5), 0, 0))
		end
	end

	-- UPDATE WINGS
	if wingsRuntime and wingsRuntime.model.Parent and currentTorso and currentTorso.Parent then
		local wr = wingsRuntime
		local fadeProgress = math.clamp((now - wr.spawnTime) / FADE_IN_TIME, 0, 1)

		local inAir = config.fly
		if not inAir and currentHumanoid then
			local state = currentHumanoid:GetState()
			inAir = (state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping)
		end

		local vel = currentRoot and currentRoot.AssemblyLinearVelocity or Vector3.zero
		local horizSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
		local targetRun = math.clamp(horizSpeed / 16, 0, 1)
		local targetAir = inAir and 1 or 0

		runBlend += (targetRun - runBlend) * (1 - math.exp(-6 * safeDt))
		local airLerpSpeed = inAir and 15 or 6.5
		airBlend += (targetAir - airBlend) * (1 - math.exp(-airLerpSpeed * safeDt))

		idlePhase += safeDt * (1.9 + runBlend * 1.1)
		if airBlend > 0.02 then
			local birdBeatSpeed = (vel.Y > 0 or config.fly) and 7.6 or 6.6
			birdPhase += safeDt * birdBeatSpeed
		end

		wr.backLight.Brightness = (1.7 + math.sin(idlePhase) * 0.35 + airBlend * 0.6) * fadeProgress

		local torsoCF = currentTorso.CFrame
		local crestCF = torsoCF * CFrame.new(0, 0.25, 0.58)
		push(wr.backCrestCore, crestCF * CFrame.Angles(0, 0, math.sin(t * 2) * 0.06))
		push(wr.backCrestFrame, crestCF * CFrame.new(0, 0, 0.04))

		local crestRingRot = crestCF * CFrame.new(0, 0, 0.06) * CFrame.Angles(math.rad(90), 0, 0) * CFrame.Angles(0, t * 1.1, 0)
		for _, item in ipairs(wr.backCrestRing) do
			push(item.part, crestRingRot * CFrame.Angles(0, item.angle, 0) * CFrame.new(item.radius, 0, 0))
		end

		local gSweepMain = math.rad(28 + runBlend * 18) + math.sin(idlePhase) * math.rad(11)
		local gLiftMain = math.rad(36) + math.cos(idlePhase) * math.rad(5)
		local gSweepOuter = math.rad(14) + math.sin(idlePhase - 0.75) * math.rad(8)
		local gBendOuter = math.rad(-26) + math.cos(idlePhase - 0.75) * math.rad(5)
		local gSpread = -runBlend * math.rad(6)

		local warp = birdPhase - 0.34 * math.cos(birdPhase) + 0.34
		local strokePos = math.cos(warp)
		local strokeVel = math.sin(warp)

		local bLiftMain = math.rad(10) + strokePos * math.rad(44)
		local bSweepMain = math.rad(12) - strokeVel * math.rad(16)
		local bBendOuter = math.rad(-18) + strokeVel * math.rad(34)
		local bSweepOuter = math.rad(12) - strokeVel * math.rad(18)
		local bTwistMain = math.rad(-40) - strokeVel * math.rad(22)
		local bTwistOuter = math.rad(-44) - strokeVel * math.rad(26)
		local bSpread = strokeVel * math.rad(10)

		local sweepMain = lerp(gSweepMain, bSweepMain, airBlend)
		local liftMain = lerp(gLiftMain, bLiftMain, airBlend)
		local sweepOuter = lerp(gSweepOuter, bSweepOuter, airBlend)
		local bendOuter = lerp(gBendOuter, bBendOuter, airBlend)
		local twistMain = lerp(math.rad(-4), bTwistMain, airBlend)
		local twistOuter = lerp(math.rad(-6), bTwistOuter, airBlend)
		local spreadShift = lerp(gSpread, bSpread, airBlend)

		for _, w in ipairs(wr.upperWings) do
			local s = w.side
			local shoulder = torsoCF * CFrame.new(s * 0.34, 0.42, 0.56)

			local arm1Axis = shoulder * CFrame.Angles(0, -s * sweepMain, 0) * CFrame.Angles(0, 0, s * liftMain)
			local elbowAxis = arm1Axis * CFrame.new(s * w.arm1Len, 0, 0)
			local arm2Axis = elbowAxis * CFrame.Angles(0, -s * sweepOuter, 0) * CFrame.Angles(0, 0, s * bendOuter)

			local arm1CF = arm1Axis * CFrame.Angles(twistMain, 0, 0)
			local arm2CF = arm2Axis * CFrame.Angles(twistOuter, 0, 0)

			push(w.bone1, arm1CF * CFrame.new(s * (w.arm1Len * 0.5), 0, 0))
			push(w.bone2, arm2CF * CFrame.new(s * (w.arm2Len * 0.5), 0, 0))
			push(w.elbowGem, elbowAxis * CFrame.Angles(t * 1.5, t * 1.8, math.rad(45)))

			local function renderLayer(list, waveMul, applySpread)
				for _, f in ipairs(list) do
					local baseArm = (f.arm == 1) and arm1CF or arm2CF
					local armLen = (f.arm == 1) and w.arm1Len or w.arm2Len
					local idleWave = math.sin(idlePhase - f.index * 0.14) * math.rad(5 * waveMul)
					local birdFlex = math.sin(warp - f.index * 0.09) * math.rad(12 * waveMul)
					local featherWave = lerp(idleWave, birdFlex, airBlend)
					local angleOffset = applySpread and spreadShift or 0

					local root = baseArm * CFrame.new(s * (armLen * f.t), 0, f.zBase + f.index * 0.0035)
					local fCF = root
						* CFrame.Angles(f.pitch, -s * (f.sweepBias + featherWave), s * (f.angle + angleOffset))
						* CFrame.new(s * (f.len * 0.5), 0, 0)
					push(f.part, fCF)

					if f.isTip then
						push(w.tipNode, fCF * CFrame.new(s * (f.len * 0.48), 0, 0))
					end
				end
			end

			renderLayer(w.primaries, 1.0, true)
			renderLayer(w.secondaries, 0.85, true)
			renderLayer(w.coverts, 0.65, false)

			for _, gem in ipairs(w.crystals) do
				local hover = 0.34 * WING_SCALE + math.sin(t * 3.0 + gem.index) * 0.1
				local gemPos = arm2Axis * CFrame.new(s * (w.arm2Len * gem.t), hover, 0.05)
				push(gem.part, gemPos * CFrame.Angles(t * 2.0, t * 2.3, math.rad(45)))
			end
		end

		local lowerWarp = warp - 0.65
		local lowerPos = math.cos(lowerWarp)
		local lowerVel = math.sin(lowerWarp)

		local lowerSweep = lerp(
			math.rad(36 + runBlend * 14) + math.sin(idlePhase - 1.15) * math.rad(10),
			math.rad(22) - lowerVel * math.rad(14),
			airBlend
		)
		local lowerLift = lerp(
			math.rad(-18) + math.cos(idlePhase - 1.15) * math.rad(4),
			math.rad(-4) + lowerPos * math.rad(30),
			airBlend
		)
		local lowerTwist = lerp(math.rad(-4), math.rad(-34) - lowerVel * math.rad(18), airBlend)

		for _, lw in ipairs(wr.lowerWings) do
			local s = lw.side
			local pivot = torsoCF * CFrame.new(s * 0.26, -0.18, 0.62)
			local lowerAxis = pivot * CFrame.Angles(0, -s * lowerSweep, 0) * CFrame.Angles(0, 0, s * lowerLift)
			local armCF = lowerAxis * CFrame.Angles(lowerTwist, 0, 0)
			push(lw.bone, armCF * CFrame.new(s * (lw.armLen * 0.5), 0, 0))

			local function renderLowerLayer(list, waveMul)
				for _, f in ipairs(list) do
					local idleWave = math.sin(idlePhase - 1.2 - f.index * 0.16) * math.rad(6 * waveMul)
					local birdWave = math.sin(lowerWarp - f.index * 0.1) * math.rad(11 * waveMul)
					local wave = lerp(idleWave, birdWave, airBlend)

					local root = armCF * CFrame.new(s * (lw.armLen * f.t), 0, f.zBase + f.index * 0.004)
					local fCF = root
						* CFrame.Angles(f.pitch, -s * (f.sweepBias + wave), s * (f.angle + spreadShift * 0.5))
						* CFrame.new(s * (f.len * 0.5), 0, 0)
					push(f.part, fCF)
				end
			end

			renderLowerLayer(lw.primaries, 1.0)
			renderLowerLayer(lw.coverts, 0.75)
		end
	end

	if idx > 0 then
		workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end))

-- ==========================================
-- CLEANUP HOOK FOR RE-EXECUTION
-- ==========================================
sharedEnv.MimiHub_Cleanup = function()
	pcall(function()
		RunService:UnbindFromRenderStep("MimiHub_AutoAim")
	end)

	for _, conn in ipairs(connections) do
		if conn and conn.Connected then
			conn:Disconnect()
		end
	end
	table.clear(connections)

	for targetPlayer, conn in pairs(espPlayerConns) do
		if conn and conn.Connected then
			conn:Disconnect()
		end
		espPlayerConns[targetPlayer] = nil
	end

	for targetPlayer in pairs(espEntries) do
		removeEspForPlayer(targetPlayer)
	end

	if sharedEnv.__mimi_orig_wait and rawget(sharedEnv, "task") then
		sharedEnv.task.wait = sharedEnv.__mimi_orig_wait
	end

	if currentHumanoid and currentHumanoid.Parent then
		currentHumanoid.WalkSpeed = 16
	end

	disconnectCharacterConns()
	restoreNoclipCollisions()
	disableFly()
	destroyHalo()
	destroyWings()

	if espFolder and espFolder.Parent then
		espFolder:Destroy()
	end
	if screenGui and screenGui.Parent then
		screenGui:Destroy()
	end
end

-- ==========================================
-- STARTUP
-- ==========================================
local _, loadMsg = loadSavedConfig()
cfgStatus.Text = "Status: " .. loadMsg
refreshUI()

trackConn(Players.PlayerRemoving:Connect(function(leavingPlayer)
	if leavingPlayer == player and config.autoSave then
		saveCurrentConfig()
	end
end))

trackConn(player.CharacterAdded:Connect(function(char)
	task.spawn(onCharacterAdded, char)
end))

if player.Character then
	task.spawn(onCharacterAdded, player.Character)
else
	applyEspState()
end

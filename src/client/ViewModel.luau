-- Локальная 3D-модель инструмента в правой нижней части экрана.
-- Модели собраны из отдельных деталей с материалами и индикаторами.
-- Покачивание, sway, доставание и действия анимируются через CFrame и TweenService.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ViewModel = {}

local player = nil
local camera = nil
local enabled = false
local currentIndex = 1
local currentModel = nil
local animationValues = nil
local animationTweens = {}

local GRAPHITE = Color3.fromRGB(45, 50, 55)
local DARK = Color3.fromRGB(22, 26, 30)
local ACCENT = Color3.fromRGB(245, 175, 25)
local WOOD = Color3.fromRGB(125, 82, 45)
local RED = Color3.fromRGB(170, 55, 45)
local WHITE = Color3.fromRGB(225, 230, 232)


local function createAnimationValue(name)
	local value = Instance.new("NumberValue")
	value.Name = name
	value.Value = 0
	value.Parent = animationValues
	return value
end


local function addPart(model, name, shape, size, offset, color, material, rotation)
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = material
	part.CFrame = CFrame.new(offset) * (rotation or CFrame.identity)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
	part.Parent = model
	return part
end


local function addSpark(part, color)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, color),
		ColorSequenceKeypoint.new(1, color),
	})
	emitter.Lifetime = NumberRange.new(0.15, 0.4)
	emitter.Rate = 24
	emitter.Speed = NumberRange.new(1, 3)
	emitter.SpreadAngle = Vector2.new(25, 25)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.18),
		NumberSequenceKeypoint.new(1, 0.03),
	})
	emitter.LightEmission = 1
	emitter.Parent = part
end


local function addGlowLight(part, color)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = 1.2
	light.Range = 2
	light.Parent = part
end


local function startBlinking(part)
	task.spawn(function()
		while part.Parent do
			part.Transparency = 0.05
			task.wait(0.35)
			if not part.Parent then
				break
			end
			part.Transparency = 0.75
			task.wait(0.35)
		end
	end)
end


local function tweenValue(name, target, duration)
	local value = animationValues[name]
	if animationTweens[name] then
		animationTweens[name]:Cancel()
	end
	animationTweens[name] = TweenService:Create(value, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Value = target,
	})
	animationTweens[name]:Play()
end


-- Процедурные детальные модели не требуют внешних mesh-ассетов.
local function buildModel(index)
	if currentModel then
		currentModel:Destroy()
		currentModel = nil
	end

	local model = Instance.new("Model")
	model.Name = "BlocksDownViewModel"
	model.Parent = camera

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.1, 0.1, 0.1)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Parent = model
	model.PrimaryPart = root

	if index == 1 then
		-- Кувалда: рукоятка, обрезиненный grip, усиленная голова и неоновая метка.
		addPart(model, "Handle", Enum.PartType.Block, Vector3.new(0.16, 0.16, 1.35), Vector3.new(0, -0.1, 0), WOOD, Enum.Material.Wood)
		addPart(model, "Grip", Enum.PartType.Block, Vector3.new(0.21, 0.21, 0.45), Vector3.new(0, -0.1, 0.45), DARK, Enum.Material.SmoothPlastic)
		addPart(model, "Head", Enum.PartType.Block, Vector3.new(0.8, 0.38, 0.42), Vector3.new(0, 0, -0.65), GRAPHITE, Enum.Material.DiamondPlate)
		addPart(model, "HeadLeft", Enum.PartType.Block, Vector3.new(0.18, 0.48, 0.48), Vector3.new(-0.42, 0, -0.65), GRAPHITE, Enum.Material.Metal)
		addPart(model, "HeadRight", Enum.PartType.Block, Vector3.new(0.18, 0.48, 0.48), Vector3.new(0.42, 0, -0.65), GRAPHITE, Enum.Material.Metal)
		addPart(model, "Accent", Enum.PartType.Block, Vector3.new(0.82, 0.06, 0.08), Vector3.new(0, 0.22, -0.65), ACCENT, Enum.Material.Neon)
	elseif index == 2 then
		-- C4: корпус, панель, провод, мигающий диод и индикатор заряда.
		addPart(model, "Charge", Enum.PartType.Block, Vector3.new(0.65, 0.32, 0.42), Vector3.new(0, 0, -0.25), Color3.fromRGB(65, 85, 60), Enum.Material.SmoothPlastic)
		addPart(model, "Panel", Enum.PartType.Block, Vector3.new(0.5, 0.06, 0.3), Vector3.new(0, 0.19, -0.25), GRAPHITE, Enum.Material.DiamondPlate)
		addPart(model, "Wire", Enum.PartType.Cylinder, Vector3.new(0.05, 0.05, 0.45), Vector3.new(0.2, 0.2, -0.25), ACCENT, Enum.Material.Rubber, CFrame.fromEulerAngles(math.pi / 2, 0, 0))
		local led = addPart(model, "Led", Enum.PartType.Ball, Vector3.new(0.1, 0.1, 0.1), Vector3.new(-0.2, 0.2, -0.4), Color3.fromRGB(255, 70, 45), Enum.Material.Neon)
		addPart(model, "Display", Enum.PartType.Block, Vector3.new(0.22, 0.12, 0.04), Vector3.new(0, 0.22, -0.1), Color3.fromRGB(80, 255, 130), Enum.Material.Neon)
		startBlinking(led)
		addGlowLight(led, Color3.fromRGB(255, 70, 45))
	elseif index == 3 then
		-- Горелка: баллон, хомуты, сопло, манометр и рукоятка.
		addPart(model, "Tank", Enum.PartType.Cylinder, Vector3.new(0.42, 0.42, 0.85), Vector3.new(0, 0, 0), RED, Enum.Material.Metal)
		addPart(model, "TankBand", Enum.PartType.Cylinder, Vector3.new(0.45, 0.45, 0.12), Vector3.new(0, 0, 0.2), GRAPHITE, Enum.Material.DiamondPlate)
		addPart(model, "Nozzle", Enum.PartType.Cylinder, Vector3.new(0.1, 0.1, 0.75), Vector3.new(0, 0, -0.7), GRAPHITE, Enum.Material.Metal)
		addPart(model, "Tip", Enum.PartType.Cylinder, Vector3.new(0.16, 0.16, 0.18), Vector3.new(0, 0, -1.1), ACCENT, Enum.Material.Neon)
		addPart(model, "Gauge", Enum.PartType.Ball, Vector3.new(0.16, 0.16, 0.08), Vector3.new(0.25, 0.2, -0.1), WHITE, Enum.Material.SmoothPlastic)
		addPart(model, "Needle", Enum.PartType.Block, Vector3.new(0.03, 0.12, 0.03), Vector3.new(0.25, 0.25, -0.1), RED, Enum.Material.Metal)
		addPart(model, "Handle", Enum.PartType.Block, Vector3.new(0.18, 0.35, 0.18), Vector3.new(0, -0.3, 0.25), DARK, Enum.Material.Rubber)
	elseif index == 4 then
		-- Огнетушитель: баллон, шланг, сопло, манометр и яркая этикетка.
		addPart(model, "Tank", Enum.PartType.Cylinder, Vector3.new(0.5, 0.5, 1.0), Vector3.new(0, 0, 0), RED, Enum.Material.Metal)
		addPart(model, "Top", Enum.PartType.Cylinder, Vector3.new(0.25, 0.25, 0.18), Vector3.new(0, 0.55, 0), GRAPHITE, Enum.Material.Metal)
		addPart(model, "Hose", Enum.PartType.Cylinder, Vector3.new(0.08, 0.08, 0.85), Vector3.new(0.3, -0.1, -0.45), DARK, Enum.Material.Rubber, CFrame.fromEulerAngles(math.pi / 2, 0, 0))
		addPart(model, "Nozzle", Enum.PartType.Cylinder, Vector3.new(0.14, 0.14, 0.25), Vector3.new(0.3, -0.1, -0.95), GRAPHITE, Enum.Material.Metal)
		addPart(model, "Gauge", Enum.PartType.Ball, Vector3.new(0.18, 0.18, 0.08), Vector3.new(-0.25, 0.25, -0.25), WHITE, Enum.Material.SmoothPlastic)
		addPart(model, "Needle", Enum.PartType.Block, Vector3.new(0.03, 0.14, 0.03), Vector3.new(-0.25, 0.3, -0.25), RED, Enum.Material.Metal)
		addPart(model, "Label", Enum.PartType.Block, Vector3.new(0.3, 0.18, 0.03), Vector3.new(0, 0, -0.52), ACCENT, Enum.Material.SmoothPlastic)
	elseif index == 5 then
		-- Дробовик: ствол, подствольный магазин, цевьё, прицел и приклад.
		addPart(model, "Barrel", Enum.PartType.Cylinder, Vector3.new(0.14, 0.14, 1.45), Vector3.new(0, 0.12, -0.65), GRAPHITE, Enum.Material.DiamondPlate)
		addPart(model, "UnderBarrel", Enum.PartType.Cylinder, Vector3.new(0.1, 0.1, 1.1), Vector3.new(0, -0.08, -0.55), GRAPHITE, Enum.Material.Metal)
		addPart(model, "Receiver", Enum.PartType.Block, Vector3.new(0.34, 0.32, 0.65), Vector3.new(0, 0, 0.25), DARK, Enum.Material.Metal)
		addPart(model, "Stock", Enum.PartType.Block, Vector3.new(0.3, 0.32, 0.65), Vector3.new(0, -0.1, 0.85), WOOD, Enum.Material.Wood)
		addPart(model, "Grip", Enum.PartType.Block, Vector3.new(0.2, 0.35, 0.22), Vector3.new(0, -0.25, 0.35), DARK, Enum.Material.SmoothPlastic)
		addPart(model, "Pump", Enum.PartType.Cylinder, Vector3.new(0.2, 0.2, 0.45), Vector3.new(0, -0.12, -0.45), WOOD, Enum.Material.Wood)
		addPart(model, "SightBase", Enum.PartType.Block, Vector3.new(0.12, 0.08, 0.25), Vector3.new(0, 0.3, -0.25), GRAPHITE, Enum.Material.Metal)
		addPart(model, "SightPost", Enum.PartType.Block, Vector3.new(0.04, 0.16, 0.04), Vector3.new(0, 0.42, -0.35), ACCENT, Enum.Material.Neon)
	elseif index == 6 then
		-- РПГ: тубус, боевая часть Wedge, прицел, рукоятка и неоновая полоса.
		addPart(model, "Tube", Enum.PartType.Cylinder, Vector3.new(0.26, 0.26, 1.7), Vector3.new(0, 0, -0.35), GRAPHITE, Enum.Material.DiamondPlate)
		addPart(model, "Rear", Enum.PartType.Cylinder, Vector3.new(0.32, 0.32, 0.25), Vector3.new(0, 0, 0.65), DARK, Enum.Material.Metal)
		addPart(model, "Warhead", Enum.PartType.Wedge, Vector3.new(0.4, 0.4, 0.65), Vector3.new(0, 0, -1.35), ACCENT, Enum.Material.Metal, CFrame.fromEulerAngles(math.pi / 2, 0, 0))
		addPart(model, "Sight", Enum.PartType.Block, Vector3.new(0.12, 0.18, 0.3), Vector3.new(0, 0.3, -0.1), GRAPHITE, Enum.Material.Metal)
		addPart(model, "SightRing", Enum.PartType.Cylinder, Vector3.new(0.16, 0.16, 0.06), Vector3.new(0, 0.42, -0.1), ACCENT, Enum.Material.Neon, CFrame.fromEulerAngles(math.pi / 2, 0, 0))
		addPart(model, "Grip", Enum.PartType.Block, Vector3.new(0.18, 0.35, 0.2), Vector3.new(0, -0.25, 0.25), DARK, Enum.Material.Rubber)
		addPart(model, "Accent", Enum.PartType.Block, Vector3.new(0.28, 0.05, 1.2), Vector3.new(0, 0.27, -0.35), ACCENT, Enum.Material.Neon)
	elseif index == 7 then
		-- Динамит: шашки, металлические хомуты, фитиль и живые искры.
		addPart(model, "Dynamite", Enum.PartType.Cylinder, Vector3.new(0.32, 0.32, 0.85), Vector3.new(0, 0, -0.25), RED, Enum.Material.Wood)
		addPart(model, "BandA", Enum.PartType.Cylinder, Vector3.new(0.34, 0.34, 0.1), Vector3.new(0, 0, -0.05), GRAPHITE, Enum.Material.DiamondPlate)
		addPart(model, "BandB", Enum.PartType.Cylinder, Vector3.new(0.34, 0.34, 0.1), Vector3.new(0, 0, -0.45), GRAPHITE, Enum.Material.DiamondPlate)
		addPart(model, "Fuse", Enum.PartType.Cylinder, Vector3.new(0.05, 0.05, 0.45), Vector3.new(0.15, 0.25, -0.25), DARK, Enum.Material.Rubber)
		local spark = addPart(model, "Spark", Enum.PartType.Ball, Vector3.new(0.08, 0.08, 0.08), Vector3.new(0.15, 0.48, -0.25), Color3.fromRGB(255, 140, 35), Enum.Material.Neon)
		addSpark(spark, Color3.fromRGB(255, 140, 35))
		addPart(model, "Label", Enum.PartType.Block, Vector3.new(0.22, 0.16, 0.03), Vector3.new(0, 0, -0.7), ACCENT, Enum.Material.SmoothPlastic)
	elseif index == 8 then
		-- Доски: две заготовки, гвозди и верёвка для быстрого моста.
		addPart(model, "PlankA", Enum.PartType.Block, Vector3.new(0.22, 0.12, 1.4), Vector3.new(-0.15, 0, -0.35), WOOD, Enum.Material.Wood)
		addPart(model, "PlankB", Enum.PartType.Block, Vector3.new(0.22, 0.12, 1.4), Vector3.new(0.15, 0.15, -0.35), WOOD, Enum.Material.Wood)
		addPart(model, "NailA", Enum.PartType.Cylinder, Vector3.new(0.04, 0.04, 0.25), Vector3.new(-0.15, 0.1, -0.8), GRAPHITE, Enum.Material.DiamondPlate, CFrame.fromEulerAngles(math.pi / 2, 0, 0))
		addPart(model, "NailB", Enum.PartType.Cylinder, Vector3.new(0.04, 0.04, 0.25), Vector3.new(0.15, 0.25, -0.8), GRAPHITE, Enum.Material.DiamondPlate, CFrame.fromEulerAngles(math.pi / 2, 0, 0))
		addPart(model, "Rope", Enum.PartType.Cylinder, Vector3.new(0.04, 0.04, 0.7), Vector3.new(0, 0.2, -0.1), DARK, Enum.Material.Rubber, CFrame.fromEulerAngles(0, 0, math.pi / 2))
		addPart(model, "Accent", Enum.PartType.Block, Vector3.new(0.5, 0.04, 0.08), Vector3.new(0, 0.22, -0.35), ACCENT, Enum.Material.Neon)
	else
		-- Петарда: компактный корпус, хомут, фитиль и искра.
		addPart(model, "Firecracker", Enum.PartType.Cylinder, Vector3.new(0.2, 0.2, 0.6), Vector3.new(0, 0, -0.25), RED, Enum.Material.Wood)
		addPart(model, "Band", Enum.PartType.Cylinder, Vector3.new(0.22, 0.22, 0.08), Vector3.new(0, 0, -0.1), GRAPHITE, Enum.Material.DiamondPlate)
		addPart(model, "Fuse", Enum.PartType.Cylinder, Vector3.new(0.04, 0.04, 0.3), Vector3.new(0.1, 0.2, -0.25), DARK, Enum.Material.Rubber)
		local spark = addPart(model, "Spark", Enum.PartType.Ball, Vector3.new(0.07, 0.07, 0.07), Vector3.new(0.1, 0.36, -0.25), Color3.fromRGB(255, 140, 35), Enum.Material.Neon)
		addSpark(spark, Color3.fromRGB(255, 140, 35))
		addPart(model, "Label", Enum.PartType.Block, Vector3.new(0.16, 0.12, 0.03), Vector3.new(0, 0, -0.56), ACCENT, Enum.Material.SmoothPlastic)
	end

	currentModel = model
	if animationValues then
		animationValues.Equip.Value = 1
		tweenValue("Equip", 0, 0.35)
	end
end


function ViewModel.initialize(localPlayer)
	player = localPlayer
	camera = workspace.CurrentCamera

	animationValues = Instance.new("Folder")
	animationValues.Name = "ViewModelAnimation"
	animationValues.Parent = camera
	createAnimationValue("Recoil")
	createAnimationValue("Swing")
	createAnimationValue("Reload")
	createAnimationValue("Equip")

	local bobTime = 0
	local bobSpring = 0
	local bobVelocity = 0
	local swayX = 0
	local swayY = 0
	local swayRoll = 0
	local previousLook = camera.CFrame.LookVector

	RunService.RenderStepped:Connect(function(deltaTime)
		if not enabled or not currentModel or not currentModel.Parent then
			return
		end

		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local isMoving = humanoid and humanoid.MoveDirection.Magnitude > 0.1
		if isMoving then
			bobTime += deltaTime * 9
		end

		-- Демпфированная пружина даёт мягкое покачивание без рывков.
		local targetBob = isMoving and math.sin(bobTime) * 0.035 or 0
		local springAcceleration = (targetBob - bobSpring) * 120 - bobVelocity * 14
		bobVelocity += springAcceleration * deltaTime
		bobSpring += bobVelocity * deltaTime

		-- Инерция возникает от изменения look вектора камеры, оси обзора не переворачиваются.
		local look = camera.CFrame.LookVector
		local lookDelta = look - previousLook
		previousLook = look
		local right = camera.CFrame.RightVector
		local up = camera.CFrame.UpVector
		local interpolation = 1 - math.exp(-deltaTime * 10)
		local targetSwayX = math.clamp(lookDelta:Dot(right) * 7, -0.14, 0.14)
		local targetSwayY = math.clamp(lookDelta:Dot(up) * 7, -0.14, 0.14)
		local targetRoll = math.clamp(-lookDelta:Dot(right) * 2, -0.08, 0.08)
		swayX += (targetSwayX - swayX) * interpolation
		swayY += (targetSwayY - swayY) * interpolation
		swayRoll += (targetRoll - swayRoll) * interpolation

		local recoil = animationValues.Recoil.Value
		local swing = animationValues.Swing.Value
		local reload = animationValues.Reload.Value
		local equip = animationValues.Equip.Value
		local offset = Vector3.new(
			1.1 + swayX + math.sin(bobTime * 0.5) * 0.02,
			-0.65 + swayY + bobSpring - recoil * 0.12 - reload * 0.25 - equip * 0.8,
			-1.8 + recoil * 0.18 + equip * 0.3
		)
		local rotation = CFrame.fromEulerAngles(
			swing * 0.5 + reload * 0.4 + equip * 0.5,
			swayX * 0.8 + swayRoll,
			swing * 0.3 + swayRoll
		)
		currentModel:PivotTo(camera.CFrame * CFrame.new(offset) * rotation)
	end)
end


function ViewModel.setEnabled(value)
	enabled = value
	if not currentModel then
		if enabled then
			buildModel(currentIndex)
		end
		return
	end
	currentModel.Parent = enabled and camera or nil
end


function ViewModel.setWeapon(index)
	currentIndex = index
	if enabled then
		buildModel(index)
	end
end


function ViewModel.playAction(index)
	if not enabled then
		return
	end
	if index == 1 then
		animationValues.Swing.Value = 1
		tweenValue("Swing", 0, 0.35)
	else
		local strength = index == 6 and 1 or (index == 5 and 0.8 or 0.45)
		animationValues.Recoil.Value = strength
		tweenValue("Recoil", 0, index == 6 and 0.35 or 0.18)
	end
end


function ViewModel.playReload()
	if not enabled then
		return
	end
	animationValues.Reload.Value = 1
	tweenValue("Reload", 0, 0.8)
end


return ViewModel

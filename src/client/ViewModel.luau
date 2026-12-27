-- Локальная 3D-модель инструмента в правой нижней части экрана.
-- Модель прикреплена к камере, тело персонажа остаётся скрытым.
-- Покачивание, инерция поворота и действия анимируются через CFrame и TweenService.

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


local function createAnimationValue(name)
	local value = Instance.new("NumberValue")
	value.Name = name
	value.Value = 0
	value.Parent = animationValues
	return value
end


local function addPart(model, name, shape, size, offset, color, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = material
	part.CFrame = CFrame.new(offset)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
	part.Parent = model
	return part
end


-- Процедурные модели не требуют внешних mesh-ассетов и остаются лёгкими.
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
		-- Кувалда: деревянная рукоятка и тяжёлая металлическая голова.
		addPart(model, "Handle", Enum.PartType.Block, Vector3.new(0.18, 0.18, 1.5), Vector3.new(0, 0, 0), WOOD, Enum.Material.Wood)
		addPart(model, "Head", Enum.PartType.Block, Vector3.new(0.85, 0.45, 0.45), Vector3.new(0, 0, -0.7), GRAPHITE, Enum.Material.Metal)
		addPart(model, "Accent", Enum.PartType.Block, Vector3.new(0.88, 0.08, 0.48), Vector3.new(0, 0, -0.7), ACCENT, Enum.Material.Metal)
	elseif index == 2 then
		-- C4: компактный заряд с accent-проводом.
		addPart(model, "Charge", Enum.PartType.Block, Vector3.new(0.65, 0.35, 0.45), Vector3.new(0, 0, -0.25), Color3.fromRGB(65, 85, 60), Enum.Material.Metal)
		addPart(model, "Wire", Enum.PartType.Cylinder, Vector3.new(0.08, 0.08, 0.5), Vector3.new(0.2, 0.2, -0.25), ACCENT, Enum.Material.Metal)
	elseif index == 3 then
		-- Горелка: баллон и узкое сопло.
		addPart(model, "Tank", Enum.PartType.Cylinder, Vector3.new(0.45, 0.45, 0.9), Vector3.new(0, 0, 0), RED, Enum.Material.Metal)
		addPart(model, "Nozzle", Enum.PartType.Cylinder, Vector3.new(0.12, 0.12, 0.8), Vector3.new(0, 0, -0.75), GRAPHITE, Enum.Material.Metal)
	elseif index == 4 then
		-- Огнетушитель: красный баллон и шланг.
		addPart(model, "Tank", Enum.PartType.Cylinder, Vector3.new(0.5, 0.5, 1.0), Vector3.new(0, 0, 0), RED, Enum.Material.Metal)
		addPart(model, "Hose", Enum.PartType.Cylinder, Vector3.new(0.1, 0.1, 0.9), Vector3.new(0.25, -0.1, -0.55), DARK, Enum.Material.Rubber)
	elseif index == 5 then
		-- Дробовик: длинный ствол, стволовая коробка и приклад.
		addPart(model, "Barrel", Enum.PartType.Cylinder, Vector3.new(0.16, 0.16, 1.5), Vector3.new(0, 0.1, -0.65), GRAPHITE, Enum.Material.Metal)
		addPart(model, "Receiver", Enum.PartType.Block, Vector3.new(0.35, 0.35, 0.65), Vector3.new(0, 0, 0.25), DARK, Enum.Material.Metal)
		addPart(model, "Stock", Enum.PartType.Block, Vector3.new(0.3, 0.35, 0.65), Vector3.new(0, -0.1, 0.85), WOOD, Enum.Material.Wood)
	elseif index == 6 then
		-- РПГ: тубус и яркая боевая часть.
		addPart(model, "Tube", Enum.PartType.Cylinder, Vector3.new(0.28, 0.28, 1.8), Vector3.new(0, 0, -0.35), GRAPHITE, Enum.Material.Metal)
		addPart(model, "Warhead", Enum.PartType.Cone, Vector3.new(0.42, 0.42, 0.6), Vector3.new(0, 0, -1.35), ACCENT, Enum.Material.Metal)
	elseif index == 7 then
		-- Динамит: красные шашки и фитиль.
		addPart(model, "Dynamite", Enum.PartType.Cylinder, Vector3.new(0.35, 0.35, 0.9), Vector3.new(0, 0, -0.25), RED, Enum.Material.Wood)
		addPart(model, "Fuse", Enum.PartType.Cylinder, Vector3.new(0.06, 0.06, 0.45), Vector3.new(0.15, 0.25, -0.25), DARK, Enum.Material.Rubber)
	elseif index == 8 then
		-- Доски: две деревянные заготовки для моста.
		addPart(model, "PlankA", Enum.PartType.Block, Vector3.new(0.25, 0.15, 1.5), Vector3.new(-0.15, 0, -0.35), WOOD, Enum.Material.Wood)
		addPart(model, "PlankB", Enum.PartType.Block, Vector3.new(0.25, 0.15, 1.5), Vector3.new(0.15, 0.15, -0.35), WOOD, Enum.Material.Wood)
	else
		-- Петарда: небольшой красный заряд.
		addPart(model, "Firecracker", Enum.PartType.Cylinder, Vector3.new(0.22, 0.22, 0.65), Vector3.new(0, 0, -0.25), RED, Enum.Material.Wood)
		addPart(model, "Fuse", Enum.PartType.Cylinder, Vector3.new(0.05, 0.05, 0.3), Vector3.new(0.1, 0.2, -0.25), DARK, Enum.Material.Rubber)
	end

	currentModel = model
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


function ViewModel.initialize(localPlayer)
	player = localPlayer
	camera = workspace.CurrentCamera

	animationValues = Instance.new("Folder")
	animationValues.Name = "ViewModelAnimation"
	animationValues.Parent = camera
	createAnimationValue("Recoil")
	createAnimationValue("Swing")
	createAnimationValue("Reload")

	local bobTime = 0
	local swayX = 0
	local swayY = 0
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

		-- Инерция возникает от изменения look вектора камеры, оси обзора не переворачиваются.
		local look = camera.CFrame.LookVector
		local lookDelta = look - previousLook
		previousLook = look
		local right = camera.CFrame.RightVector
		local up = camera.CFrame.UpVector
		local interpolation = 1 - math.exp(-deltaTime * 10)
		local targetSwayX = math.clamp(lookDelta:Dot(right) * 7, -0.14, 0.14)
		local targetSwayY = math.clamp(lookDelta:Dot(up) * 7, -0.14, 0.14)
		swayX += (targetSwayX - swayX) * interpolation
		swayY += (targetSwayY - swayY) * interpolation

		local bobOffset = isMoving and Vector3.new(
			math.sin(bobTime * 0.5) * 0.025,
			math.abs(math.sin(bobTime)) * 0.035,
			0
		) or Vector3.zero
		local recoil = animationValues.Recoil.Value
		local swing = animationValues.Swing.Value
		local reload = animationValues.Reload.Value
		local offset = Vector3.new(
			1.1 + swayX + bobOffset.X,
			-0.65 + swayY + bobOffset.Y - recoil * 0.12 - reload * 0.25,
			-1.8 + recoil * 0.18
		)
		local rotation = CFrame.fromEulerAngles(swing * 0.5 + reload * 0.4, swayX * 0.8, swing * 0.3)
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
		animationValues.Recoil.Value = 1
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

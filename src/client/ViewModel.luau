-- Локальная 3D-модель инструмента в правой нижней части экрана.
-- Каждая деталь хранит локальное CFrame относительно Handle, поэтому модель
-- остаётся собранной при покачивании, sway, отдаче и смене инструмента.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ViewModel = {}

local player = nil
local camera = nil
local enabled = false
local currentIndex = 1
local currentModel = nil
local currentHandle = nil
local currentDetails = {}
local animationValues = nil
local animationTweens = {}

local GRAPHITE = Color3.fromRGB(45, 50, 55)
local DARK = Color3.fromRGB(22, 26, 30)
local METAL = Color3.fromRGB(125, 130, 135)
local ACCENT = Color3.fromRGB(245, 175, 25)
local WOOD = Color3.fromRGB(125, 82, 45)
local LIGHT_WOOD = Color3.fromRGB(190, 145, 90)
local RED = Color3.fromRGB(180, 55, 45)
local BLUE = Color3.fromRGB(45, 110, 210)
local COPPER = Color3.fromRGB(190, 120, 60)
local GREEN = Color3.fromRGB(45, 75, 55)
local WHITE = Color3.fromRGB(225, 230, 232)
local BLACK = Color3.fromRGB(15, 15, 18)

-- WoodPlanks доступен не во всех версиях Studio, поэтому используем безопасный fallback.
local WOOD_PLANKS = Enum.Material.Wood
pcall(function()
	WOOD_PLANKS = Enum.Material.WoodPlanks
end)

local FORWARD_CYLINDER_ROTATION = CFrame.Angles(math.pi / 2, 0, 0)


local function createAnimationValue(name)
	local value = Instance.new("NumberValue")
	value.Name = name
	value.Value = 0
	value.Parent = animationValues
	return value
end


local function configurePart(part)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
end


-- Регистрирует деталь с точным локальным преобразованием относительно Handle.
local function registerDetail(handle, part, offset, rotation)
	local localCFrame = CFrame.new(offset) * (rotation or CFrame.identity)
	part.Parent = handle
	part.CFrame = handle.CFrame * localCFrame
	table.insert(currentDetails, { Part = part, LocalCFrame = localCFrame })
	return part
end


local function addBlock(handle, name, size, offset, color, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Block
	part.Size = size
	part.Color = color
	part.Material = material
	configurePart(part)
	return registerDetail(handle, part, offset)
end


local function addCylinder(handle, name, diameter, length, offset, color, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Cylinder
	-- Высота цилиндра всегда находится в локальной Y; поворот направляет её вдоль -Z.
	part.Size = Vector3.new(diameter, length, diameter)
	part.Color = color
	part.Material = material
	configurePart(part)
	return registerDetail(handle, part, offset, FORWARD_CYLINDER_ROTATION)
end


local function addBall(handle, name, diameter, offset, color, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(diameter, diameter, diameter)
	part.Color = color
	part.Material = material
	configurePart(part)
	return registerDetail(handle, part, offset)
end


local function startBlinking(part)
	task.spawn(function()
		while part.Parent and camera and part:IsDescendantOf(camera) do
			part.Transparency = 0.05
			task.wait(0.35)
			if not part.Parent or not part:IsDescendantOf(camera) then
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


-- Все преобразования применяются через Handle и сохранённые локальные CFrame.
local function setModelTransform(target)
	if not currentHandle or not currentHandle.Parent then
		return
	end
	currentHandle.CFrame = target
	for _, detail in ipairs(currentDetails) do
		if detail.Part.Parent then
			detail.Part.CFrame = currentHandle.CFrame * detail.LocalCFrame
		end
	end
end


local function buildSledge(handle)
	addBlock(handle, "WoodHandle", Vector3.new(0.14, 0.14, 1.35), Vector3.new(0, -0.1, 0), WOOD, Enum.Material.Wood)
	addBlock(handle, "HammerHead", Vector3.new(0.78, 0.34, 0.34), Vector3.new(0, 0, -0.72), METAL, Enum.Material.Metal)
	addBlock(handle, "Grip", Vector3.new(0.2, 0.2, 0.42), Vector3.new(0, -0.1, 0.45), DARK, Enum.Material.Rubber)
end


local function buildC4(handle)
	addBlock(handle, "Charge", Vector3.new(0.65, 0.32, 0.42), Vector3.new(0, 0, -0.25), GRAPHITE, Enum.Material.SmoothPlastic)
	addBlock(handle, "StrapLeft", Vector3.new(0.08, 0.36, 0.44), Vector3.new(-0.2, 0, -0.25), BLACK, Enum.Material.Rubber)
	addBlock(handle, "StrapRight", Vector3.new(0.08, 0.36, 0.44), Vector3.new(0.2, 0, -0.25), BLACK, Enum.Material.Rubber)
	local led = addBall(handle, "Led", 0.1, Vector3.new(0, 0.22, -0.35), Color3.fromRGB(255, 70, 45), Enum.Material.Neon)
	startBlinking(led)
end


local function buildBurner(handle)
	addCylinder(handle, "GasTank", 0.42, 0.75, Vector3.new(0, 0, 0), BLUE, Enum.Material.Metal)
	addCylinder(handle, "CopperNozzle", 0.08, 0.65, Vector3.new(0, 0, -0.65), COPPER, Enum.Material.Metal)
	addCylinder(handle, "NozzleTip", 0.14, 0.16, Vector3.new(0, 0, -1.02), DARK, Enum.Material.Metal)
	addBlock(handle, "Grip", Vector3.new(0.18, 0.3, 0.2), Vector3.new(0, -0.28, 0.2), DARK, Enum.Material.Rubber)
end


local function buildExtinguisher(handle)
	addCylinder(handle, "Tank", 0.5, 0.9, Vector3.new(0, 0, 0), RED, Enum.Material.SmoothPlastic)
	addCylinder(handle, "Top", 0.22, 0.18, Vector3.new(0, 0, 0.5), DARK, Enum.Material.Metal)
	addBlock(handle, "Handle", Vector3.new(0.18, 0.3, 0.18), Vector3.new(0, 0.35, 0.25), DARK, Enum.Material.Rubber)
	addCylinder(handle, "Hose", 0.07, 0.7, Vector3.new(0.3, -0.1, -0.45), BLACK, Enum.Material.Rubber)
	addCylinder(handle, "Nozzle", 0.14, 0.25, Vector3.new(0.3, -0.1, -0.9), GRAPHITE, Enum.Material.Metal)
	addBall(handle, "Gauge", 0.16, Vector3.new(-0.25, 0.22, -0.25), WHITE, Enum.Material.SmoothPlastic)
end


local function buildShotgun(handle)
	addCylinder(handle, "Barrel", 0.13, 1.45, Vector3.new(0, 0.1, -0.65), DARK, Enum.Material.Metal)
	addBlock(handle, "Receiver", Vector3.new(0.32, 0.3, 0.6), Vector3.new(0, 0, 0.25), GRAPHITE, Enum.Material.Metal)
	addBlock(handle, "ForeEnd", Vector3.new(0.22, 0.18, 0.5), Vector3.new(0, -0.1, -0.45), WOOD, Enum.Material.Wood)
	addBlock(handle, "Stock", Vector3.new(0.28, 0.3, 0.65), Vector3.new(0, -0.1, 0.85), WOOD, Enum.Material.Wood)
	addBlock(handle, "Grip", Vector3.new(0.18, 0.32, 0.2), Vector3.new(0, -0.25, 0.35), DARK, Enum.Material.Rubber)
end


local function buildRPG(handle)
	addCylinder(handle, "LaunchTube", 0.26, 1.7, Vector3.new(0, 0, -0.35), GREEN, Enum.Material.Metal)
	addCylinder(handle, "Rear", 0.32, 0.25, Vector3.new(0, 0, 0.65), DARK, Enum.Material.Metal)
	-- Enum.PartType.Cone не существует: конус приближаем цилиндром и закруглённым наконечником.
	addCylinder(handle, "Warhead", 0.4, 0.5, Vector3.new(0, 0, -1.25), GREEN, Enum.Material.Metal)
	addBall(handle, "WarheadTip", 0.28, Vector3.new(0, 0, -1.58), ACCENT, Enum.Material.Metal)
	addBlock(handle, "Sight", Vector3.new(0.12, 0.18, 0.3), Vector3.new(0, 0.3, -0.1), DARK, Enum.Material.Metal)
	addBlock(handle, "Grip", Vector3.new(0.18, 0.35, 0.2), Vector3.new(0, -0.25, 0.25), DARK, Enum.Material.Rubber)
end


local function buildDynamite(handle)
	for index, x in ipairs({ -0.2, 0, 0.2 }) do
		addCylinder(handle, "DynamiteStick" .. index, 0.18, 0.65, Vector3.new(x, 0, -0.25), RED, Enum.Material.Wood)
	end
	addBlock(handle, "TapeA", Vector3.new(0.68, 0.2, 0.08), Vector3.new(0, 0, -0.05), BLACK, Enum.Material.Rubber)
	addBlock(handle, "TapeB", Vector3.new(0.68, 0.2, 0.08), Vector3.new(0, 0, -0.45), BLACK, Enum.Material.Rubber)
	addBlock(handle, "Fuse", Vector3.new(0.04, 0.35, 0.04), Vector3.new(0, 0.28, -0.25), WHITE, Enum.Material.Rubber)
end


local function buildPlanks(handle)
	addBlock(handle, "PlankA", Vector3.new(0.55, 0.1, 1.2), Vector3.new(0, 0, -0.35), LIGHT_WOOD, WOOD_PLANKS)
	addBlock(handle, "PlankB", Vector3.new(0.55, 0.1, 1.2), Vector3.new(0, 0.14, -0.35), LIGHT_WOOD, WOOD_PLANKS)
end


local function buildFirecracker(handle)
	addCylinder(handle, "Body", 0.18, 0.5, Vector3.new(0, 0, -0.25), RED, Enum.Material.SmoothPlastic)
	addCylinder(handle, "Band", 0.2, 0.07, Vector3.new(0, 0, -0.1), BLACK, Enum.Material.Rubber)
	addBlock(handle, "Fuse", Vector3.new(0.03, 0.25, 0.03), Vector3.new(0.08, 0.22, -0.25), WHITE, Enum.Material.Rubber)
end


local BUILDERS = {
	buildSledge,
	buildC4,
	buildBurner,
	buildExtinguisher,
	buildShotgun,
	buildRPG,
	buildDynamite,
	buildPlanks,
	buildFirecracker,
}


local function buildModel(index)
	if currentModel then
		currentModel:Destroy()
	end
	currentModel = nil
	currentHandle = nil
	currentDetails = {}

	local model = Instance.new("Model")
	model.Name = "BlocksDownViewModel"
	model.Parent = camera

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Shape = Enum.PartType.Block
	handle.Size = Vector3.new(0.18, 0.18, 0.5)
	handle.Color = DARK
	handle.Material = Enum.Material.SmoothPlastic
	handle.Transparency = 0.15
	configurePart(handle)
	handle.CFrame = camera.CFrame * CFrame.new(1.1, -0.65, -1.8)
	handle.Parent = model
	model.PrimaryPart = handle

	currentModel = model
	currentHandle = handle
	local builder = BUILDERS[index] or BUILDERS[1]
	builder(handle)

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
		if not enabled or not currentModel or not currentModel.Parent or not currentHandle then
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
		setModelTransform(camera.CFrame * CFrame.new(offset) * rotation)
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

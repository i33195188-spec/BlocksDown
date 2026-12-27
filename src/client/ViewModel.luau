-- Локальная 3D-модель инструмента в правой нижней части экрана.
-- Невидимый Handle задаёт общее преобразование, а видимые детали находятся
-- прямо в Model и каждый кадр получают CFrame = корневой объект * localCFrame.
-- Это исключает двойной поворот вложенных деталей и разъезжание модели.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ViewModel = {}

local player = nil
local camera = nil
local enabled = false
local currentIndex = 1
local currentModel = nil
local currentRoot = nil
local currentDetails = {}
local animationValues = nil
local animationTweens = {}
local sledgeAnimationVersion = 0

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

-- WoodPlanks доступен не во всех версиях Studio, поэтому используем fallback.
local WOOD_PLANKS = Enum.Material.Wood
pcall(function()
	WOOD_PLANKS = Enum.Material.WoodPlanks
end)

-- Цилиндр по умолчанию направлен вдоль -Z; вертикальный поворот оставляет ось +Y.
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


-- Деталь получает только локальное преобразование относительно общего корневого объекта.
local function registerDetail(parent, part, localCFrame)
	part.Parent = parent
	part.CFrame = currentRoot.CFrame * localCFrame
	table.insert(currentDetails, { Part = part, LocalCFrame = localCFrame })
	return part
end


local function addBlock(parent, name, size, offset, color, material, rotation)
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Block
	part.Size = size
	part.Color = color
	part.Material = material
	configurePart(part)
	return registerDetail(parent, part, CFrame.new(offset) * (rotation or CFrame.identity))
end


local function addCylinder(parent, name, diameter, length, offset, color, material, rotation)
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Cylinder
	-- Высота цилиндра всегда находится в локальной Y.
	part.Size = Vector3.new(diameter, length, diameter)
	part.Color = color
	part.Material = material
	configurePart(part)
	return registerDetail(parent, part, CFrame.new(offset) * (rotation or FORWARD_CYLINDER_ROTATION))
end


local function addBall(parent, name, diameter, offset, color, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(diameter, diameter, diameter)
	part.Color = color
	part.Material = material
	configurePart(part)
	return registerDetail(parent, part, CFrame.new(offset))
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


local function cancelSledgeAnimation()
	sledgeAnimationVersion += 1
	if animationTweens.Swing then
		animationTweens.Swing:Cancel()
	end
	if animationValues then
		animationValues.Swing.Value = 0
	end
end


-- Замах назад, затем резкое движение сверху вниз и мягкое возвращение.
local function playSledgeAnimation()
	cancelSledgeAnimation()
	local version = sledgeAnimationVersion
	local value = animationValues.Swing

	local function tweenTo(target, duration, style, direction)
		if version ~= sledgeAnimationVersion or not enabled or currentIndex ~= 1 then
			return false
		end
		local tween = TweenService:Create(value, TweenInfo.new(duration, style, direction), { Value = target })
		animationTweens.Swing = tween
		tween:Play()
		return true
	end

	task.spawn(function()
		if not tweenTo(1, 0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out) then
			return
		end
		task.wait(0.14)
		if not tweenTo(-1, 0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In) then
			return
		end
		task.wait(0.18)
		tweenTo(0, 0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	end)
end


-- Общее преобразование применяется к корневому объекту и всем прямым потомкам модели.
local function setModelTransform(target)
	if not currentRoot or not currentRoot.Parent then
		return
	end
	currentRoot.CFrame = target
	for _, detail in ipairs(currentDetails) do
		if detail.Part.Parent then
			detail.Part.CFrame = target * detail.LocalCFrame
		end
	end
end


local function buildSledge(model)
	-- Рукоять стоит по +Y и наклонена вперёд на 18 градусов.
	local forwardTilt = CFrame.Angles(-math.rad(18), 0, 0)
	addBlock(model, "WoodHandle", Vector3.new(0.14, 1.35, 0.14), Vector3.new(0, 0, 0), WOOD, Enum.Material.Wood, forwardTilt)
	-- Боек находится ровно на верхнем конце рукояти и расположен поперёк по X.
	addBlock(model, "HammerHead", Vector3.new(0.82, 0.32, 0.32), Vector3.new(0, 0.64, -0.21), METAL, Enum.Material.Metal, forwardTilt)
	addBlock(model, "Grip", Vector3.new(0.2, 0.36, 0.2), Vector3.new(0, -0.52, 0.16), DARK, Enum.Material.Rubber, forwardTilt)
end


local function buildC4(model)
	addBlock(model, "Charge", Vector3.new(0.65, 0.32, 0.42), Vector3.new(0, 0, -0.25), GRAPHITE, Enum.Material.SmoothPlastic)
	addBlock(model, "StrapLeft", Vector3.new(0.08, 0.36, 0.44), Vector3.new(-0.2, 0, -0.25), BLACK, Enum.Material.Rubber)
	addBlock(model, "StrapRight", Vector3.new(0.08, 0.36, 0.44), Vector3.new(0.2, 0, -0.25), BLACK, Enum.Material.Rubber)
	local led = addBall(model, "Led", 0.1, Vector3.new(0, 0.22, -0.35), Color3.fromRGB(255, 70, 45), Enum.Material.Neon)
	startBlinking(led)
end


local function buildBurner(model)
	-- Синий баллон стоит вертикально, медная трубка выходит вперёд по -Z.
	addCylinder(model, "GasTank", 0.42, 0.75, Vector3.new(0, 0, 0), BLUE, Enum.Material.Metal, CFrame.identity)
	addCylinder(model, "CopperNozzle", 0.08, 0.65, Vector3.new(0, 0.1, -0.55), COPPER, Enum.Material.Metal)
	addCylinder(model, "NozzleTip", 0.14, 0.16, Vector3.new(0, 0.1, -0.92), DARK, Enum.Material.Metal)
	addBlock(model, "Grip", Vector3.new(0.18, 0.3, 0.2), Vector3.new(0, -0.48, 0.12), DARK, Enum.Material.Rubber)
end


local function buildExtinguisher(model)
	-- Красный вертикальный баллон с верхним клапаном, шлангом и раструбом.
	addCylinder(model, "Tank", 0.5, 0.9, Vector3.new(0, 0, 0), RED, Enum.Material.SmoothPlastic, CFrame.identity)
	addCylinder(model, "Top", 0.22, 0.18, Vector3.new(0, 0.52, 0), DARK, Enum.Material.Metal, CFrame.identity)
	addBlock(model, "Handle", Vector3.new(0.18, 0.3, 0.18), Vector3.new(0, 0.72, 0.12), DARK, Enum.Material.Rubber)
	addCylinder(model, "Hose", 0.07, 0.7, Vector3.new(0.3, -0.05, -0.45), BLACK, Enum.Material.Rubber)
	addCylinder(model, "Nozzle", 0.14, 0.25, Vector3.new(0.3, -0.05, -0.9), GRAPHITE, Enum.Material.Metal)
	addBall(model, "Gauge", 0.16, Vector3.new(-0.25, 0.25, -0.2), WHITE, Enum.Material.SmoothPlastic)
end


local function buildShotgun(model)
	-- Ствол и цевьё смотрят строго вперёд, деревянный приклад остаётся сзади.
	addCylinder(model, "Barrel", 0.13, 1.45, Vector3.new(0, 0.1, -0.65), DARK, Enum.Material.Metal)
	addBlock(model, "Receiver", Vector3.new(0.32, 0.3, 0.6), Vector3.new(0, 0, 0.25), GRAPHITE, Enum.Material.Metal)
	addBlock(model, "ForeEnd", Vector3.new(0.22, 0.18, 0.5), Vector3.new(0, -0.1, -0.45), WOOD, Enum.Material.Wood)
	addBlock(model, "Stock", Vector3.new(0.28, 0.3, 0.65), Vector3.new(0, -0.1, 0.85), WOOD, Enum.Material.Wood)
	addBlock(model, "Grip", Vector3.new(0.18, 0.32, 0.2), Vector3.new(0, -0.25, 0.35), DARK, Enum.Material.Rubber)
end


local function buildRPG(model)
	-- Труба смотрит по -Z; ступенчатый наконечник заменяет несуществующий Cone.
	addCylinder(model, "LaunchTube", 0.26, 1.7, Vector3.new(0, 0, -0.35), GREEN, Enum.Material.Metal)
	addCylinder(model, "Rear", 0.32, 0.25, Vector3.new(0, 0, 0.65), DARK, Enum.Material.Metal)
	addCylinder(model, "WarheadBase", 0.4, 0.35, Vector3.new(0, 0, -1.25), GREEN, Enum.Material.Metal)
	addCylinder(model, "WarheadMid", 0.25, 0.25, Vector3.new(0, 0, -1.5), GREEN, Enum.Material.Metal)
	addBall(model, "WarheadTip", 0.14, Vector3.new(0, 0, -1.68), ACCENT, Enum.Material.Metal)
	addBlock(model, "Sight", Vector3.new(0.12, 0.18, 0.3), Vector3.new(0, 0.3, -0.1), DARK, Enum.Material.Metal)
	addBlock(model, "Grip", Vector3.new(0.18, 0.35, 0.2), Vector3.new(0, -0.25, 0.25), DARK, Enum.Material.Rubber)
end


local function buildDynamite(model)
	-- Три вертикальные красные шашки стянуты чёрной лентой, фитиль сверху.
	for index, x in ipairs({ -0.2, 0, 0.2 }) do
		addCylinder(model, "DynamiteStick" .. index, 0.18, 0.65, Vector3.new(x, 0, 0), RED, Enum.Material.Wood, CFrame.identity)
	end
	addBlock(model, "TapeA", Vector3.new(0.68, 0.08, 0.22), Vector3.new(0, 0.18, 0), BLACK, Enum.Material.Rubber)
	addBlock(model, "TapeB", Vector3.new(0.68, 0.08, 0.22), Vector3.new(0, -0.18, 0), BLACK, Enum.Material.Rubber)
	addBlock(model, "Fuse", Vector3.new(0.04, 0.35, 0.04), Vector3.new(0, 0.48, 0), WHITE, Enum.Material.Rubber)
end


local function buildPlanks(model)
	-- Одна аккуратная деревянная доска в руке без лишних деталей.
	addBlock(model, "Plank", Vector3.new(0.5, 0.12, 1.25), Vector3.new(0, 0, -0.25), LIGHT_WOOD, WOOD_PLANKS)
end


local function buildFirecracker(model)
	addCylinder(model, "Body", 0.18, 0.5, Vector3.new(0, 0, 0), RED, Enum.Material.SmoothPlastic, CFrame.identity)
	addCylinder(model, "Band", 0.2, 0.07, Vector3.new(0, 0.1, 0), BLACK, Enum.Material.Rubber, CFrame.identity)
	addBlock(model, "Fuse", Vector3.new(0.03, 0.25, 0.03), Vector3.new(0.06, 0.38, 0), WHITE, Enum.Material.Rubber)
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
	cancelSledgeAnimation()
	if currentModel then
		currentModel:Destroy()
	end
	currentModel = nil
	currentRoot = nil
	currentDetails = {}

	local model = Instance.new("Model")
	model.Name = "BlocksDownViewModel"
	model.Parent = camera

	-- Невидимая основная деталь задаёт общее преобразование модели.
	local root = Instance.new("Part")
	root.Name = "Handle"
	root.Shape = Enum.PartType.Block
	root.Size = Vector3.new(0.01, 0.01, 0.01)
	root.Transparency = 1
	configurePart(root)
	root.CFrame = camera.CFrame * CFrame.new(1.1, -0.65, -1.8)
	root.Parent = model
	model.PrimaryPart = root

	currentModel = model
	currentRoot = root
	local builder = BUILDERS[index] or BUILDERS[1]
	builder(model)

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
		if not enabled or not currentModel or not currentModel.Parent or not currentRoot then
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
		local strike = currentIndex == 1 and math.max(0, -swing) or 0
		local offset = Vector3.new(
			1.1 + swayX + math.sin(bobTime * 0.5) * 0.02,
			-0.65 + swayY + bobSpring - recoil * 0.12 - reload * 0.25 - equip * 0.8 - strike * 0.08,
			-1.8 + recoil * 0.18 + equip * 0.3 - strike * 0.12
		)
		local swingPitch = currentIndex == 1 and swing * 0.7 or swing * 0.5
		local rotation = CFrame.fromEulerAngles(
			swingPitch + reload * 0.4 + equip * 0.5,
			swayX * 0.8 + swayRoll,
			swing * 0.3 + swayRoll
		)
		setModelTransform(camera.CFrame * CFrame.new(offset) * rotation)
	end)
end


function ViewModel.setEnabled(value)
	enabled = value
	if not value then
		cancelSledgeAnimation()
	end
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
		playSledgeAnimation()
		return
	end
	cancelSledgeAnimation()
	local strength = index == 6 and 1 or (index == 5 and 0.8 or 0.45)
	animationValues.Recoil.Value = strength
	tweenValue("Recoil", 0, index == 6 and 0.35 or 0.18)
end


function ViewModel.playReload()
	if not enabled then
		return
	end
	animationValues.Reload.Value = 1
	tweenValue("Reload", 0, 0.8)
end


return ViewModel

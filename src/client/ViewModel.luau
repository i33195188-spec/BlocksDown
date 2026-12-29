-- Локальная 3D-модель инструмента в правой нижней части экрана.
-- Модели берутся из ReplicatedStorage.WeaponModels и клонируются при выборе слота.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ViewModel = {}

-- Настройки пользовательских моделей: смещение и поворот можно менять независимо.
local WEAPON_MODEL_CONFIG = {
	[1] = {
		Name = "Sledgehammer",
		Transform = CFrame.new(1.05, -0.60, -1.80) * CFrame.Angles(0, math.rad(-12), 0),
	},
	[2] = {
		Name = "C4",
		Transform = CFrame.new(1.00, -0.55, -1.65) * CFrame.Angles(0, math.rad(-8), 0),
	},
	[3] = {
		Name = "Blowtorch",
		Transform = CFrame.new(0.9, -0.7, -1.4) * CFrame.Angles(0, math.rad(180), 0),
		AlignLongestAxisToForward = true,
	},
	[4] = {
		Name = "Extinguisher",
		Transform = CFrame.new(1.15, -0.72, -1.95) * CFrame.Angles(math.rad(-8), math.rad(-10), math.rad(90)),
	},
	[5] = {
		Name = "RPG",
		Transform = CFrame.new(1.0, -0.65, -1.7) * CFrame.Angles(0, math.rad(180), 0),
		AlignLongestAxisToForward = true,
	},
}

local player = nil
local camera = nil
local enabled = false
local currentIndex = 1
local currentModel = nil
local currentModelTransform = nil
local animationValues = nil
local animationTweens = {}
local sledgeAnimationVersion = 0


local function createAnimationValue(name)
	local value = Instance.new("NumberValue")
	value.Name = name
	value.Value = 0
	value.Parent = animationValues
	return value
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


local function removeScripts(model)
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("Script") or descendant:IsA("LocalScript") then
			descendant:Destroy()
		end
	end
end


local function hasBasePart(model)
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			return true
		end
	end
	return false
end


-- Если Handle отсутствует, создаём невидимую основную деталь в центре модели.
local function ensureHandle(model)
	local handle = model:FindFirstChild("Handle", true)
	if handle and handle:IsA("BasePart") then
		model.PrimaryPart = handle
		return handle
	end

	local success, cf, size = pcall(function()
		return model:GetBoundingBox()
	end)
	if not success or not cf or not size then
		return nil
	end

	handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Shape = Enum.PartType.Block
	handle.Size = Vector3.new(0.1, 0.1, 0.1)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.CFrame = cf
	handle.Parent = model
	model.PrimaryPart = handle
	return handle
end


local function hasWeldBetween(part, handle)
	for _, constraint in ipairs(part:GetChildren()) do
		if constraint:IsA("WeldConstraint")
			and ((constraint.Part0 == handle and constraint.Part1 == part)
				or (constraint.Part0 == part and constraint.Part1 == handle)) then
			return true
		end
	end
	return false
end


-- Все детали делаем физически неактивными и свариваем с основным Handle.
local function weldModelParts(model, handle)
	local parts = {}
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
		end
	end

	for _, part in ipairs(parts) do
		part.Anchored = false
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true

		if part ~= handle and not hasWeldBetween(part, handle) then
			pcall(function()
				local weld = Instance.new("WeldConstraint")
				weld.Name = "ViewModelWeld"
				weld.Part0 = handle
				weld.Part1 = part
				weld.Parent = part
			end)
		end
	end
end


-- Клонируем модель и нормализуем её относительно Handle перед анимацией.
local function cloneWeaponModel(source)
	local clone = nil
	local prepared = false
	local success = pcall(function()
		clone = source:Clone()
		removeScripts(clone)
		if not hasBasePart(clone) then
			return
		end
		local handle = ensureHandle(clone)
		if not handle then
			return
		end
		clone:PivotTo(CFrame.identity)
		weldModelParts(clone, handle)
		prepared = true
	end)

	if not success or not prepared or not clone then
		if clone then
			clone:Destroy()
		end
		return nil
	end
	return clone
end


-- Простая полупрозрачная заглушка, если пользовательская модель ещё не добавлена.
local function createFallbackModel()
	local model = Instance.new("Model")
	model.Name = "BlocksDownViewModelFallback"

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Shape = Enum.PartType.Block
	handle.Size = Vector3.new(0.45, 0.45, 0.45)
	handle.Color = Color3.fromRGB(110, 115, 120)
	handle.Material = Enum.Material.SmoothPlastic
	handle.Transparency = 0.65
	handle.Anchored = false
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Parent = model
	model.PrimaryPart = handle
	return model
end


-- Находим самую длинную ось модели и направляем её в -Z камеры без фиксированного угла.
local function getAlignedModelTransform(model: Model, baseTransform: CFrame, alignLongestAxis: boolean?): CFrame
	if not alignLongestAxis then
		return baseTransform
	end
	local success, boundingCFrame, boundingSize = pcall(function()
		return model:GetBoundingBox()
	end)
	if not success or not boundingCFrame or not boundingSize then
		return baseTransform
	end

	local sizeX = math.abs(boundingSize.X)
	local sizeY = math.abs(boundingSize.Y)
	local sizeZ = math.abs(boundingSize.Z)
	local longestAxis = Vector3.new(1, 0, 0)
	if sizeY > sizeX and sizeY >= sizeZ then
		longestAxis = Vector3.new(0, 1, 0)
	elseif sizeZ > sizeX and sizeZ > sizeY then
		longestAxis = Vector3.new(0, 0, 1)
	end

	local worldAxis = (boundingCFrame.Rotation * longestAxis).Unit
	if worldAxis.Magnitude < 0.1 then
		return baseTransform
	end
	-- lookAt направляет -Z вдоль axis; inverse переносит сам axis в -Z.
	local alignment = CFrame.lookAt(Vector3.zero, worldAxis).Rotation:Inverse()
	return baseTransform * alignment
end


local function setModelTransform(target)
	if not currentModel or not currentModel.Parent or not currentModel.PrimaryPart then
		return
	end
	local primary = currentModel.PrimaryPart
	primary.AssemblyLinearVelocity = Vector3.zero
	primary.AssemblyAngularVelocity = Vector3.zero
	-- PivotTo движет всю сваренную сборку, не ломая локальные связи деталей.
	pcall(function()
		currentModel:PivotTo(target)
	end)
end


local function spawnRpgExhaust()
	if not currentModel or not currentModel.Parent or not camera then
		return
	end
	local success, boundsCFrame, boundsSize = pcall(function()
		return currentModel:GetBoundingBox()
	end)
	if not success or not boundsCFrame or not boundsSize then
		return
	end

	local lookDirection = camera.CFrame.LookVector
	local exhaustPosition = boundsCFrame.Position - lookDirection * (boundsSize.Z * 0.5)
	local exhaust = Instance.new("Part")
	exhaust.Name = "RPGViewModelExhaust"
	exhaust.Size = Vector3.new(0.1, 0.1, 0.1)
	exhaust.Transparency = 1
	exhaust.Anchored = true
	exhaust.CanCollide = false
	exhaust.CanQuery = false
	exhaust.CanTouch = false
	exhaust.CFrame = CFrame.lookAt(exhaustPosition, exhaustPosition + lookDirection)
	exhaust.Parent = camera

	local flashLight = Instance.new("PointLight")
	flashLight.Name = "MuzzleFlashLight"
	flashLight.Color = Color3.fromRGB(255, 170, 65)
	flashLight.Brightness = 5
	flashLight.Range = 14
	flashLight.Parent = exhaust
	TweenService:Create(flashLight, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Brightness = 0,
	}):Play()

	local flame = Instance.new("ParticleEmitter")
	flame.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 245, 150)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 120, 25)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(180, 35, 10)),
	})
	flame.Lifetime = NumberRange.new(0.25, 0.5)
	flame.Speed = NumberRange.new(8, 16)
	flame.SpreadAngle = Vector2.new(14, 14)
	flame.EmissionDirection = Enum.NormalId.Back
	flame.LightEmission = 1
	flame.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 2.2),
		NumberSequenceKeypoint.new(0.45, 1.2),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	flame.Parent = exhaust
	flame:Emit(70)

	local smoke = Instance.new("ParticleEmitter")
	smoke.Color = ColorSequence.new(Color3.fromRGB(85, 82, 78), Color3.fromRGB(35, 34, 33))
	smoke.Lifetime = NumberRange.new(0.45, 0.9)
	smoke.Speed = NumberRange.new(5, 11)
	smoke.SpreadAngle = Vector2.new(22, 22)
	smoke.EmissionDirection = Enum.NormalId.Back
	smoke.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.8),
		NumberSequenceKeypoint.new(1, 2.4),
	})
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Parent = exhaust
	smoke:Emit(32)

	task.delay(1.25, function()
		if exhaust.Parent then
			exhaust:Destroy()
		end
	end)
end


local function buildModel(index)
	cancelSledgeAnimation()
	if currentModel then
		currentModel:Destroy()
	end
	currentModel = nil

	local config = WEAPON_MODEL_CONFIG[index] or WEAPON_MODEL_CONFIG[1]
	local modelsFolder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local source = modelsFolder and modelsFolder:FindFirstChild(config.Name)
	local model = nil
	if source and source:IsA("Model") then
		model = cloneWeaponModel(source)
	end
	if not model then
		model = createFallbackModel()
	end

	model.Name = "BlocksDownViewModel"
	currentModel = model
	currentModelTransform = getAlignedModelTransform(model, config.Transform, config.AlignLongestAxisToForward)
	model.Parent = camera
	setModelTransform(camera.CFrame * currentModelTransform)

	if animationValues then
		animationValues.Equip.Value = 1
		tweenValue("Equip", 0, 0.35)
	end
end


function ViewModel.initialize(localPlayer)
	if animationValues then
		return
	end
	player = localPlayer
	camera = workspace.CurrentCamera

	animationValues = Instance.new("Folder")
	animationValues.Name = "ViewModelAnimation"
	animationValues.Parent = camera
	createAnimationValue("Recoil")
	createAnimationValue("Swing")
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
		local equip = animationValues.Equip.Value
		local strike = currentIndex == 1 and math.max(0, -swing) or 0
		local animationOffset = Vector3.new(
			swayX + math.sin(bobTime * 0.5) * 0.02,
			swayY + bobSpring - recoil * 0.12 - equip * 0.8 - strike * 0.08,
			recoil * 0.18 + equip * 0.3 - strike * 0.12
		)
		local swingPitch = currentIndex == 1 and swing * 0.7 or swing * 0.5
		local rotation = CFrame.fromEulerAngles(
			swingPitch + equip * 0.5,
			swayX * 0.8 + swayRoll,
			swing * 0.3 + swayRoll
		)
		local config = WEAPON_MODEL_CONFIG[currentIndex] or WEAPON_MODEL_CONFIG[1]
		local baseTransform = currentModelTransform or config.Transform
		setModelTransform(camera.CFrame * baseTransform * CFrame.new(animationOffset) * rotation)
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


-- Погодный режим временно убирает weapon в сторону, не меняя выбранный слот.
function ViewModel.setWeatherMode(value)
	if not currentModel then
		return
	end
	currentModel.Parent = enabled and not value and camera or nil
end


function ViewModel.setWeapon(index)
	currentIndex = math.clamp(index, 1, 5)
	if enabled then
		buildModel(currentIndex)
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
	local strength = index == 5 and 2.1 or (index == 2 and 0.65 or 0.35)
	animationValues.Recoil.Value = strength
	tweenValue("Recoil", 0, index == 5 and 0.36 or (index == 2 and 0.3 or 0.18))
	if index == 5 then
		spawnRpgExhaust()
	end
end


return ViewModel

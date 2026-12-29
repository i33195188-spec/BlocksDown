-- Контроллер камеры "BLOCKS DOWN".
-- В меню включается плавный облет карты (MouseBehavior.Default).
-- В игре — вид от первого лица через LockFirstPerson и CameraType.Custom
-- (без ручного переворота осей), с плавным переходом и скрытым телом персонажа.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CameraController = {}

_G.cursorFree = false

local player = nil
local camera = nil
local settings = nil
local smoothedCameraCFrame = nil

local isInGame = false
local isTransitioning = false

-- Параметры орбитального облета карты в меню.
local orbitConnection = nil
local orbitAngle = 0
local orbitCenter = Vector3.new(0, 2, 0)
local orbitRadius = 120
local orbitHeight = 70
local orbitSpeed = 0.15

-- Переход к первому лицу и эффекты камеры.
local cameraTween = nil
local bobTime = 0
local shakeTime = 0
local shakeStrength = 0
local sprintActive = false
local crouchActive = false
local fovTween = nil
local cameraOffsetTween = nil
local strafeTilt = 0
local hitstopTime = 0
local hitstopCFrame = nil
local fovKick = 0
local fovKickVersion = 0
local concussionBlur = nil
local concussionGui = nil
local concussionEdges = {}
local concussionTweens = {}
local concussionVersion = 0


local function initializeConcussionEffects()
	if concussionBlur and concussionGui then
		return
	end

	concussionBlur = Instance.new("BlurEffect")
	concussionBlur.Name = "BlocksDownConcussionBlur"
	concussionBlur.Size = 0
	concussionBlur.Parent = Lighting

	concussionGui = Instance.new("ScreenGui")
	concussionGui.Name = "BlocksDownConcussion"
	concussionGui.ResetOnSpawn = false
	concussionGui.IgnoreGuiInset = true
	concussionGui.DisplayOrder = 1000
	concussionGui.Enabled = false
	concussionGui.Parent = player:WaitForChild("PlayerGui")

	local red = Color3.fromRGB(220, 20, 20)
	local edges = {
		{ Name = "Left", Position = UDim2.fromScale(0, 0), Size = UDim2.fromScale(0.18, 1), Rotation = 0 },
		{ Name = "Right", Position = UDim2.fromScale(0.82, 0), Size = UDim2.fromScale(0.18, 1), Rotation = 180 },
		{ Name = "Top", Position = UDim2.fromScale(0, 0), Size = UDim2.fromScale(1, 0.18), Rotation = 90 },
		{ Name = "Bottom", Position = UDim2.fromScale(0, 0.82), Size = UDim2.fromScale(1, 0.18), Rotation = 270 },
	}
	for _, edge in ipairs(edges) do
		local frame = Instance.new("Frame")
		frame.Name = edge.Name
		frame.BackgroundColor3 = red
		frame.BackgroundTransparency = 1
		frame.BorderSizePixel = 0
		frame.Position = edge.Position
		frame.Size = edge.Size
		frame.ZIndex = 100
		frame.Parent = concussionGui

		local gradient = Instance.new("UIGradient")
		gradient.Color = ColorSequence.new(red)
		gradient.Rotation = edge.Rotation
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		gradient.Parent = frame
		table.insert(concussionEdges, frame)
	end
end


local function playConcussionEffect()
	initializeConcussionEffects()
	concussionVersion += 1
	local version = concussionVersion
	for _, tween in ipairs(concussionTweens) do
		tween:Cancel()
	end
	table.clear(concussionTweens)

	concussionGui.Enabled = true
	concussionBlur.Size = 20
	local fadeInfo = TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local blurTween = TweenService:Create(concussionBlur, fadeInfo, { Size = 0 })
	table.insert(concussionTweens, blurTween)
	for _, edge in ipairs(concussionEdges) do
		edge.BackgroundTransparency = 0.35
		local edgeTween = TweenService:Create(edge, fadeInfo, { BackgroundTransparency = 1 })
		table.insert(concussionTweens, edgeTween)
		edgeTween:Play()
	end
	blurTween.Completed:Once(function(playbackState)
		if playbackState == Enum.PlaybackState.Completed and concussionVersion == version then
			concussionGui.Enabled = false
		end
	end)
	blurTween:Play()
end


local function listenForConcussionEvents()
	task.spawn(function()
		for _ = 1, 30 do
			local remotes = ReplicatedStorage:FindFirstChild("BlocksDownRemotes")
			local remote = remotes and remotes:FindFirstChild("ConcussionFX")
			if remote and remote:IsA("RemoteEvent") then
				remote.OnClientEvent:Connect(function(position)
					if typeof(position) ~= "Vector3" then
						return
					end
					playConcussionEffect()
				end)
				return
			end
			task.wait(0.5)
		end
	end)
end


-- Полная прозрачность или видимость всех частей персонажа.
local function setCharacterTransparency(character, value)
	for _, descendant in ipairs(character:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.LocalTransparencyModifier = value
		end
	end
end

local function stopOrbit()
	if orbitConnection then
		orbitConnection:Disconnect()
		orbitConnection = nil
	end
end

-- Передача камеры стандартному модулю от первого лица.
local function attachFirstPersonCamera(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	player.CameraMode = _G.cursorFree and Enum.CameraMode.Classic or Enum.CameraMode.LockFirstPerson
	camera.CameraType = Enum.CameraType.Custom
	camera.CameraSubject = humanoid
	camera.FieldOfView = settings.Fov + (sprintActive and 6 or 0) + fovKick
	smoothedCameraCFrame = nil
end


function CameraController.initialize(localPlayer, gameSettings)
	player = localPlayer
	settings = gameSettings
	camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	camera.FieldOfView = settings.Fov
	UserInputService.MouseDeltaSensitivity = settings.MouseSensitivity
	initializeConcussionEffects()
	listenForConcussionEvents()

	if player.Character then
		setCharacterTransparency(player.Character, 1)
	end
	player.CharacterAdded:Connect(function(character)
		setCharacterTransparency(character, 1)
		-- После возрождения в игре сразу возвращаем камеру от первого лица.
		if isInGame and not isTransitioning then
			attachFirstPersonCamera(character)
		end
	end)

	-- Эффекты от первого лица: покачивание при ходьбе и тряска при взрывах.
	-- Обработчик подключён позже стандартного модуля камеры, поэтому поправки
	-- применяются поверх его CFrame и не накапливаются между кадрами.
	RunService.RenderStepped:Connect(function(deltaTime)
		if not isInGame or isTransitioning then
			return
		end
		local character = player.Character
		if not character then
			return
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid or camera.CameraSubject ~= humanoid then
			return
		end

		if hitstopTime > 0 and hitstopCFrame then
			hitstopTime = math.max(0, hitstopTime - deltaTime)
			camera.CFrame = hitstopCFrame
			return
		end
		hitstopCFrame = nil

		-- Сглаживаем целевой CFrame стандартной FP-камеры без ручного поворота осей.
		local targetCFrame = camera.CFrame
		if not smoothedCameraCFrame then
			smoothedCameraCFrame = targetCFrame
		end
		local cameraInterpolation = 1 - math.exp(-deltaTime * 18)
		smoothedCameraCFrame = smoothedCameraCFrame:Lerp(targetCFrame, cameraInterpolation)
		camera.CFrame = smoothedCameraCFrame

		local strafe = math.clamp(humanoid.MoveDirection:Dot(camera.CFrame.RightVector), -1, 1)
		local targetTilt = -strafe * (sprintActive and math.rad(5) or math.rad(2))
		local tiltInterpolation = 1 - math.exp(-deltaTime * 10)
		strafeTilt += (targetTilt - strafeTilt) * tiltInterpolation

		if settings.WalkBob and humanoid.MoveDirection.Magnitude > 0.1 then
			bobTime += deltaTime * 9
			local bobOffset = CFrame.new(
				math.sin(bobTime * 0.5) * 0.04,
				math.abs(math.sin(bobTime)) * 0.05,
				0
			) * CFrame.fromEulerAngles(0, 0, math.sin(bobTime * 0.5) * 0.01)
			camera.CFrame *= bobOffset
		end
		camera.CFrame *= CFrame.fromEulerAngles(0, 0, strafeTilt)

		if settings.CameraShake and shakeTime > 0 then
			shakeTime -= deltaTime
			local strength = shakeStrength * math.clamp(shakeTime / 0.35, 0, 1)
			local shakeOffset = CFrame.fromEulerAngles(
				math.sin(shakeTime * 58) * strength * 0.04,
				math.sin(shakeTime * 64) * strength * 0.035,
				math.sin(shakeTime * 72) * strength * 0.05
			)
			camera.CFrame *= shakeOffset
		end
		hitstopCFrame = camera.CFrame
	end)
end


-- Режим меню: курсор свободен, камера плавно облелетает карту по кругу.
function CameraController.enterOrbit()
	isInGame = false
	isTransitioning = false
	sprintActive = false
	crouchActive = false
	if fovTween then
		fovTween:Cancel()
		fovTween = nil
	end
	if cameraOffsetTween then
		cameraOffsetTween:Cancel()
		cameraOffsetTween = nil
	end
	if camera and settings then
		camera.FieldOfView = settings.Fov
	end
	fovKick = 0
	fovKickVersion += 1
	hitstopTime = 0
	hitstopCFrame = nil
	if player and player.Character then
		local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.CameraOffset = Vector3.zero
		end
	end
	smoothedCameraCFrame = nil
	if cameraTween then
		cameraTween:Cancel()
		cameraTween = nil
	end
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = true
	camera.CameraType = Enum.CameraType.Custom
	-- Отключаем привязку к персонажу, чтобы стандартная камера не спорила с облётом.
	pcall(function()
		camera.CameraSubject = nil
	end)
	if player.Character then
		setCharacterTransparency(player.Character, 0)
	end
	if orbitConnection then
		return
	end
	orbitConnection = RunService.RenderStepped:Connect(function(deltaTime)
		orbitAngle += deltaTime * orbitSpeed
		local position = orbitCenter + Vector3.new(
			math.cos(orbitAngle) * orbitRadius,
			orbitHeight,
			math.sin(orbitAngle) * orbitRadius
		)
		camera.CFrame = CFrame.lookAt(position, orbitCenter)
	end)
end


-- Режим игры: плавный переход камеры к голове и вид от первого лица.
function CameraController.enterFirstPerson()
	if isInGame then
		return true
	end
	-- Персонажа загружает только сервер после выбора карты.
	local character = player.Character or player:WaitForChild("Character", 10)
	if not character then
		warn("BlocksDown: персонаж не загружен сервером")
		return false
	end
	isInGame = true
	_G.cursorFree = false
	stopOrbit()
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	UserInputService.MouseIconEnabled = false
	setCharacterTransparency(character, 1)

	-- Плавный переход (Lerp) камеры из орбиты к голове персонажа.
	local head = character:WaitForChild("Head")
	isTransitioning = true
	cameraTween = TweenService:Create(camera, TweenInfo.new(0.6, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
		CFrame = head.CFrame,
	})
	cameraTween.Completed:Connect(function()
		cameraTween = nil
		isTransitioning = false
		if isInGame then
			attachFirstPersonCamera(character)
		end
	end)
	cameraTween:Play()
	return true
end


-- Включает тряску камеры (вызывается игровыми системами при взрывах и ударах).
function CameraController.addShake(strength, duration)
	shakeStrength = math.max(shakeStrength, strength)
	shakeTime = math.max(shakeTime, duration)
end


-- Плавно применяет угол обзора с небольшим бонусом для спринта.
function CameraController.applyFov(duration)
	if not camera or not settings then
		return
	end
	if fovTween then
		fovTween:Cancel()
	end
	local targetFov = settings.Fov + (sprintActive and 6 or 0) + fovKick
	fovTween = TweenService:Create(camera, TweenInfo.new(duration or 0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		FieldOfView = targetFov,
	})
	fovTween:Play()
end


function CameraController.addFovKick(amount)
	if type(amount) ~= "number" or amount <= 0 then
		return
	end
	fovKick = math.max(fovKick, math.clamp(amount, 0, 8))
	fovKickVersion += 1
	local version = fovKickVersion
	CameraController.applyFov(0.08)
	task.delay(0.1, function()
		if fovKickVersion == version then
			fovKick = 0
			CameraController.applyFov(0.35)
		end
	end)
end


function CameraController.addHitstop(duration)
	hitstopTime = math.max(hitstopTime, math.clamp(tonumber(duration) or 0, 0, 0.1))
end


function CameraController.setSprint(value)
	sprintActive = value == true
	CameraController.applyFov()
end


function CameraController.setCrouch(value)
	crouchActive = value == true
	local character = player and player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	if cameraOffsetTween then
		cameraOffsetTween:Cancel()
	end
	cameraOffsetTween = TweenService:Create(humanoid, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CameraOffset = crouchActive and Vector3.new(0, -1.5, 0) or Vector3.zero,
	})
	cameraOffsetTween:Play()
end


return CameraController

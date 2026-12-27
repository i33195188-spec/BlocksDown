-- Клиентский ввод передвижения, джетпака и управления временем.
-- Сервер подтверждает тягу и топливо, клиент отвечает за локальные эффекты.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local TimeEffects = require(script.Parent.TimeEffects)

local MovementController = {}


function MovementController.create(dependencies)
	local player = dependencies.player
	local camera = dependencies.camera
	local hud = dependencies.hud
	local playerGui = player:WaitForChild("PlayerGui")
	local timeEffects = TimeEffects.create(playerGui)

	local actionRemote = nil
	local stateRemote = nil
	local timeRemote = nil
	local eventsConnected = false
	local enabled = false
	local cursorLocked = true
	local sprintHeld = false
	local crouchHeld = false
	local jetpackHeld = false
	local jetpackVisual = false
	local jetpackVelocity = nil
	local fuelLevel = 100
	local fxCharacter = nil
	local fxAttachment = nil
	local fxSound = nil
	local fxEmitters = {}

	local function send(action)
		if actionRemote then
			actionRemote:FireServer(action)
		end
	end

	local function sendMovement()
		send({
			Kind = "Movement",
			Sprint = sprintHeld,
			Crouch = crouchHeld,
			Jetpack = jetpackHeld,
		})
	end

	local function playSoundWhenLoaded(sound)
		if sound.IsLoaded then
			pcall(function()
				sound:Play()
			end)
			return
		end
		local connection = nil
		connection = sound.Loaded:Connect(function()
			if connection then
				connection:Disconnect()
			end
			if sound.Parent then
				pcall(function()
					sound:Play()
				end)
			end
		end)
		task.delay(3, function()
			if connection then
				connection:Disconnect()
			end
		end)
	end

	local function clearLocalJetpackVelocity()
		if jetpackVelocity then
			pcall(function()
				jetpackVelocity:Destroy()
			end)
			jetpackVelocity = nil
		end
	end

	local function isAirborne(humanoid, root)
		local state = humanoid:GetState()
		return state == Enum.HumanoidStateType.Freefall
			or state == Enum.HumanoidStateType.Jumping
			or (state == Enum.HumanoidStateType.Physics and root.AssemblyLinearVelocity.Y > 1)
			or humanoid.FloorMaterial == Enum.Material.Air
	end

	local function ensureLocalJetpackVelocity(character)
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root then
			return nil
		end
		if jetpackVelocity and jetpackVelocity.Parent == root then
			return jetpackVelocity
		end
		clearLocalJetpackVelocity()
		jetpackVelocity = Instance.new("LinearVelocity")
		jetpackVelocity.Name = "BlocksDownLocalJetpack"
		jetpackVelocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		jetpackVelocity.MaxForce = math.huge
		jetpackVelocity.RelativeTo = Enum.ActuationRelativeTo.World
		jetpackVelocity.Parent = root
		return jetpackVelocity
	end

	RunService.Heartbeat:Connect(function()
		if not enabled or not jetpackHeld or fuelLevel <= 0 then
			clearLocalJetpackVelocity()
			return
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not humanoid or not root or not isAirborne(humanoid, root) then
			clearLocalJetpackVelocity()
			return
		end
		local velocity = ensureLocalJetpackVelocity(character)
		if velocity then
			local moveDirection = humanoid.MoveDirection
			velocity.VectorVelocity = Vector3.new(moveDirection.X * 22, 35, moveDirection.Z * 22)
		end
	end)

	local function clearJetpackVisual()
		clearLocalJetpackVelocity()
		jetpackVisual = false
		for _, emitter in ipairs(fxEmitters) do
			if emitter.Parent then
				emitter.Enabled = false
			end
		end
		fxEmitters = {}
		if fxAttachment and fxAttachment.Parent then
			fxAttachment:Destroy()
		end
		if fxSound and fxSound.Parent then
			pcall(function()
				fxSound:Stop()
			end)
			fxSound:Destroy()
		end
		fxAttachment = nil
		fxSound = nil
		fxCharacter = nil
	end

	local function createJetpackVisual(character)
		local root = character:FindFirstChild("HumanoidRootPart")
		if not root then
			return false
		end
		clearJetpackVisual()
		fxCharacter = character
		fxAttachment = Instance.new("Attachment")
		fxAttachment.Name = "BlocksDownJetpackFX"
		fxAttachment.Position = Vector3.new(0, -0.4, 1)
		fxAttachment.Parent = root

		local fire = Instance.new("ParticleEmitter")
		fire.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 245, 170)),
			ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 145, 35)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(180, 45, 20)),
		})
		fire.LightEmission = 1
		fire.Lifetime = NumberRange.new(0.18, 0.35)
		fire.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.8),
			NumberSequenceKeypoint.new(1, 0.1),
		})
		fire.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		fire.Speed = NumberRange.new(5, 9)
		fire.SpreadAngle = Vector2.new(35, 35)
		fire.Acceleration = Vector3.new(0, -3, 0)
		fire.Parent = fxAttachment

		local smoke = Instance.new("ParticleEmitter")
		smoke.Color = ColorSequence.new(Color3.fromRGB(90, 95, 100), Color3.fromRGB(35, 35, 38))
		smoke.Lifetime = NumberRange.new(0.5, 0.9)
		smoke.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.5),
			NumberSequenceKeypoint.new(1, 1.8),
		})
		smoke.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
		smoke.Speed = NumberRange.new(2, 4)
		smoke.SpreadAngle = Vector2.new(50, 50)
		smoke.Parent = fxAttachment
		fxEmitters = { fire, smoke }

		fxSound = Instance.new("Sound")
		fxSound.Name = "BlocksDownJetpackSound"
		-- Этот ID уже используется рабочим модулем разрушений.
		fxSound.SoundId = "rbxassetid://5801257793"
		fxSound.Looped = true
		fxSound.Volume = 0.16
		fxSound.PlaybackSpeed = 1.35
		fxSound.Parent = root
		return true
	end

	local function setJetpackVisual(active)
		if not active then
			if jetpackVisual then
				clearJetpackVisual()
			end
			return
		end
		local character = player.Character
		if not character then
			return
		end
		if not jetpackVisual or fxCharacter ~= character then
			if not createJetpackVisual(character) then
				return
			end
			jetpackVisual = true
			for _, emitter in ipairs(fxEmitters) do
				emitter.Enabled = true
				emitter:Emit(10)
			end
			playSoundWhenLoaded(fxSound)
		end
	end

	local function setCursorFree(free)
		cursorLocked = not free
		UserInputService.MouseBehavior = free and Enum.MouseBehavior.Default or Enum.MouseBehavior.LockCurrentPosition
		UserInputService.MouseIconEnabled = free
	end

	local function toggleCursor()
		setCursorFree(cursorLocked)
	end

	local function connectEvents()
		if eventsConnected or not actionRemote or not stateRemote or not timeRemote then
			return
		end
		eventsConnected = true
		stateRemote.OnClientEvent:Connect(function(state)
			if typeof(state) ~= "table" then
				return
			end
			fuelLevel = tonumber(state.Fuel) or fuelLevel
			if hud and hud.setFuel then
				hud.setFuel(fuelLevel)
			end
			setJetpackVisual(state.Jetpack == true)
		end)
		timeRemote.OnClientEvent:Connect(function(state)
			timeEffects.setState(state)
		end)
		sendMovement()
		send({ Kind = "RequestState" })
	end

	local function ensureRemotes()
		local folder = ReplicatedStorage:FindFirstChild("BlocksDownRemotes")
		if not folder then
			return false
		end
		actionRemote = actionRemote or folder:FindFirstChild("GameplayAction")
		stateRemote = stateRemote or folder:FindFirstChild("GameplayState")
		timeRemote = timeRemote or folder:FindFirstChild("TimeState")
		if actionRemote and stateRemote and timeRemote then
			connectEvents()
			return true
		end
		return false
	end

	task.spawn(function()
		for _ = 1, 30 do
			if ensureRemotes() then
				return
			end
			task.wait(0.5)
		end
	end)

	local function requestJetpack()
		jetpackHeld = true
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and root and isAirborne(humanoid, root) then
			ensureLocalJetpackVelocity(character)
		end
		sendMovement()
	end

	UserInputService.JumpRequest:Connect(function()
		if enabled then
			requestJetpack()
		end
	end)

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not enabled then
			return
		end
		if input.KeyCode == Enum.KeyCode.Tab then
			toggleCursor()
			return
		end
		if gameProcessed or (hud and hud.isBlockingWindowOpen and hud.isBlockingWindowOpen()) then
			return
		end

		if input.KeyCode == Enum.KeyCode.LeftShift then
			sprintHeld = true
			if camera and camera.setSprint then
				camera.setSprint(true)
			end
			sendMovement()
		elseif input.KeyCode == Enum.KeyCode.LeftControl then
			crouchHeld = true
			if camera and camera.setCrouch then
				camera.setCrouch(true)
			end
			sendMovement()
		elseif input.KeyCode == Enum.KeyCode.Space then
			requestJetpack()
		elseif input.KeyCode == Enum.KeyCode.C then
			send({ Kind = "ToggleSlowMo" })
		elseif input.KeyCode == Enum.KeyCode.V then
			send({ Kind = "ToggleTimeStop" })
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.LeftShift then
			sprintHeld = false
			if camera and camera.setSprint then
				camera.setSprint(false)
			end
			sendMovement()
		elseif input.KeyCode == Enum.KeyCode.LeftControl then
			crouchHeld = false
			if camera and camera.setCrouch then
				camera.setCrouch(false)
			end
			sendMovement()
		elseif input.KeyCode == Enum.KeyCode.Space then
			jetpackHeld = false
			clearLocalJetpackVelocity()
			sendMovement()
		end
	end)

	player.CharacterAdded:Connect(function()
		clearJetpackVisual()
		if camera and camera.setCrouch then
			camera.setCrouch(crouchHeld)
		end
		if enabled then
			sendMovement()
		end
	end)

	local api = {}
	function api.setEnabled(value)
		enabled = value == true
		if not enabled then
			sprintHeld = false
			crouchHeld = false
			jetpackHeld = false
			setCursorFree(true)
			clearJetpackVisual()
			if camera and camera.setSprint then
				camera.setSprint(false)
			end
			if camera and camera.setCrouch then
				camera.setCrouch(false)
			end
			sendMovement()
		else
			if not (hud and hud.isBlockingWindowOpen and hud.isBlockingWindowOpen()) then
				setCursorFree(false)
			end
			sendMovement()
		end
	end
	function api.setCursorFree(free)
		setCursorFree(free == true)
	end
	function api.notifyMenu()
		sprintHeld = false
		crouchHeld = false
		jetpackHeld = false
		clearJetpackVisual()
		setCursorFree(true)
		timeEffects.setState({ Scale = 1, Stopped = false })
		sendMovement()
		send({ Kind = "MenuEntered" })
	end
	function api.isEnabled()
		return enabled
	end

	return api
end


return MovementController

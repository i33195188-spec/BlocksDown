-- Серверный контроллер передвижения и джетпака.
-- Клиент отправляет только намерения клавиш, скорость и тяга проверяются сервером.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AchievementManager = require(script.Parent.AchievementManager)
local NPCManager = require(script.Parent.NPCManager)
local TimeManager = require(script.Parent.TimeManager)

local GameplayManager = {}

local BASE_WALK_SPEED = 16
local SPRINT_WALK_SPEED = 26
local CROUCH_WALK_SPEED = 10
local MAX_FUEL = 100
local FUEL_CONSUMPTION = 24
local FUEL_RECHARGE = 45

local playerStates = {}
local characterConnections = {}
local actionRemote = nil
local stateRemote = nil
local initialized = false


local function ensureRemotes()
	if actionRemote and stateRemote then
		return
	end
	local folder = ReplicatedStorage:FindFirstChild("BlocksDownRemotes")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "BlocksDownRemotes"
		folder.Parent = ReplicatedStorage
	end
	actionRemote = folder:FindFirstChild("GameplayAction")
	if not actionRemote then
		actionRemote = Instance.new("RemoteEvent")
		actionRemote.Name = "GameplayAction"
		actionRemote.Parent = folder
	end
	stateRemote = folder:FindFirstChild("GameplayState")
	if not stateRemote then
		stateRemote = Instance.new("RemoteEvent")
		stateRemote.Name = "GameplayState"
		stateRemote.Parent = folder
	end
end


local function getPlayerState(player)
	local state = playerStates[player]
	if not state then
		state = {
			Fuel = MAX_FUEL,
			JetpackHeld = false,
			Jetpack = false,
			Sprint = false,
			Crouch = false,
			Grounded = false,
			JetpackForce = nil,
			LastPosition = nil,
			JetpackTimeAccum = 0,
			JetpackDistanceAccum = 0,
			SprintDistanceAccum = 0,
			StatAccum = 0,
			SendAccum = 0,
			Character = nil,
			Humanoid = nil,
		}
		playerStates[player] = state
	end
	return state
end


local function removeJetpackForce(state)
	if state.JetpackForce then
		pcall(function()
			state.JetpackForce:Destroy()
		end)
		state.JetpackForce = nil
	end
	state.Jetpack = false
end


local function sendState(player, state, grounded)
	ensureRemotes()
	stateRemote:FireClient(player, {
		Fuel = math.round((state.Fuel or MAX_FUEL) * 10) / 10,
		Jetpack = state.Jetpack == true,
		Sprint = state.Sprint == true,
		Crouch = state.Crouch == true,
		Grounded = grounded == true,
	})
end


local function isGrounded(character, root)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local origin = root.Position - Vector3.new(0, root.Size.Y * 0.5 + 0.15, 0)
	local hit = workspace:Raycast(origin, Vector3.new(0, -3.5, 0), params)
	return hit ~= nil
end


local function setupCharacter(player, character)
	local state = getPlayerState(player)
	state.Character = character
	state.Humanoid = character:FindFirstChildOfClass("Humanoid")
	state.LastPosition = character:FindFirstChild("HumanoidRootPart") and character.HumanoidRootPart.Position or nil
	if characterConnections[player] then
		characterConnections[player]:Disconnect()
		characterConnections[player] = nil
	end
	local humanoid = state.Humanoid
	if humanoid then
		characterConnections[player] = humanoid.StateChanged:Connect(function(_, newState)
			if newState == Enum.HumanoidStateType.Jumping then
				AchievementManager.record(player, "Jump", 1)
			end
		end)
		humanoid.WalkSpeed = BASE_WALK_SPEED
	end
	sendState(player, state, false)
end


local function flushStatistics(player, state, deltaTime)
	state.StatAccum += deltaTime
	if state.StatAccum < 0.5 then
		return
	end
	state.StatAccum = 0
	if state.JetpackTimeAccum > 0 then
		AchievementManager.record(player, "JetpackTime", state.JetpackTimeAccum)
		state.JetpackTimeAccum = 0
	end
	if state.JetpackDistanceAccum > 0 then
		AchievementManager.record(player, "JetpackDistance", state.JetpackDistanceAccum)
		state.JetpackDistanceAccum = 0
	end
	if state.SprintDistanceAccum > 0 then
		AchievementManager.record(player, "SprintDistance", state.SprintDistanceAccum)
		state.SprintDistanceAccum = 0
	end
end


local function updateMovement(player, deltaTime)
	local state = getPlayerState(player)
	local character = player.Character
	if not character then
		removeJetpackForce(state)
		return
	end
	if state.Character ~= character then
		setupCharacter(player, character)
	end
	local humanoid = state.Humanoid or character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root then
		return
	end
	state.Humanoid = humanoid
	local grounded = isGrounded(character, root)
	state.Grounded = grounded
	local timeState = TimeManager.getState()
	local canJetpack = state.JetpackHeld and not grounded and state.Fuel > 0 and not timeState.Stopped
	local jetpackStarted = canJetpack and not state.Jetpack

	if canJetpack then
		if not state.JetpackForce then
			local velocity = Instance.new("LinearVelocity")
			velocity.Name = "BlocksDownJetpack"
			velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
			velocity.MaxForce = math.huge
			velocity.RelativeTo = Enum.ActuationRelativeTo.World
			velocity.Parent = root
			state.JetpackForce = velocity
		end
		local moveDirection = humanoid.MoveDirection
		state.JetpackForce.VectorVelocity = Vector3.new(moveDirection.X * 22, 35, moveDirection.Z * 22)
		state.Jetpack = true
		state.Fuel = math.max(0, state.Fuel - FUEL_CONSUMPTION * deltaTime)
		state.JetpackTimeAccum += deltaTime
		if state.LastPosition then
			local distance = (root.Position - state.LastPosition).Magnitude
			if distance <= 8 then
				state.JetpackDistanceAccum += distance
			end
		end
	else
		removeJetpackForce(state)
	end
	if jetpackStarted then
		NPCManager.notify("Jetpack", root.Position, player)
	end

	if grounded then
		state.Fuel = math.min(MAX_FUEL, state.Fuel + FUEL_RECHARGE * deltaTime)
	end
	state.LastPosition = root.Position

	local walkSpeed = state.Crouch and CROUCH_WALK_SPEED or (state.Sprint and SPRINT_WALK_SPEED or BASE_WALK_SPEED)
	-- Полная остановка замирает мир, но не лишает игрока управления.
	if not timeState.Stopped then
		walkSpeed *= timeState.Scale
	end
	if humanoid.WalkSpeed ~= walkSpeed then
		humanoid.WalkSpeed = walkSpeed
	end

	if state.Sprint and not state.Crouch and grounded then
		local horizontalVelocity = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z)
		state.SprintDistanceAccum += horizontalVelocity.Magnitude * deltaTime
	end
	flushStatistics(player, state, deltaTime)

	state.SendAccum += deltaTime
	if state.SendAccum >= 0.1 then
		state.SendAccum = 0
		sendState(player, state, grounded)
	end
	if state.Fuel <= 0.5 and state.JetpackHeld then
		NPCManager.notify("Fuel", root.Position, player)
	end
end


local function resetPlayer(player)
	local state = getPlayerState(player)
	removeJetpackForce(state)
	state.Fuel = MAX_FUEL
	state.JetpackHeld = false
	state.Sprint = false
	state.Crouch = false
	state.JetpackTimeAccum = 0
	state.JetpackDistanceAccum = 0
	state.SprintDistanceAccum = 0
	if state.Humanoid and state.Humanoid.Parent then
		state.Humanoid.WalkSpeed = BASE_WALK_SPEED
	end
	sendState(player, state, false)
end


local function hasActiveCharacter()
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			return true
		end
	end
	return false
end


local function onAction(player, action)
	if typeof(action) ~= "table" or type(action.Kind) ~= "string" then
		return
	end
	local state = getPlayerState(player)
	if action.Kind == "Movement" then
		local wasSprint = state.Sprint
		local wasCrouch = state.Crouch
		state.JetpackHeld = action.Jetpack == true
		state.Sprint = action.Sprint == true
		state.Crouch = action.Crouch == true
		if state.Crouch and not wasCrouch then
			NPCManager.notify("Crouch", nil, player)
		elseif state.Sprint and not wasSprint then
			NPCManager.notify("Sprint", nil, player)
		end
	elseif action.Kind == "ToggleSlowMo" then
		TimeManager.toggleSlowMo(player)
	elseif action.Kind == "ToggleTimeStop" then
		TimeManager.toggleTimeStop(player)
	elseif action.Kind == "MenuEntered" then
		resetPlayer(player)
		task.defer(function()
			if not hasActiveCharacter() then
				TimeManager.reset()
			end
		end)
	elseif action.Kind == "RequestState" then
		sendState(player, state, state.Grounded)
		TimeManager.sendState(player)
	end
end


function GameplayManager.setup()
	if initialized then
		return
	end
	initialized = true
	ensureRemotes()
	actionRemote.OnServerEvent:Connect(onAction)

	RunService.Heartbeat:Connect(function(deltaTime)
		for _, player in ipairs(Players:GetPlayers()) do
			updateMovement(player, deltaTime)
		end
	end)

	Players.PlayerAdded:Connect(function(player)
		getPlayerState(player)
		player.CharacterAdded:Connect(function(character)
			setupCharacter(player, character)
		end)
		sendState(player, getPlayerState(player), false)
	end)
	Players.PlayerRemoving:Connect(function(player)
		local state = playerStates[player]
		if state then
			removeJetpackForce(state)
		end
		if characterConnections[player] then
			characterConnections[player]:Disconnect()
			characterConnections[player] = nil
		end
		playerStates[player] = nil
	end)

	for _, player in ipairs(Players:GetPlayers()) do
		getPlayerState(player)
		if player.Character then
			setupCharacter(player, player.Character)
		end
	end
end


return GameplayManager

-- Серверное отслеживание падений игроков и Ground Slam при жёстком приземлении.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local DestructionEngine = require(script.Parent.DestructionEngine)

local FallImpactManager = {}
local MIN_FALL_SPEED = 45
local states = {}
local characterConnections = {}
local initialized = false


local function resetFall(state)
	state.Falling = false
	state.MaxDownSpeed = 0
end


local function finishFall(player, state)
	local speed = state.MaxDownSpeed
	local root = state.Root
	resetFall(state)
	local now = os.clock()
	if speed >= MIN_FALL_SPEED
		and now >= (state.SlamCooldownUntil or 0)
		and root
		and root.Parent
		and state.Character == player.Character then
		state.SlamCooldownUntil = now + 0.75
		DestructionEngine.GroundSlam(player, root.Position, speed)
	end
end


local function setupCharacter(player, character)
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root then
		return
	end

	local state = states[player]
	if state and state.Character == character and characterConnections[player] then
		return
	end
	if characterConnections[player] then
		characterConnections[player]:Disconnect()
		characterConnections[player] = nil
	end
	if not state then
		state = {}
		states[player] = state
	end
	state.Character = character
	state.Humanoid = humanoid
	state.Root = root
	state.Falling = humanoid:GetState() == Enum.HumanoidStateType.Freefall
	state.MaxDownSpeed = 0

	characterConnections[player] = humanoid.StateChanged:Connect(function(_, newState)
		if state.Character ~= player.Character then
			return
		end
		if newState == Enum.HumanoidStateType.Freefall then
			state.Falling = true
			state.MaxDownSpeed = 0
		elseif newState == Enum.HumanoidStateType.Landed then
			finishFall(player, state)
		elseif newState == Enum.HumanoidStateType.Death then
			resetFall(state)
		end
	end)
end


function FallImpactManager.setup()
	if initialized then
		return
	end
	initialized = true

	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			setupCharacter(player, player.Character)
		end
		player.CharacterAdded:Connect(function(character)
			setupCharacter(player, character)
		end)
	end

	Players.PlayerAdded:Connect(function(player)
		if player.Character then
			setupCharacter(player, player.Character)
		end
		player.CharacterAdded:Connect(function(character)
			setupCharacter(player, character)
		end)
	end)
	Players.PlayerRemoving:Connect(function(player)
		if characterConnections[player] then
			characterConnections[player]:Disconnect()
			characterConnections[player] = nil
		end
		states[player] = nil
	end)

	RunService.Heartbeat:Connect(function()
		for player, state in pairs(states) do
			if not player.Character or state.Character ~= player.Character then
				resetFall(state)
				continue
			end
			local root = state.Character:FindFirstChild("HumanoidRootPart")
			local humanoid = state.Humanoid
			if not root or not humanoid or not humanoid.Parent then
				continue
			end
			state.Root = root
			if humanoid:GetState() == Enum.HumanoidStateType.Freefall then
				state.Falling = true
			end
			if state.Falling then
				local downwardSpeed = -root.AssemblyLinearVelocity.Y
				if downwardSpeed > state.MaxDownSpeed then
					state.MaxDownSpeed = downwardSpeed
				end
			end
		end
	end)
end


return FallImpactManager

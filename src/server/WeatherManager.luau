-- Серверный инструмент погодного хотбара "Молния".
-- Клиент передаёт направление, а сервер самостоятельно находит цель и проверяет дистанцию.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local DestructionEngine = require(script.Parent.DestructionEngine)

local WeatherManager = {}

local LIGHTNING_RANGE = 120
local BOLT_HEIGHT = 150
local PENETRATION_RADIUS = 6.5
local STRIKE_COOLDOWN = 1

local actionRemote = nil
local fxRemote = nil
local initialized = false
local cooldowns = {}
local voxelDestruction = nil


local function getVoxelDestruction()
	if voxelDestruction then
		return voxelDestruction
	end
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local module = shared and shared:FindFirstChild("VoxelDestruction")
	if not module then
		return nil
	end
	local success, result = pcall(require, module)
	if success then
		voxelDestruction = result
	end
	return voxelDestruction
end


local function getRemotes()
	local remotes = ReplicatedStorage:FindFirstChild("BlocksDownRemotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "BlocksDownRemotes"
		remotes.Parent = ReplicatedStorage
	end

	if not actionRemote then
		actionRemote = remotes:FindFirstChild("WeatherAction")
		if not actionRemote then
			actionRemote = Instance.new("RemoteEvent")
			actionRemote.Name = "WeatherAction"
			actionRemote.Parent = remotes
		end
	end
	if not fxRemote then
		fxRemote = remotes:FindFirstChild("WeatherFX")
		if not fxRemote then
			fxRemote = Instance.new("RemoteEvent")
			fxRemote.Name = "WeatherFX"
			fxRemote.Parent = remotes
		end
	end
end


local function isProtectedPart(part)
	if not part or not part:IsA("BasePart") then
		return true
	end
	if part:IsA("SpawnLocation") or part:IsA("Terrain") then
		return true
	end
	local model = part:FindFirstAncestorOfClass("Model")
	if model and model:FindFirstChildOfClass("Humanoid") then
		return true
	end
	local destruction = getVoxelDestruction()
	if destruction and type(destruction.IsProtected) == "function" then
		return destruction.IsProtected(part, false) == true
	end
	local partName = string.lower(part.Name)
	local parentName = part.Parent and string.lower(part.Parent.Name) or ""
	return part.Material == Enum.Material.Basalt
		or string.find(partName, "basalt", 1, true) ~= nil
		or string.find(partName, "базальт", 1, true) ~= nil
		or string.find(parentName, "basalt", 1, true) ~= nil
		or string.find(parentName, "базальт", 1, true) ~= nil
end


local function isFallingDebris(part)
	if not part or not part:IsA("BasePart") then
		return false
	end
	if part:GetAttribute("IsDebrisShard") or part.CollisionGroup == "VoxelDust" then
		return true
	end
	local partName = string.lower(part.Name)
	return not part.Anchored
		or partName == "glassshard"
		or partName == "voxelscrap"
		or partName == "voxeldebris"
		or partName == "debris"
end


local function createLightningSegment(model, startPosition, endPosition, thickness)
	local difference = endPosition - startPosition
	local length = difference.Magnitude
	if length < 0.05 then
		return nil
	end
	local segment = Instance.new("Part")
	segment.Name = "LightningSegment"
	segment.Shape = Enum.PartType.Block
	segment.Size = Vector3.new(thickness, thickness, length)
	segment.Color = Color3.fromRGB(210, 240, 255)
	segment.Material = Enum.Material.Neon
	segment.Transparency = 0.05
	segment.Anchored = true
	segment.CanCollide = false
	segment.CanQuery = false
	segment.CanTouch = false
	segment.CFrame = CFrame.lookAt((startPosition + endPosition) / 2, endPosition)
	segment:SetAttribute("LightningEffect", true)
	segment.Parent = model
	return segment
end


local function spawnLightningBolt(targetPosition)
	local model = Instance.new("Model")
	model.Name = "LightningStrike"
	model.Parent = workspace

	local points = {}
	local segmentCount = 20
	for index = 0, segmentCount do
		local progress = index / segmentCount
		local remainingHeight = 1 - progress
		local jitter = (index == 0 or index == segmentCount) and 0 or remainingHeight * 4
		points[index] = Vector3.new(
			targetPosition.X + (math.random() * 2 - 1) * jitter,
			targetPosition.Y + BOLT_HEIGHT * remainingHeight,
			targetPosition.Z + (math.random() * 2 - 1) * jitter
		)
	end
	points[0] = targetPosition + Vector3.new(0, BOLT_HEIGHT, 0)
	points[segmentCount] = targetPosition

	local parts = {}
	for index = 1, segmentCount do
		local segment = createLightningSegment(model, points[index - 1], points[index], 0.24)
		if segment then
			table.insert(parts, segment)
		end
	end

	-- Небольшие боковые ответвления делают разряд объёмным и зрелищным.
	for _, pointIndex in ipairs({ 4, 8, 12, 16 }) do
		local startPosition = points[pointIndex]
		local branchEnd = startPosition + Vector3.new(
			(math.random() * 2 - 1) * 12,
			-math.random(4, 10),
			(math.random() * 2 - 1) * 12
		)
		branchEnd = Vector3.new(branchEnd.X, math.max(targetPosition.Y + 1, branchEnd.Y), branchEnd.Z)
		local branch = createLightningSegment(model, startPosition, branchEnd, 0.13)
		if branch then
			table.insert(parts, branch)
		end
		local forkStart = startPosition:Lerp(branchEnd, 0.55)
		local forkEnd = branchEnd + Vector3.new((math.random() * 2 - 1) * 5, -2, (math.random() * 2 - 1) * 5)
		local fork = createLightningSegment(model, forkStart, forkEnd, 0.1)
		if fork then
			table.insert(parts, fork)
		end
	end

	-- Все сегменты растворяются ровно за 0.5 секунды.
	for _, part in ipairs(parts) do
		TweenService:Create(part, TweenInfo.new(0.5, Enum.EasingStyle.Linear, Enum.EasingDirection.In), {
			Transparency = 1,
		}):Play()
	end
	task.delay(0.55, function()
		if model.Parent then
			model:Destroy()
		end
	end)
	return model
end


local function spawnImpactLight(position)
	local light = Instance.new("PointLight")
	light.Name = "LightningImpactLight"
	light.Color = Color3.fromRGB(210, 240, 255)
	light.Brightness = 15
	light.Range = 60
	light.CFrame = CFrame.new(position + Vector3.new(0, 1, 0))
	light.Parent = workspace
	TweenService:Create(light, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Brightness = 0,
	}):Play()
	task.delay(0.3, function()
		if light.Parent then
			light:Destroy()
		end
	end)
end


local function notifyClients(position)
	if not fxRemote then
		return
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local root = character and (character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Head"))
		if root and root:IsA("BasePart") and (root.Position - position).Magnitude <= 80 then
			fxRemote:FireClient(player, position)
		end
	end
end


local function penetrateVertically(player, initialHit)
	local destroyed = 0
	local lastPosition = initialHit.Position

	local warnedAboutVoxelFailure = false
	for offsetY = 55, -55, -4 do
		local point = initialHit.Position + Vector3.new(0, offsetY, 0)
		local nearbyParts = workspace:GetPartBoundsInRadius(point, PENETRATION_RADIUS)
		for _, part in ipairs(nearbyParts) do
			if part:IsA("BasePart") and part.Parent and not isProtectedPart(part) then
				local success, broken = pcall(
					DestructionEngine.DestroyAt,
					point,
					PENETRATION_RADIUS,
					"High",
					part,
					"Lightning",
					Vector3.new(0, -1, 0),
					player,
					false
				)
				if not success then
					if not warnedAboutVoxelFailure then
						warn("BlocksDown: lightning voxel destruction failed: " .. tostring(broken))
						warnedAboutVoxelFailure = true
					end
					broken = 0
				end

				if broken > 0 then
					destroyed += broken
				end
				if part.Parent and DestructionEngine.ForceBreakPart(part, point, player) then
					destroyed += 1
					lastPosition = point
				elseif broken > 0 then
					lastPosition = point
				end
			end
		end
		task.wait(0.02)
	end
	return destroyed, lastPosition
end


local function findFirePosition(character, center, offset)
	local origin = center + offset + Vector3.new(0, 3, 0)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.IgnoreWater = true
	local hit = workspace:Raycast(origin, Vector3.new(0, -30, 0), params)
	if hit and hit.Instance:IsA("BasePart") and not isFallingDebris(hit.Instance) then
		return hit.Position + Vector3.new(0, 0.15, 0)
	end
	return nil
end


local function spawnLightningFires(character, center)
	local offsets = {
		Vector3.new(1.5, 0, 0),
		Vector3.new(-1.5, 0, 0),
		Vector3.new(0, 0, 1.5),
		Vector3.new(0, 0, -1.5),
	}
	for _, offset in ipairs(offsets) do
		local position = findFirePosition(character, center, offset)
		if position and (position - center).Magnitude <= 5 then
			DestructionEngine.SpawnPersistentFire(position, math.random(8, 10))
		end
	end
end


local function strike(player, character, hit)
	local targetPosition = hit.Position
	spawnLightningBolt(targetPosition)
	spawnImpactLight(targetPosition)
	notifyClients(targetPosition)

	-- Проверенные звуки Roblox: низкий раскат грома и короткий ударный слой.
	DestructionEngine.PlaySound(targetPosition, "rbxassetid://5801257793", 1, 0.55, 4)
	DestructionEngine.PlaySound(targetPosition, "rbxassetid://421058925", 0.9, 0.45, 3)

	local _, fireCenter = penetrateVertically(player, hit)
	spawnLightningFires(character, fireCenter or targetPosition)
end


local function onWeatherAction(player, action)
	if typeof(action) ~= "table" then
		return
	end
	local now = os.clock()
	if cooldowns[player] and now - cooldowns[player] < STRIKE_COOLDOWN then
		return
	end
	local character = player.Character
	if not character then
		return
	end
	local head = character:FindFirstChild("Head")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") or (humanoid and humanoid.RootPart)
	local origin = head and head.Position or (root and root.Position)
	if not origin then
		return
	end
	local direction = action.Direction
	if typeof(direction) ~= "Vector3" or direction.Magnitude < 0.1 then
		return
	end
	direction = direction.Unit

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.IgnoreWater = true
	local hit = workspace:Raycast(origin, direction * LIGHTNING_RANGE, params)
	if not hit or not hit.Instance:IsA("BasePart") or hit.Instance:GetAttribute("LightningEffect") then
		return
	end

	cooldowns[player] = now
	task.spawn(strike, player, character, hit)
end


function WeatherManager.setup()
	if initialized then
		return
	end
	initialized = true
	getRemotes()
	actionRemote.OnServerEvent:Connect(onWeatherAction)
	Players.PlayerRemoving:Connect(function(player)
		cooldowns[player] = nil
	end)
end


return WeatherManager

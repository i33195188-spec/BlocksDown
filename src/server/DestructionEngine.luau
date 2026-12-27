-- Серверный контроллер действий инструментов "BLOCKS DOWN".
-- Клиент только отправляет направление и качество; сервер проверяет raycast,
-- дистанцию, кулдаун и правило неуязвимости перед каждым разрушением.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local weapons = nil
local function getWeapons()
	if not weapons then
		local module = ReplicatedStorage.Shared:FindFirstChild("Weapons")
		if module then
			local success, result = pcall(require, module)
			if success then
				weapons = result
			end
		end
	end
	return weapons
end

-- Модуль ищется в Shared и рядом с Server: setup не зависит от require.
local voxelDestruction = nil
local function getVoxelDestruction()
	if voxelDestruction then
		return voxelDestruction
	end
	local parent = script.Parent
	local serverContainer = parent and parent:FindFirstChild("Server")
	local module = ReplicatedStorage.Shared:FindFirstChild("VoxelDestruction")
		or script:FindFirstChild("VoxelDestruction")
		or (parent and parent:FindFirstChild("VoxelDestruction"))
		or (serverContainer and serverContainer:FindFirstChild("VoxelDestruction"))
	if not module then
		return nil
	end
	local success, result = pcall(require, module)
	if success then
		voxelDestruction = result
	end
	return voxelDestruction
end

local DestructionEngine = {}

local actionRemote = nil
local chargesByPlayer = {}
local plankPoints = {}
local cooldowns = {}
local fires = {}


local function weaponsAndIndex(index)
	local definitions = getWeapons()
	if not definitions then
		return nil
	end
	if type(index) == "number" and index >= 1 and index <= #definitions and index % 1 == 0 then
		return definitions[index]
	end
	return nil
end


local function normalizeQuality(quality)
	if quality == "Low" or quality == "Medium" or quality == "High" then
		return quality
	end
	return "Medium"
end


local function spawnParticleBurst(position, color, lifetime, rate, speed, lightEmission)
	local effectPart = Instance.new("Part")
	effectPart.Name = "VoxelEffect"
	effectPart.Size = Vector3.new(0.1, 0.1, 0.1)
	effectPart.Transparency = 1
	effectPart.Anchored = true
	effectPart.CanCollide = false
	effectPart.CanQuery = false
	effectPart.CanTouch = false
	effectPart.CFrame = CFrame.new(position)
	effectPart.Parent = workspace

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, color),
		ColorSequenceKeypoint.new(1, color),
	})
	emitter.Lifetime = NumberRange.new(lifetime * 0.6, lifetime)
	emitter.Rate = rate
	emitter.Speed = NumberRange.new(speed * 0.5, speed)
	emitter.SpreadAngle = Vector2.new(35, 35)
	emitter.Acceleration = Vector3.new(0, 0.5, 0)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5),
		NumberSequenceKeypoint.new(1, 0.1),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.LightEmission = lightEmission
	emitter.Parent = effectPart

	task.delay(lifetime + 0.5, function()
		if effectPart.Parent then
			effectPart:Destroy()
		end
	end)
	return effectPart
end


local function spawnSmoke(position)
	return spawnParticleBurst(position, Color3.fromRGB(105, 110, 115), 1.6, 22, 3, 0)
end


local function spawnFlame(position)
	for index = #fires, 1, -1 do
		if not fires[index].Part.Parent then
			table.remove(fires, index)
		end
	end
	local effectPart = spawnParticleBurst(position, Color3.fromRGB(245, 120, 25), 0.65, 35, 5, 1)
	table.insert(fires, { Part = effectPart, Position = position })
end


local IMPACT_SOUND_IDS = {
	Shotgun = "rbxassetid://130113322",
	Melee = "rbxassetid://282906960",
}


local function spawnImpactSound(position, kind)
	local soundId = IMPACT_SOUND_IDS[kind]
	if not soundId then
		return
	end
	local holder = Instance.new("Part")
	holder.Name = "ImpactSound"
	holder.Size = Vector3.new(0.1, 0.1, 0.1)
	holder.Transparency = 1
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.CFrame = CFrame.new(position)
	holder.Parent = workspace

	local sound = Instance.new("Sound")
	sound.Volume = kind == "Shotgun" and 0.35 or 0.25
	sound.PlaybackSpeed = kind == "Shotgun" and 0.85 or 0.65
	sound.EmitterSize = 12
	local success = pcall(function()
		sound.SoundId = soundId
		sound.Parent = holder
	end)
	if not success then
		holder:Destroy()
		return
	end

	local function play()
		if sound.Parent then
			pcall(function()
				sound:Play()
			end)
		end
	end
	if sound.IsLoaded then
		play()
	else
		local connection = nil
		connection = sound.Loaded:Connect(function()
			connection:Disconnect()
			play()
		end)
		task.delay(3, function()
			connection:Disconnect()
		end)
	end
	task.delay(3, function()
		if holder.Parent then
			holder:Destroy()
		end
	end)
end


local function spawnExplosionEffect(position, radius)
	-- Короткая яркая вспышка только для взрывчатых инструментов.
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(245, 175, 25)
	light.Brightness = 6
	light.Range = radius * 2
	light.CFrame = CFrame.new(position)
	light.Parent = workspace
	task.delay(0.12, function()
		if light.Parent then
			light:Destroy()
		end
	end)

	-- Густой тёмный дым и искры образуют облачный взрыв.
	spawnParticleBurst(position, Color3.fromRGB(45, 45, 48), 2.0, 55, math.max(3, radius * 0.6), 0)
	spawnParticleBurst(position, Color3.fromRGB(245, 175, 25), 0.35, 45, math.max(8, radius * 2), 1)

	-- Физическую волну выполняет VoxelDestruction без стандартного Explosion,
	-- чтобы взрыв не задевал персонажей, Basalt и защищённые объекты напрямую.
end


local EXPLOSIVE_KINDS = {
	Rocket = true,
	C4 = true,
	Dynamite = true,
	Firecracker = true,
}


local function destroyAt(position, radius, quality, primaryPart, kind)
	local destruction = getVoxelDestruction()
	if destruction then
		destruction.destroyInRadius(position, radius, quality, primaryPart, kind)
	end
	if EXPLOSIVE_KINDS[kind] then
		spawnExplosionEffect(position, radius)
	elseif kind == "Shotgun" then
		-- Только выстрел, лёгкая пыль и щепки в месте попадания.
		spawnImpactSound(position, kind)
		spawnParticleBurst(position, Color3.fromRGB(160, 150, 130), 0.25, 12, 2, 0)
	elseif kind == "Melee" then
		-- Глухой удар и крошка без вспышки и взрывного дыма.
		spawnImpactSound(position, kind)
		spawnParticleBurst(position, Color3.fromRGB(130, 120, 105), 0.2, 8, 1.5, 0)
	end
end


local function handleC4(player, hitPart, hitPosition, hitNormal, quality)
	if not hitPart then
		return
	end
	local playerCharges = chargesByPlayer[player] or {}
	if #playerCharges > 0 then
		-- Повторный правый клик подрывает все установленные заряды игрока.
		for _, charge in ipairs(playerCharges) do
			if charge.Part.Parent then
				charge.Part:Destroy()
			end
			destroyAt(charge.Position, 7, quality, charge.TargetPart, "C4")
		end
		chargesByPlayer[player] = {}
		return
	end

	local position = hitPosition + hitNormal * 0.3
	local chargePart = Instance.new("Part")
	chargePart.Name = "C4"
	chargePart.Shape = Enum.PartType.Block
	chargePart.Size = Vector3.new(0.5, 0.5, 0.25)
	chargePart.Color = Color3.fromRGB(65, 85, 60)
	chargePart.Material = Enum.Material.Metal
	chargePart.Anchored = true
	chargePart.CanCollide = false
	chargePart.CanQuery = false
	chargePart.CanTouch = false
	chargePart.CFrame = CFrame.lookAt(position, position + hitNormal)
	chargePart.Parent = workspace
	table.insert(playerCharges, {
		Part = chargePart,
		Position = position,
		TargetPart = hitPart,
	})
	chargesByPlayer[player] = playerCharges
end


local function addFuseSpark(part)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(245, 120, 25)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(245, 120, 25)),
	})
	emitter.Lifetime = NumberRange.new(0.2, 0.5)
	emitter.Rate = 20
	emitter.Speed = NumberRange.new(1, 3)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	emitter.LightEmission = 1
	emitter.Parent = part
end


local function throwExplosive(origin, direction, hit, definition, quality)
	local target = hit and hit.Position or origin + direction * math.min(definition.Range, 12)
	local explosive = Instance.new("Part")
	explosive.Name = definition.Kind
	explosive.Shape = definition.Kind == "Dynamite" and Enum.PartType.Cylinder or Enum.PartType.Block
	explosive.Size = definition.Kind == "Dynamite" and Vector3.new(0.35, 0.35, 0.8) or Vector3.new(0.25, 0.25, 0.5)
	explosive.Color = Color3.fromRGB(170, 55, 45)
	explosive.Material = Enum.Material.Wood
	explosive.Anchored = false
	explosive.CanCollide = false
	explosive.CanQuery = false
	explosive.CanTouch = false
	explosive.CFrame = CFrame.new(origin + direction * 2)
	explosive.Parent = workspace
	addFuseSpark(explosive)

	local velocity = target - explosive.Position
	if velocity.Magnitude < 0.1 then
		velocity = direction
	else
		velocity = velocity.Unit
	end
	explosive.Velocity = velocity * 12 + Vector3.new(0, 8, 0)

	local fuse = definition.Kind == "Dynamite" and 3 or 0.45
	task.delay(fuse, function()
		if explosive.Parent then
			local position = explosive.Position
			explosive:Destroy()
			destroyAt(position, definition.Radius, quality, nil, definition.Kind)
		end
	end)
end


local function launchRocket(player, origin, direction, targetPosition, quality)
	local character = player.Character
	local target = targetPosition or (origin + direction * 100)
	local flightDirection = target - origin
	if flightDirection.Magnitude < 0.1 then
		flightDirection = direction
	end
	flightDirection = flightDirection.Unit

	local rocket = Instance.new("Part")
	rocket.Name = "RPG Rocket"
	rocket.Shape = Enum.PartType.Cylinder
	rocket.Size = Vector3.new(0.35, 0.9, 0.35)
	rocket.Color = Color3.fromRGB(70, 75, 80)
	rocket.Material = Enum.Material.Metal
	rocket.Anchored = false
	rocket.CanCollide = false
	rocket.CanQuery = false
	rocket.CanTouch = false
	rocket.CFrame = CFrame.lookAt(origin + flightDirection * 2, origin + flightDirection * 3)
		* CFrame.Angles(math.pi / 2, 0, 0)
	rocket.Parent = workspace
	rocket.AssemblyLinearVelocity = flightDirection * 45

	-- Компенсация гравитации удерживает ракету на линии прицела.
	local gravityCompensation = Instance.new("BodyForce")
	gravityCompensation.Force = Vector3.new(0, rocket:GetMass() * workspace.Gravity, 0)
	gravityCompensation.Parent = rocket

	task.spawn(function()
		if not character or not character.Parent then
			rocket:Destroy()
			return
		end
		local started = os.clock()
		local step = 0
		while rocket.Parent and os.clock() - started < 3 do
			task.wait(0.03)
			step += 1
			if not rocket.Parent then
				return
			end

			-- Каждый шаг направлен точно к выбранной точке прицела.
			local toTarget = target - rocket.Position
			local distance = toTarget.Magnitude
			if distance <= 2 then
				rocket:Destroy()
				destroyAt(target, 8, quality, nil, "Rocket")
				return
			end
			local stepDirection = toTarget.Unit
			rocket.AssemblyLinearVelocity = stepDirection * 45
			if step % 3 == 0 then
				spawnSmoke(rocket.Position)
			end

			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { character, rocket }
			local hit = workspace:Raycast(rocket.Position, stepDirection * math.min(2, distance), params)
			if hit and hit.Instance ~= rocket then
				local position = hit.Position
				rocket:Destroy()
				destroyAt(position, 8, quality, hit.Instance, "Rocket")
				return
			end
		end
		if rocket.Parent then
			local position = rocket.Position
			rocket:Destroy()
			destroyAt(position, 8, quality, nil, "Rocket")
		end
	end)
end


local function handlePlanks(player, hitPart, hitPosition, hitNormal)
	if not hitPart then
		return
	end
	local previous = plankPoints[player]
	if not previous or os.clock() - previous.Time > 10 then
		plankPoints[player] = {
			Position = hitPosition,
			Normal = hitNormal,
			Time = os.clock(),
		}
		spawnParticleBurst(hitPosition, Color3.fromRGB(245, 175, 25), 0.25, 12, 2, 0)
		return
	end

	local start = previous.Position + previous.Normal * 0.15
	local finish = hitPosition + hitNormal * 0.15
	local length = (finish - start).Magnitude
	if length >= 1 and length <= 40 then
		local plank = Instance.new("Part")
		plank.Name = "Wooden Plank"
		plank.Shape = Enum.PartType.Block
		plank.Size = Vector3.new(2, 0.35, length)
		plank.Color = Color3.fromRGB(125, 82, 45)
		plank.Material = Enum.Material.Wood
		plank.Anchored = true
		plank.CanCollide = true
		plank.CanQuery = true
		plank.CanTouch = true
		plank.CFrame = CFrame.lookAt((start + finish) / 2, finish)
		plank.Parent = workspace
	end
	plankPoints[player] = nil
end


local function extinguishAt(position)
	for index = #fires, 1, -1 do
		local fire = fires[index]
		if not fire.Part.Parent or (fire.Position - position).Magnitude <= 5 then
			if fire.Part.Parent then
				fire.Part:Destroy()
			end
			table.remove(fires, index)
		end
	end
	spawnSmoke(position)
end


local function onAction(player, action)
	if typeof(action) ~= "table" then
		return
	end
	local weaponIndex = tonumber(action.Weapon)
	local definition = weaponsAndIndex(weaponIndex)
	if not definition then
		return
	end

	local now = os.clock()
	local cooldownKey = player.UserId .. ":" .. weaponIndex
	if cooldowns[cooldownKey] and now - cooldowns[cooldownKey] < definition.Cooldown then
		return
	end
	cooldowns[cooldownKey] = now

	local character = player.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local head = character:FindFirstChild("Head")
	local origin = head and head.Position or humanoid.RootPart.Position
	local direction = typeof(action.Direction) == "Vector3" and action.Direction or humanoid.RootPart.CFrame.LookVector
	if direction.Magnitude < 0.1 then
		direction = humanoid.RootPart.CFrame.LookVector
	else
		direction = direction.Unit
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local hit = workspace:Raycast(origin, direction * definition.Range, params)
	local hitPart = hit and hit.Instance or nil
	local hitPosition = hit and hit.Position or origin + direction * definition.Range
	local hitNormal = hit and hit.Normal or -direction
	local quality = normalizeQuality(action.Quality)
	local kind = definition.Kind

	if kind == "Planks" then
		handlePlanks(player, hitPart, hitPosition, hitNormal)
		return
	elseif kind == "C4" then
		if action.AltClick then
			handleC4(player, hitPart, hitPosition, hitNormal, quality)
		end
		return
	elseif kind == "Rocket" then
		launchRocket(player, origin, direction, hitPosition, quality)
		return
	elseif kind == "Dynamite" or kind == "Firecracker" then
		throwExplosive(origin, direction, hit, definition, quality)
		return
	elseif kind == "Extinguisher" then
		extinguishAt(hitPosition)
		return
	end

	local destruction = getVoxelDestruction()
	if not destruction or not hitPart or destruction.isIndestructible(hitPart) then
		return
	end
	if kind == "Burner" then
		spawnFlame(hitPosition + hitNormal * 0.2)
	end
	destroyAt(hitPosition, definition.Radius, quality, hitPart, kind)
end


function DestructionEngine.setup()
	if actionRemote then
		return
	end
	local remotes = ReplicatedStorage:FindFirstChild("BlocksDownRemotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "BlocksDownRemotes"
		remotes.Parent = ReplicatedStorage
	end

	actionRemote = remotes:FindFirstChild("ToolAction")
	if not actionRemote then
		actionRemote = Instance.new("RemoteEvent")
		actionRemote.Name = "ToolAction"
		actionRemote.Parent = remotes
	end
	actionRemote.OnServerEvent:Connect(onAction)

	Players.PlayerRemoving:Connect(function(player)
		local playerCharges = chargesByPlayer[player] or {}
		for _, charge in ipairs(playerCharges) do
			if charge.Part.Parent then
				charge.Part:Destroy()
			end
		end
		chargesByPlayer[player] = nil
		plankPoints[player] = nil
		for key in pairs(cooldowns) do
			if string.find(key, tostring(player.UserId) .. ":") == 1 then
				cooldowns[key] = nil
			end
		end
	end)
end


return DestructionEngine

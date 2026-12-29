-- Серверный контроллер действий инструментов "BLOCKS DOWN".
-- Клиент только отправляет направление и качество; сервер проверяет raycast,
-- дистанцию, кулдаун и правило неуязвимости перед каждым разрушением.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local AchievementManager = require(script.Parent.AchievementManager)
local NPCManager = require(script.Parent.NPCManager)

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
local explosionRemote = nil
local concussionRemote = nil
local TriggerExplosion = nil
local C4_EXPLOSION_RADIUS = 9.5
local BARREL_EXPLOSION_RADIUS = 8.5
local EXPLOSION_IMPULSE_MULTIPLIER = 2.2
local EXPLOSION_LIFT_IMPULSE = 3
local chargesByPlayer = {}
local detonatingPlayers = {}
local plankPoints = {}
local cooldowns = {}
local fires = {}
local barrelDetonating = {}
local debrisImpactConnections = {}
local debrisImpactCooldowns = {}
local detonateBarrel = nil
local detonateBarrelsInRadius = nil
local explosionWatcherStarted = false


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


-- Настоящий огонь с светом и искрами; запись в fires обеспечивает тушение огнетушителем.
local function spawnPersistentFire(position, lifetime)
	for index = #fires, 1, -1 do
		if not fires[index].Part.Parent then
			table.remove(fires, index)
		end
	end

	local anchor = Instance.new("Part")
	anchor.Name = "VoxelFire"
	anchor.Size = Vector3.new(0.4, 0.4, 0.4)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CFrame = CFrame.new(position)
	anchor.Parent = workspace

	local fire = Instance.new("Fire")
	fire.Name = "PersistentFire"
	fire.Size = 4
	fire.Parent = anchor

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 120, 25)
	light.Brightness = 3
	light.Range = 12
	light.CFrame = CFrame.new(0, 0.5, 0)
	light.Parent = anchor

	local sparks = Instance.new("ParticleEmitter")
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 225, 110), Color3.fromRGB(235, 75, 20))
	sparks.Lifetime = NumberRange.new(0.3, 0.7)
	sparks.Rate = 18
	sparks.Speed = NumberRange.new(2, 5)
	sparks.SpreadAngle = Vector2.new(35, 35)
	sparks.LightEmission = 1
	sparks.Parent = anchor

	local duration = math.clamp(tonumber(lifetime) or 9, 1, 30)
	local entry = { Part = anchor, Position = position, ExpiresAt = os.clock() + duration }
	table.insert(fires, entry)
	task.delay(duration, function()
		if anchor.Parent then
			anchor:Destroy()
		end
		for index = #fires, 1, -1 do
			if fires[index] == entry then
				table.remove(fires, index)
			end
		end
	end)
	return anchor
end


local EXPLOSIVE_KINDS = {
	Rocket = true,
	C4 = true,
	Dynamite = true,
	Firecracker = true,
	Barrel = true,
	ExplosiveBarrel = true,
	Explosion = true,
}


local DESTRUCTION_FORCE = {
	Melee = 24,
	Shotgun = 32,
	Burner = 12,
	Rocket = 55,
	C4 = 60,
	Dynamite = 55,
	Firecracker = 28,
	Barrel = 80,
	ExplosiveBarrel = 80,
	Explosion = 80,
	Lightning = 65,
	Extinguisher = 10,
	Planks = 10,
}


local function findBarrelRoot(part)
	if not part or not part:IsA("BasePart") then
		return nil
	end
	local current = part
	while current do
		if current:IsA("BasePart") and current:GetAttribute("BarrelBound") then
			return current
		end
		if current:IsA("Model") and current:GetAttribute("BarrelBound") then
			local rootPart = current.PrimaryPart or current:FindFirstChildOfClass("BasePart")
			if rootPart then
				return rootPart
			end
		end
		current = current.Parent
	end
	local destruction = getVoxelDestruction()
	if destruction and type(destruction.GetBarrelRoot) == "function" then
		return destruction.GetBarrelRoot(part)
	end
	return nil
end


local function getPlayerFromPart(part)
	local current = part
	while current do
		if current:IsA("Model") then
			local player = Players:GetPlayerFromCharacter(current)
			if player then
				return player
			end
		end
		current = current.Parent
	end
	return nil
end


local function destroyAt(position, radius, quality, primaryPart, kind, suppressExplosionFX, surfaceNormal, player, allowFloorBreak)
	local destruction = getVoxelDestruction()
	if not destruction then
		return 0
	end

	local barrelRoot = findBarrelRoot(primaryPart)
	local directBarrelHit = kind == "Melee" or kind == "Burner"
	if barrelRoot and directBarrelHit and detonateBarrel then
		return detonateBarrel(barrelRoot, player, kind)
	end
	if detonateBarrelsInRadius and kind ~= "Lightning" then
		detonateBarrelsInRadius(position, radius, player)
	end

	local isExplosion = EXPLOSIVE_KINDS[kind] == true and not suppressExplosionFX
	local force = DESTRUCTION_FORCE[kind] or 45
	local materialName = primaryPart and primaryPart.Material and primaryPart.Material.Name or nil
	local isGlass = primaryPart and (primaryPart.Material == Enum.Material.Glass or primaryPart.Transparency > 0.2)
	local broken = 0

	-- Новый attachment экспортирует Destroy; старый адаптер остаётся fallback.
	if type(destruction.Destroy) == "function" then
		local destructionMode = isExplosion
		if kind == "Lightning" or kind == "Rocket" then
			destructionMode = kind
		elseif kind == "C4" then
			destructionMode = suppressExplosionFX and "C4_NoFX" or "C4"
		end
		broken = destruction.Destroy(position, radius, force, destructionMode, surfaceNormal, allowFloorBreak) or 0
	elseif type(destruction.destroyInRadius) == "function" then
		local result
		if suppressExplosionFX then
			result = destruction.destroyInRadius(position, radius, quality, primaryPart, "C4_NoFX")
		else
			result = destruction.destroyInRadius(position, radius, quality, primaryPart, kind)
		end
		if type(result) == "number" then
			broken = result
		elseif result then
			broken = 1
		end
	end

	if player then
		if broken > 0 then
			local damage = broken * 100 + math.round(radius * 50)
			AchievementManager.record(player, "Voxels", broken)
			AchievementManager.record(player, "VoxelsSingle", broken)
			local damageTotal = AchievementManager.record(player, "Damage", damage)
			player:SetAttribute("DamageCash", damageTotal)
			AchievementManager.record(player, "DamageSingle", damage)
			if materialName then
				AchievementManager.record(player, "Material_" .. materialName, broken)
			end
			if isGlass then
				AchievementManager.record(player, "Glass", broken)
				AchievementManager.record(player, "GlassSingle", broken)
			end
			if kind == "Melee" then
				AchievementManager.record(player, "MeleeHit", 1)
				NPCManager.notify("Melee", position, player)
			elseif kind == "Burner" then
				AchievementManager.record(player, "BurnerUse", 1)
			end
			NPCManager.notify("Damage", position, player)
			if isGlass then
				NPCManager.notify("Glass", position, player)
			end
			if broken >= 20 then
				NPCManager.notify("BigVoxel", position, player)
			end
		end
		if EXPLOSIVE_KINDS[kind] then
			AchievementManager.record(player, "Explosion", 1)
			if kind == "C4" then
				AchievementManager.record(player, "C4Explosion", 1)
			end
			NPCManager.notify("Explosion", position, player)
		end
	end

	-- Бочки могут вызывать ту же систему взрыва через свой kind.
	if (kind == "Barrel" or kind == "ExplosiveBarrel") and TriggerExplosion then
		TriggerExplosion(position, radius)
	end
	return broken
end


local function isC4PlayerPart(part)
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character and part:IsDescendantOf(player.Character) then
			return true
		end
	end
	return false
end


local function getExplosionRemote()
	if explosionRemote then
		return explosionRemote
	end
	local remotes = ReplicatedStorage:FindFirstChild("BlocksDownRemotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "BlocksDownRemotes"
		remotes.Parent = ReplicatedStorage
	end
	explosionRemote = remotes:FindFirstChild("ExplosionFX")
	if not explosionRemote then
		explosionRemote = Instance.new("RemoteEvent")
		explosionRemote.Name = "ExplosionFX"
		explosionRemote.Parent = remotes
	end
	return explosionRemote
end


local function getConcussionRemote()
	if concussionRemote then
		return concussionRemote
	end
	local remotes = ReplicatedStorage:FindFirstChild("BlocksDownRemotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "BlocksDownRemotes"
		remotes.Parent = ReplicatedStorage
	end
	concussionRemote = remotes:FindFirstChild("ConcussionFX")
	if not concussionRemote then
		concussionRemote = Instance.new("RemoteEvent")
		concussionRemote.Name = "ConcussionFX"
		concussionRemote.Parent = remotes
	end
	return concussionRemote
end


local function notifyNearbyConcussion(position, radius)
	local remote = getConcussionRemote()
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local root = character and (character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Head"))
		if root and root:IsA("BasePart") and (root.Position - position).Magnitude <= radius then
			remote:FireClient(player, position)
		end
	end
end


local function isExplosionProtectedPart(part, allowFloorBreak)
	local destruction = getVoxelDestruction()
	if destruction and type(destruction.IsProtected) == "function" and destruction.IsProtected(part, allowFloorBreak) then
		return true
	end
	local fullName = string.lower(part:GetFullName())
	if part:IsA("SpawnLocation")
		or string.find(fullName, "spawn", 1, true)
		or part.Material == Enum.Material.Basalt
		or string.find(fullName, "basalt", 1, true)
		or string.find(fullName, "базальт", 1, true) then
		return true
	end
	return isC4PlayerPart(part)
end


local function playLoadedSound(sound, owner)
	local function play()
		if owner.Parent and not sound.IsPlaying then
			pcall(function()
				sound:Play()
			end)
		end
	end
	if sound.IsLoaded then
		play()
	else
		sound.Loaded:Once(play)
	end
end


local function spawnExplosionVisual(position, radius)
	local isMajorExplosion = radius >= 8

	local anchor = Instance.new("Part")
	anchor.Name = "VoxelEffect"
	anchor.Size = Vector3.new(0.1, 0.1, 0.1)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CFrame = CFrame.new(position)
	anchor.Parent = workspace

	-- Короткая яркая вспышка ровно на 0.15 секунды.
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 190, 70)
	light.Brightness = isMajorExplosion and 14 or 8
	light.Range = isMajorExplosion and 60 or 30
	light.Parent = anchor
	task.delay(0.15, function()
		if light.Parent then
			light:Destroy()
		end
	end)

	-- Короткий неоновый огненный шар раскрывается поверх эпицентра.
	local fireball = Instance.new("Part")
	fireball.Name = "ExplosionFireball"
	fireball.Shape = Enum.PartType.Ball
	fireball.Size = Vector3.new(2, 2, 2)
	fireball.Color = Color3.fromRGB(255, 85, 15)
	fireball.Material = Enum.Material.Neon
	fireball.Transparency = 0.18
	fireball.Anchored = true
	fireball.CanCollide = false
	fireball.CanQuery = false
	fireball.CanTouch = false
	fireball.CFrame = CFrame.new(position)
	fireball.Parent = workspace
	local fireballSize = math.max(12, radius * 2)
	local fireballTween = TweenService:Create(fireball, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(fireballSize, fireballSize, fireballSize),
		Transparency = 1,
	})
	fireballTween:Play()
	task.delay(0.5, function()
		if fireball.Parent then
			fireball:Destroy()
		end
	end)

	-- Быстрая сфера ударной волны: 2 → 45 студов и 0.3 → 1 прозрачность.
	local sphere = Instance.new("Part")
	sphere.Name = "ExplosionShockwave"
	sphere.Shape = Enum.PartType.Ball
	sphere.Size = Vector3.new(2, 2, 2)
	sphere.Color = Color3.fromRGB(255, 165, 0)
	sphere.Material = Enum.Material.Neon
	sphere.Transparency = 0.3
	sphere.Anchored = true
	sphere.CanCollide = false
	sphere.CanQuery = false
	sphere.CanTouch = false
	sphere.CFrame = CFrame.new(position)
	sphere.Parent = workspace
	local targetSize = isMajorExplosion and 45 or math.max(2, radius * 2)
	local tween = TweenService:Create(sphere, TweenInfo.new(isMajorExplosion and 0.45 or 0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(targetSize, targetSize, targetSize),
		Transparency = 1,
	})
	tween:Play()
	task.delay(0.7, function()
		if sphere.Parent then
			sphere:Destroy()
		end
	end)

	-- Плотный тёмный дым и оранжевые искры.
	local smoke = Instance.new("ParticleEmitter")
	smoke.Color = ColorSequence.new(Color3.fromRGB(45, 45, 48), Color3.fromRGB(20, 20, 22))
	smoke.Size = NumberSequence.new(
		NumberSequenceKeypoint.new(0, 1.5),
		NumberSequenceKeypoint.new(1, 5)
	)
	smoke.Transparency = NumberSequence.new(
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1)
	)
	smoke.Lifetime = NumberRange.new(0.8, 1.6)
	smoke.Rate = 45
	smoke.Speed = NumberRange.new(radius * 0.8, radius * 2)
	smoke.SpreadAngle = Vector2.new(180, 180)
	smoke.Acceleration = Vector3.new(0, 1, 0)
	smoke.Parent = anchor

	local sparks = Instance.new("ParticleEmitter")
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 225, 110), Color3.fromRGB(235, 75, 20))
	sparks.Lifetime = NumberRange.new(0.2, 0.5)
	sparks.Rate = 60
	sparks.Speed = NumberRange.new(radius * 1.5, radius * 3)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.LightEmission = 1
	sparks.Parent = anchor

	if isMajorExplosion then
		-- Два проверенных ID дают громкий взрыв с низким басовым слоем.
		local bass = Instance.new("Sound")
		bass.Name = "ExplosionBass"
		bass.SoundId = "rbxassetid://5801257793"
		bass.Volume = 1
		bass.PlaybackSpeed = 0.65
		bass.RollOffMaxDistance = 200
		bass.Parent = anchor
		playLoadedSound(bass, anchor)

		local crack = Instance.new("Sound")
		crack.Name = "ExplosionCrack"
		crack.SoundId = "rbxassetid://421058925"
		crack.Volume = 0.75
		crack.PlaybackSpeed = 0.55
		crack.RollOffMaxDistance = 200
		crack.Parent = anchor
		playLoadedSound(crack, anchor)
	end

	task.delay(isMajorExplosion and 4 or 2, function()
		if anchor.Parent then
			anchor:Destroy()
		end
	end)
end


TriggerExplosion = function(position, radius)
	if typeof(position) ~= "Vector3" then
		return
	end
	radius = math.max(1, radius or C4_EXPLOSION_RADIUS)
	spawnExplosionVisual(position, radius)

	-- Сильный импульс от эпицентра вверх и в стороны.
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	local ignoredCharacters = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			table.insert(ignoredCharacters, player.Character)
		end
	end
	overlap.FilterDescendantsInstances = ignoredCharacters
	local isMajorExplosion = radius >= 8
	local pushRadius = isMajorExplosion and math.clamp(radius * 2.8, 25, 30) or radius * 2.5
	local parts = workspace:GetPartBoundsInRadius(position, pushRadius, overlap)
	for _, part in ipairs(parts) do
		if not part.Anchored and not isExplosionProtectedPart(part) then
			local difference = part.Position - position
			local distance = difference.Magnitude
			local direction = distance > 0.01 and difference.Unit or Vector3.new(0, 1, 0)
			local impulseDirection = (direction + Vector3.new(0, 0.8, 0)).Unit
			local falloff = math.clamp(1 - distance / pushRadius, 0.15, 1)
			local force = (45 + radius * 10) * falloff * EXPLOSION_IMPULSE_MULTIPLIER
			local impulse = impulseDirection * force * part:GetMass() + Vector3.new(0, part:GetMass() * EXPLOSION_LIFT_IMPULSE, 0)
			part:ApplyImpulse(impulse)
		end
	end

	-- Крупные взрывы трясут камеру на расстоянии до 60 studs.
	local remote = getExplosionRemote()
	local concussion = getConcussionRemote()
	local shakeRadius = isMajorExplosion and 60 or 40
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local root = character and (character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Head"))
		if root and root:IsA("BasePart") then
			local distance = (root.Position - position).Magnitude
			if distance <= 22 then
				concussion:FireClient(player, position)
			end
			if distance <= shakeRadius then
				local strength = math.clamp(1 - distance / shakeRadius, 0.08, 1)
				if isMajorExplosion then
					strength = math.clamp(strength * 1.35, 0.1, 1.5)
				end
				remote:FireClient(player, position, strength)
			end
		end
	end
end

DestructionEngine.TriggerExplosion = TriggerExplosion


-- Публичные серверные примитивы для погодных эффектов и других инструментов.
DestructionEngine.DestroyAt = function(position, radius, quality, part, kind, surfaceNormal, player, allowFloorBreak)
	return destroyAt(position, radius, normalizeQuality(quality), part, kind, true, surfaceNormal, player, allowFloorBreak)
end


DestructionEngine.ForceBreakPart = function(part, position, player)
	if not part or not part:IsA("BasePart") or not part.Parent or typeof(position) ~= "Vector3"
		or isExplosionProtectedPart(part, false) then
		return false
	end

	local volume = part.Size.X * part.Size.Y * part.Size.Z
	local damage = math.max(100, math.round(volume * 25))
	part.Anchored = false
	part:BreakJoints()
	part.CanTouch = false
	part.CastShadow = false
	part:SetAttribute("IsDebrisShard", true)
	local offset = part.Position - position
	local direction = offset.Magnitude > 0.1 and offset.Unit or Vector3.yAxis
	part:ApplyImpulse((direction * 38 + Vector3.new(0, 15, 0)) * part.AssemblyMass)
	Debris:AddItem(part, 4.5)

	if player then
		AchievementManager.record(player, "Voxels", 1)
		AchievementManager.record(player, "VoxelsSingle", 1)
		local damageTotal = AchievementManager.record(player, "Damage", damage)
		player:SetAttribute("DamageCash", damageTotal)
		AchievementManager.record(player, "DamageSingle", damage)
		NPCManager.notify("Damage", position, player)
	end
	return true
end


DestructionEngine.SpawnPersistentFire = spawnPersistentFire


DestructionEngine.PlaySound = function(position, soundId, volume, playbackSpeed, lifetime)
	if typeof(position) ~= "Vector3" or type(soundId) ~= "string" then
		return nil
	end
	local anchor = Instance.new("Part")
	anchor.Name = "VoxelSound"
	anchor.Size = Vector3.new(0.1, 0.1, 0.1)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CFrame = CFrame.new(position)
	anchor.Parent = workspace

	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.Volume = math.clamp(tonumber(volume) or 1, 0, 10)
	sound.PlaybackSpeed = math.clamp(tonumber(playbackSpeed) or 1, 0.1, 5)
	sound.RollOffMaxDistance = 200
	sound.Parent = anchor
	playLoadedSound(sound, anchor)

	task.delay(math.clamp(tonumber(lifetime) or 4, 0.5, 15), function()
		if anchor.Parent then
			anchor:Destroy()
		end
	end)
	return anchor
end


local GROUND_SLAM_RADIUS = 3.5
local GROUND_SLAM_RAY_LENGTH = 20


local function isGroundSlamDebris(part)
	if not part or not part:IsA("BasePart") then
		return false
	end
	if not part.Anchored and part.AssemblyLinearVelocity.Magnitude > 1 then
		return true
	end
	if part.CollisionGroup == "VoxelDust" or part:GetAttribute("IsDebrisShard") then
		return true
	end
	local partName = string.lower(part.Name)
	return partName == "glassshard"
		or partName == "voxelscrap"
		or partName == "voxeldebris"
		or partName == "debris"
end


local function watchDebrisImpact(part)
	if not part:IsA("BasePart") or debrisImpactConnections[part] then
		return
	end
	local partName = string.lower(part.Name)
	local isMarkedDebris = part:GetAttribute("IsDebrisShard")
		or part.CollisionGroup == "VoxelDust"
		or partName == "glassshard"
		or partName == "voxelscrap"
		or partName == "voxeldebris"
		or partName == "debris"
	if not isMarkedDebris then
		return
	end

	task.defer(function()
		if not part.Parent or part.Anchored or part.AssemblyMass < 5 then
			return
		end

		local connection = part.Touched:Connect(function()
			if not part.Parent
				or part.Anchored
				or part.AssemblyMass < 5 then
				return
			end
			local now = os.clock()
			if now < (debrisImpactCooldowns[part] or 0) then
				return
			end
			debrisImpactCooldowns[part] = now + 0.75
			notifyNearbyConcussion(part.Position, 18)
		end)
		debrisImpactConnections[part] = connection
		part.Destroying:Once(function()
			connection:Disconnect()
			debrisImpactConnections[part] = nil
			debrisImpactCooldowns[part] = nil
		end)
	end)
end


local function findGroundSlamHit(origin, character)
	local currentOrigin = origin
	for _ = 1, 8 do
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character }
		local hit = workspace:Raycast(currentOrigin, Vector3.new(0, -GROUND_SLAM_RAY_LENGTH, 0), params)
		if not hit then
			return nil
		end
		if isGroundSlamDebris(hit.Instance) then
			currentOrigin = hit.Position - Vector3.new(0, 0.75, 0)
		else
			return hit
		end
	end
	return nil
end


-- Серверный Ground Slam: один удар пробивает нужное число этажей под ногами игрока.
function DestructionEngine.GroundSlam(player, impactPosition, impactSpeed)
	if not player or typeof(impactPosition) ~= "Vector3" or type(impactSpeed) ~= "number" then
		return 0
	end
	local speed = math.max(0, impactSpeed)
	local floors = speed > 100 and 4 or (speed >= 70 and 2 or (speed >= 45 and 1 or 0))
	if floors == 0 then
		return 0
	end

	local character = player.Character
	if not character then
		return 0
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root then
		return 0
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local origin = impactPosition - Vector3.new(0, root.Size.Y * 0.5 + 0.25, 0)
	local destroyed = 0
	local blocked = false
	local lastPosition = origin

	for _ = 1, floors do
		local hit = findGroundSlamHit(origin, character)
		if not hit then
			break
		end
		local part = hit.Instance
		lastPosition = hit.Position
		local isTerrain = part:IsA("Terrain")
		local isProtected = isTerrain
			or part:IsA("SpawnLocation")
			or (part:IsA("BasePart") and isExplosionProtectedPart(part, true))
		if isProtected then
			blocked = true
			break
		end

		local broken = destroyAt(hit.Position, GROUND_SLAM_RADIUS, "High", part, "GroundSlam", false, hit.Normal, player, true)
		if broken <= 0 then
			blocked = true
			break
		end
		destroyed += 1
		if TriggerExplosion then
			TriggerExplosion(hit.Position, GROUND_SLAM_RADIUS)
		end
		local partHeight = part:IsA("BasePart") and part.Size.Y or 1
		origin = Vector3.new(origin.X, hit.Position.Y - math.max(2, partHeight + 1), origin.Z)
	end

	local velocity = root.AssemblyLinearVelocity
	if blocked then
		-- Защищённая опора останавливает падение, но даёт пыль и тряску.
		root.AssemblyLinearVelocity = Vector3.new(velocity.X, 0, velocity.Z)
		spawnParticleBurst(lastPosition, Color3.fromRGB(180, 180, 180), 0.8, 24, 4, 0)
		if TriggerExplosion then
			TriggerExplosion(lastPosition, 2)
		end
	elseif destroyed > 0 then
		-- После пробития пола игрок не застревает на краю пробоины и продолжает падать.
		if humanoid then
			humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
		end
		root.AssemblyLinearVelocity = Vector3.new(velocity.X, -math.max(18, speed * 0.35), velocity.Z)
	else
		spawnParticleBurst(lastPosition, Color3.fromRGB(180, 180, 180), 0.8, 24, 4, 0)
		if TriggerExplosion then
			TriggerExplosion(lastPosition, 2)
		end
	end
	return destroyed
end


detonateBarrel = function(rootPart, player, sourceKind)
	if not rootPart or not rootPart.Parent or barrelDetonating[rootPart] or rootPart:GetAttribute("BarrelDetonated") then
		return 0
	end
	local destruction = getVoxelDestruction()
	if destruction and type(destruction.IsProtected) == "function" and destruction.IsProtected(rootPart) then
		return 0
	end

	barrelDetonating[rootPart] = true
	rootPart:SetAttribute("BarrelDetonated", true)
	local position = rootPart.Position
	local model = rootPart:FindFirstAncestorOfClass("Model")
	if model and model:GetAttribute("BarrelBound") then
		model:Destroy()
	elseif rootPart.Parent then
		rootPart:Destroy()
	end

	local broken = destroyAt(position, BARREL_EXPLOSION_RADIUS, "High", nil, "Barrel", false, nil, player)
	if player and broken > 0 then
		if sourceKind == "Melee" then
			AchievementManager.record(player, "MeleeHit", 1)
			NPCManager.notify("Melee", position, player)
		elseif sourceKind == "Burner" then
			AchievementManager.record(player, "BurnerUse", 1)
		end
	end
	task.delay(1, function()
		barrelDetonating[rootPart] = nil
	end)
	return broken
end


detonateBarrelsInRadius = function(position, radius, player)
	if not detonateBarrel or typeof(position) ~= "Vector3" then
		return
	end
	local parts = workspace:GetPartBoundsInRadius(position, math.max(1, radius))
	local seen = {}
	for _, part in ipairs(parts) do
		local rootPart = findBarrelRoot(part)
		if rootPart and rootPart.Parent and not seen[rootPart] then
			seen[rootPart] = true
			detonateBarrel(rootPart, player, "Explosion")
		end
	end
end


local function removeC4Scripts(model)
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("Script") or descendant:IsA("LocalScript") then
			descendant:Destroy()
		end
	end
end


local function hasC4BasePart(model)
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			return true
		end
	end
	return false
end


local function createFallbackC4Model()
	local model = Instance.new("Model")
	model.Name = "C4"

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Shape = Enum.PartType.Block
	handle.Size = Vector3.new(0.5, 0.5, 0.25)
	handle.Color = Color3.fromRGB(65, 85, 60)
	handle.Material = Enum.Material.Metal
	handle.Anchored = false
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Parent = model
	model.PrimaryPart = handle
	return model
end


local function cloneC4Model()
	local modelsFolder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local source = modelsFolder and modelsFolder:FindFirstChild("C4")
	if not source or not source:IsA("Model") then
		return nil
	end
	local success, clone = pcall(function()
		return source:Clone()
	end)
	if not success or not clone then
		return nil
	end
	return clone
end


local function ensureC4Handle(model)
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
	handle.Anchored = false
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.CFrame = cf
	handle.Parent = model
	model.PrimaryPart = handle
	return handle
end


local function hasC4WeldBetween(part, handle)
	for _, constraint in ipairs(part:GetChildren()) do
		if constraint:IsA("WeldConstraint")
			and ((constraint.Part0 == handle and constraint.Part1 == part)
				or (constraint.Part0 == part and constraint.Part1 == handle)) then
			return true
		end
	end
	return false
end


-- Подготавливаем клон: все его части свариваются с одним основным Handle.
local function prepareC4Model(model)
	local handle = nil
	local success = pcall(function()
		removeC4Scripts(model)
		if not hasC4BasePart(model) then
			return
		end
		handle = ensureC4Handle(model)
		if not handle then
			return
		end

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
			if part ~= handle and not hasC4WeldBetween(part, handle) then
				local weld = Instance.new("WeldConstraint")
				weld.Name = "C4PartWeld"
				weld.Part0 = handle
				weld.Part1 = part
				weld.Parent = part
			end
		end
	end)
	if not success or not handle then
		return nil
	end
	return { Model = model, Handle = handle }
end


local function createC4Charge(hitPart, hitPosition, hitNormal)
	local sourceModel = cloneC4Model()
	local prepared = sourceModel and prepareC4Model(sourceModel) or nil

	if not prepared then
		if sourceModel then
			sourceModel:Destroy()
		end
		local fallbackModel = createFallbackC4Model()
		prepared = prepareC4Model(fallbackModel)
		if not prepared then
			fallbackModel:Destroy()
			return nil
		end
	end

	local model = prepared.Model
	local handle = prepared.Handle
	model.Name = "C4"
	model.Parent = workspace

	local oriented = false
	local centerPosition = hitPosition
	local orientationSuccess = pcall(function()
		model:PivotTo(CFrame.identity)
		local boundsSuccess, boundingCFrame, modelSize = pcall(function()
			return model:GetBoundingBox()
		end)
		if not boundsSuccess or not boundingCFrame or not modelSize then
			return
		end

		-- Если тонкая ось модели не Z, компенсируем поворот локальной осью.
		local correction = CFrame.identity
		local modelDepth = modelSize.Z
		if modelSize.Y < modelSize.Z and modelSize.Y <= modelSize.X then
			correction = CFrame.Angles(math.rad(90), 0, 0)
			modelDepth = modelSize.Y
		elseif modelSize.X < modelSize.Z and modelSize.X <= modelSize.Y then
			correction = CFrame.Angles(0, math.rad(90), 0)
			modelDepth = modelSize.X
		end
		modelDepth = math.max(0.1, modelDepth)

		local hitPos = hitPosition
		centerPosition = hitPos + hitNormal * (modelDepth * 0.5 + 0.05)
		local cframe = CFrame.lookAt(
			hitPos + hitNormal * (modelDepth * 0.5 + 0.05),
			hitPos + hitNormal * (modelDepth * 0.5 + 1.05)
		) * correction
		model:PivotTo(cframe)
		oriented = true
	end)
	if not orientationSuccess or not oriented then
		model:Destroy()
		return nil
	end

	-- Сварка создаётся до фиксации Handle, чтобы не сваривать два anchored part.
	local weldSuccess = pcall(function()
		local weld = Instance.new("WeldConstraint")
		weld.Name = "C4WallWeld"
		weld.Part0 = hitPart
		weld.Part1 = handle
		weld.Parent = handle
	end)
	if not weldSuccess then
		model:Destroy()
		return nil
	end
	handle.Anchored = true

	return {
		Model = model,
		Handle = handle,
		Part = handle,
		Position = centerPosition,
		TargetPart = hitPart,
		Normal = hitNormal,
	}
end


local function detonateC4(player, quality, radius)
	if detonatingPlayers[player] then
		return
	end
	local pending = chargesByPlayer[player] or {}
	local knownCharges = {}
	for _, charge in ipairs(pending) do
		if charge.Model then
			knownCharges[charge.Model] = true
		end
	end

	-- Дополняем список зарядами, которые реально находятся в Workspace.
	for _, descendant in ipairs(workspace:GetDescendants()) do
		if descendant:IsA("Model") and descendant.Name == "C4" and not knownCharges[descendant] then
			if descendant:GetAttribute("C4OwnerUserId") == player.UserId then
				local primaryPart = descendant.PrimaryPart
				if primaryPart then
					table.insert(pending, {
						Model = descendant,
						Handle = primaryPart,
						Part = primaryPart,
						Position = primaryPart.Position,
						TargetPart = nil,
					})
					knownCharges[descendant] = true
				end
			end
		end
	end
	if #pending == 0 then
		return
	end

	detonatingPlayers[player] = true
	chargesByPlayer[player] = {}
	radius = radius or C4_EXPLOSION_RADIUS
	local total = #pending

	for index, charge in ipairs(pending) do
		task.delay((index - 1) * 0.15, function()
			local position = charge.Position
			local primaryPart = charge.Model and charge.Model.PrimaryPart
			if primaryPart and primaryPart.Parent then
				position = primaryPart.Position
			else
				local handle = charge.Handle or charge.Part
				if handle and handle.Parent then
					position = handle.Position
				end
			end
			local targetPart = charge.TargetPart
			if charge.Model and charge.Model.Parent then
				charge.Model:Destroy()
			elseif charge.Part and charge.Part.Parent then
				charge.Part:Destroy()
			end
			if targetPart and not targetPart.Parent then
				targetPart = nil
			end
			destroyAt(position, radius, quality, targetPart, "C4", true, charge.Normal, player)
			TriggerExplosion(position, radius)
		end)
	end

	-- Снимаем блокировку только после взрыва последнего заряда.
	task.delay(total * 0.15 + 0.1, function()
		detonatingPlayers[player] = nil
	end)
end


local function handleC4(player, action, fallbackPart, fallbackPosition, fallbackNormal)
	local hitPart = action.HitPart
	local hitPosition = action.HitPosition
	local hitNormal = action.HitNormal
	local validClientHit = false
	if typeof(hitPart) == "Instance" and hitPart:IsA("BasePart") then
		validClientHit = typeof(hitPosition) == "Vector3"
			and typeof(hitNormal) == "Vector3"
			and hitNormal.Magnitude >= 0.1
	end
	if not validClientHit then
		hitPart = fallbackPart
		hitPosition = fallbackPosition
		hitNormal = fallbackNormal
	end

	if typeof(hitPart) ~= "Instance" or not hitPart:IsA("BasePart") or not hitPart.Parent then
		return
	end
	if typeof(hitPosition) ~= "Vector3" or typeof(hitNormal) ~= "Vector3" or hitNormal.Magnitude < 0.1 then
		return
	end
	if hitPart:IsA("SpawnLocation") or isC4PlayerPart(hitPart) then
		return
	end

	hitNormal = hitNormal.Unit
	local charge = createC4Charge(hitPart, hitPosition, hitNormal)
	if not charge then
		return
	end
	charge.Model:SetAttribute("C4OwnerUserId", player.UserId)
	AchievementManager.record(player, "C4Install", 1)
	NPCManager.notify("C4Install", hitPosition, player)
	local charges = chargesByPlayer[player] or {}
	table.insert(charges, charge)
	chargesByPlayer[player] = charges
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


local function throwExplosive(player, origin, direction, hit, definition, quality)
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
			destroyAt(position, definition.Radius, quality, hit and hit.Instance or nil, definition.Kind, false, nil, player)
			if TriggerExplosion then
				TriggerExplosion(position, definition.Radius)
			end
		end
	end)
end


local ROCKET_EXPLOSION_RADIUS = 10.5


local function detonateRocket(position, hitPart, player, quality)
	destroyAt(position, ROCKET_EXPLOSION_RADIUS, quality, hitPart, "Rocket", false, nil, player)
	if TriggerExplosion then
		TriggerExplosion(position, ROCKET_EXPLOSION_RADIUS)
	end
end


local function launchRocket(player, origin, direction, targetPosition, quality)
	local character = player.Character
	local target = targetPosition or (origin + direction * 100)
	local flightDirection = target - origin
	if flightDirection.Magnitude < 0.1 then
		flightDirection = direction
	end
	flightDirection = flightDirection.Unit
	local muzzleOrigin = origin + flightDirection * 1.5
	if (target - muzzleOrigin).Magnitude <= 1.5 then
		detonateRocket(target, nil, player, quality)
		return
	end

	local rocket = Instance.new("Part")
	rocket.Name = "RPG Rocket"
	rocket:SetAttribute("Indestructible", true)
	rocket.Shape = Enum.PartType.Cylinder
	rocket.Size = Vector3.new(0.35, 0.9, 0.35)
	rocket.Color = Color3.fromRGB(70, 75, 80)
	rocket.Material = Enum.Material.Metal
	rocket.Anchored = false
	rocket.CanCollide = false
	rocket.CanQuery = false
	rocket.CanTouch = false
	rocket.CFrame = CFrame.lookAt(muzzleOrigin, muzzleOrigin + flightDirection)
		* CFrame.Angles(math.pi / 2, 0, 0)
	rocket.Parent = workspace
	rocket.AssemblyLinearVelocity = flightDirection * 45

	local trailAttachment = Instance.new("Attachment")
	trailAttachment.Position = Vector3.new(0, 0.45, 0)
	trailAttachment.Parent = rocket

	local flameTrail = Instance.new("ParticleEmitter")
	flameTrail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 130)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 110, 20)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 35, 10)),
	})
	flameTrail.Lifetime = NumberRange.new(0.2, 0.45)
	flameTrail.Rate = 100
	flameTrail.Speed = NumberRange.new(6, 13)
	flameTrail.SpreadAngle = Vector2.new(16, 16)
	flameTrail.EmissionDirection = Enum.NormalId.Top
	flameTrail.LightEmission = 1
	flameTrail.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.6),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	flameTrail.Parent = trailAttachment

	local smokeTrail = Instance.new("ParticleEmitter")
	smokeTrail.Color = ColorSequence.new(Color3.fromRGB(42, 42, 45), Color3.fromRGB(18, 18, 20))
	smokeTrail.Lifetime = NumberRange.new(0.8, 1.5)
	smokeTrail.Rate = 110
	smokeTrail.Speed = NumberRange.new(3, 7)
	smokeTrail.SpreadAngle = Vector2.new(20, 20)
	smokeTrail.EmissionDirection = Enum.NormalId.Top
	smokeTrail.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.8),
		NumberSequenceKeypoint.new(1, 3.2),
	})
	smokeTrail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22),
		NumberSequenceKeypoint.new(1, 1),
	})
	smokeTrail.Parent = trailAttachment

	-- BodyForce компенсирует workspace.Gravity: при стандартной положительной гравитации сила направлена вверх.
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

			-- Направление к цели корректируется только по прямой линии прицела.
			local toTarget = target - rocket.Position
			local distance = toTarget.Magnitude
			if distance <= 1.5 then
				rocket:Destroy()
				detonateRocket(target, nil, player, quality)
				return
			end
			local stepDirection = toTarget.Unit
			rocket.AssemblyLinearVelocity = stepDirection * 45
			if step % 2 == 0 then
				spawnParticleBurst(rocket.Position, Color3.fromRGB(255, 120, 25), 0.35, 32, 4, 1)
			end
			if step % 3 == 0 then
				spawnSmoke(rocket.Position)
			end

			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { character, rocket }
			local hit = workspace:Raycast(rocket.Position, stepDirection * math.min(2, distance), params)
			if hit and hit.Instance ~= rocket then
				local position = hit.Position
				local hitPart = hit.Instance:IsA("BasePart") and hit.Instance or nil
				rocket:Destroy()
				detonateRocket(position, hitPart, player, quality)
				return
			end
		end
		if rocket.Parent then
			local position = rocket.Position
			rocket:Destroy()
			detonateRocket(position, nil, player, quality)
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
	if action.Command == "DetonateC4" or action.C4Action == "DetonateC4" then
		detonateC4(player, normalizeQuality(action.Quality), C4_EXPLOSION_RADIUS)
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
		local shouldDetonate = action.C4Action == "Detonate"
		if action.C4Action == nil and action.AltClick == true then
			shouldDetonate = true
		end
		if shouldDetonate then
			detonateC4(player, quality, C4_EXPLOSION_RADIUS)
		else
			handleC4(player, action, hitPart, hitPosition, hitNormal)
		end
		return
	elseif kind == "Rocket" then
		launchRocket(player, origin, direction, hitPosition, quality)
		return
	elseif kind == "Dynamite" or kind == "Firecracker" then
		throwExplosive(player, origin, direction, hit, definition, quality)
		return
	elseif kind == "Extinguisher" then
		AchievementManager.record(player, "ExtinguisherUse", 1)
		extinguishAt(hitPosition)
		return
	end

	local destruction = getVoxelDestruction()
	if not destruction or not hitPart then
		return
	end
	if type(destruction.isIndestructible) == "function" and destruction.isIndestructible(hitPart) then
		return
	end
	if kind == "Burner" then
		spawnFlame(hitPosition + hitNormal * 0.2)
	end
	destroyAt(hitPosition, definition.Radius, quality, hitPart, kind, false, hitNormal, player)
end


local function handleExplosion(explosion)
	if not explosion.Parent or explosion:GetAttribute("BlocksDownVoxelHandled") then
		return
	end
	explosion:SetAttribute("BlocksDownVoxelHandled", true)
	pcall(function()
		explosion.DestroyJointRadiusPercent = 0
	end)

	local processed = false
	local allowZeroPosition = false
	local positionConnection = nil
	local function process()
		if processed or not explosion.Parent then
			return
		end
		pcall(function()
			explosion.DestroyJointRadiusPercent = 0
		end)
		local position = explosion.Position
		if typeof(position) ~= "Vector3" then
			return
		end
		if not allowZeroPosition and position == Vector3.zero then
			return
		end
		processed = true
		if positionConnection then
			positionConnection:Disconnect()
		end

		local radius = BARREL_EXPLOSION_RADIUS
		local success, blastRadius = pcall(function()
			return explosion.BlastRadius
		end)
		local numericBlastRadius = success and tonumber(blastRadius) or nil
		if numericBlastRadius then
			radius = math.clamp(numericBlastRadius, 8, 9)
		end
		local player = nil
		local playerUserId = explosion:GetAttribute("PlayerUserId")
		if type(playerUserId) == "number" then
			player = Players:GetPlayerByUserId(playerUserId)
		end
		task.spawn(function()
			destroyAt(position, radius, "High", nil, "Explosion", false, nil, player)
			if TriggerExplosion then
				TriggerExplosion(position, radius)
			end
		end)
	end

	positionConnection = explosion:GetPropertyChangedSignal("Position"):Connect(process)
	task.defer(process)
	task.delay(0.25, function()
		allowZeroPosition = true
		process()
	end)
end


local function startExplosionWatcher()
	if explosionWatcherStarted then
		return
	end
	explosionWatcherStarted = true

	local destruction = getVoxelDestruction()
	if destruction and type(destruction.setBarrelExplodedHandler) == "function" then
		destruction.setBarrelExplodedHandler(function(part, _position, sourcePart)
			detonateBarrel(part, getPlayerFromPart(sourcePart), "Explosion")
		end)
	end

	for _, descendant in ipairs(workspace:GetDescendants()) do
		if descendant:IsA("Explosion") then
			handleExplosion(descendant)
		elseif descendant:IsA("BasePart") then
			watchDebrisImpact(descendant)
		end
	end
	workspace.DescendantAdded:Connect(function(instance)
		if instance:IsA("Explosion") then
			handleExplosion(instance)
		elseif instance:IsA("BasePart") then
			watchDebrisImpact(instance)
		end
	end)
end


function DestructionEngine.setup()
	getExplosionRemote()
	getConcussionRemote()
	startExplosionWatcher()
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
			if charge.Model and charge.Model.Parent then
				charge.Model:Destroy()
			elseif charge.Part and charge.Part.Parent then
				charge.Part:Destroy()
			end
		end
		chargesByPlayer[player] = nil
		detonatingPlayers[player] = nil
		for _, descendant in ipairs(workspace:GetDescendants()) do
			if descendant:IsA("Model") and descendant.Name == "C4" and descendant:GetAttribute("C4OwnerUserId") == player.UserId then
				descendant:Destroy()
			end
		end
		plankPoints[player] = nil
		for key in pairs(cooldowns) do
			if string.find(tostring(key), tostring(player.UserId) .. ":") == 1 then
				cooldowns[key] = nil
			end
		end
	end)
end


return DestructionEngine

--!strict
-- ServerScriptService -> ModuleScript "VoxelDestruction" (Часть 1/2)
local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local VoxelDestruction = {}

local DESTRUCTIBLE_TAG = "Destructible"
local DUST_GROUP = "VoxelDust"
local STRUCTURE_GROUP = "Structures"
local PLAYER_GROUP = "Players"

local VOXEL_SIZE = 1.0
local MIN_REMAINING_SIZE = 0.2
local MAX_ACTIVE_CHUNKS = 180
local MAX_GLASS_SHARDS = 40
local GLASS_SHARDS_MIN_PER_HIT = 12
local GLASS_SHARDS_MAX_PER_HIT = 15
local EXPLOSION_IMPULSE_MULTIPLIER = 2.2
local EXPLOSION_LIFT_IMPULSE = 3
type DestructionMode = boolean | string

local MATERIAL_PHYSICS: { [Enum.Material]: PhysicalProperties } = {
	[Enum.Material.Wood] = PhysicalProperties.new(0.65, 0.60, 0.15, 1.0, 0.5),
	[Enum.Material.WoodPlanks] = PhysicalProperties.new(0.65, 0.60, 0.15, 1.0, 0.5),
	[Enum.Material.Brick] = PhysicalProperties.new(1.90, 0.85, 0.04, 1.0, 0.5),
	[Enum.Material.Concrete] = PhysicalProperties.new(2.40, 0.85, 0.04, 1.0, 0.5),
	[Enum.Material.Slate] = PhysicalProperties.new(2.30, 0.80, 0.05, 1.0, 0.5),
	[Enum.Material.Metal] = PhysicalProperties.new(7.80, 0.45, 0.12, 1.0, 0.5),
	[Enum.Material.DiamondPlate] = PhysicalProperties.new(7.80, 0.45, 0.12, 1.0, 0.5),
	[Enum.Material.CorrodedMetal] = PhysicalProperties.new(7.20, 0.55, 0.10, 1.0, 0.5),
	[Enum.Material.Glass] = PhysicalProperties.new(2.50, 0.90, 0.00, 1.0, 1.0),
}

local activeScrapsQueue: { BasePart } = {}
local activeGlassQueue: { BasePart } = {}


local function scheduleDebrisLifecycle(part: BasePart)
	if part:GetAttribute("DebrisLifecycleStarted") then
		return
	end
	part:SetAttribute("DebrisLifecycleStarted", true)
	part.CanTouch = false
	part.CastShadow = false
	Debris:AddItem(part, 4.5)
end


local function registerAndTrim(queue: { BasePart }, item: BasePart, limit: number)
	for index = #queue, 1, -1 do
		local queuedPart = queue[index]
		if not queuedPart or not queuedPart.Parent then
			table.remove(queue, index)
		end
	end
	table.insert(queue, item)
	while #queue > limit do
		local oldest = table.remove(queue, 1)
		if oldest and oldest.Parent then
			oldest:Destroy()
		end
	end
end


local function registerGlassShard(item: BasePart)
	-- Удаляем записи уже исчезнувших осколков, чтобы лимит считал только активные части.
	for index = #activeGlassQueue, 1, -1 do
		local shard = activeGlassQueue[index]
		if not shard or not shard.Parent then
			table.remove(activeGlassQueue, index)
		end
	end

	table.insert(activeGlassQueue, item)
	while #activeGlassQueue > MAX_GLASS_SHARDS do
		local oldest = table.remove(activeGlassQueue, 1)
		if oldest and oldest.Parent then
			oldest:Destroy()
		end
	end
end


local function normalizeProtectedText(value: string): string
	-- Luau string.lower не всегда меняет регистр кириллицы, поэтому обрабатываем UTF-8 вручную.
	local result = {}
	local index = 1
	while index <= #value do
		local currentByte = string.byte(value, index) or 0
		local nextByte = string.byte(value, index + 1) or 0
		if currentByte == 208 and nextByte >= 144 and nextByte <= 159 then
			table.insert(result, string.char(208, nextByte + 32))
			index += 2
		elseif currentByte == 208 and nextByte >= 160 and nextByte <= 175 then
			table.insert(result, string.char(209, nextByte - 32))
			index += 2
		elseif currentByte == 208 and nextByte >= 128 and nextByte <= 143 then
			table.insert(result, string.char(209, nextByte + 16))
			index += 2
		elseif currentByte >= 65 and currentByte <= 90 then
			table.insert(result, string.char(currentByte + 32))
			index += 1
		else
			table.insert(result, string.char(currentByte))
			index += 1
		end
	end
	return table.concat(result)
end

local function hasProtectedBasaltName(value: string): boolean
	local normalized = normalizeProtectedText(string.lower(value))
	return string.find(normalized, "basalt", 1, true) ~= nil
		or string.find(normalized, "базальт", 1, true) ~= nil
end

local function isPlayerCharacterPart(inst: Instance): boolean
	local current: Instance? = inst
	while current do
		if current:IsA("Model") and Players:GetPlayerFromCharacter(current) ~= nil then
			return true
		end
		current = current.Parent
	end
	return false
end

local function isNpcPart(inst: Instance): boolean
	local current: Instance? = inst
	while current do
		if current:GetAttribute("Npc") or current:GetAttribute("NpcSpawnPosition") then
			return true
		end
		current = current.Parent
	end
	return false
end

local function isProtectedWorldObject(inst: BasePart, allowFloorBreak: boolean?): boolean
	if inst:IsA("SpawnLocation") or inst:IsA("Terrain") then
		return true
	end
	local partName = string.lower(inst.Name)
	local parentName = inst.Parent and string.lower(inst.Parent.Name) or ""
	local fullName = string.lower(inst:GetFullName())
	if (inst.Name == "Baseplate" and not allowFloorBreak)
		or inst.Material == Enum.Material.Basalt
		or hasProtectedBasaltName(partName)
		or hasProtectedBasaltName(parentName)
		or hasProtectedBasaltName(fullName) then
		return true
	end
	-- Большая плоскость защищается только как базовый пол, а не как потолок.
	if not allowFloorBreak and inst.Size.X > 60 and inst.Size.Z > 60 and inst.Size.Y <= 4
		and inst.Position.Y - inst.Size.Y * 0.5 <= 2 then
		return true
	end
	if inst:GetAttribute("Indestructible") or inst:FindFirstAncestor("EscapeVan") or inst:FindFirstAncestor("MenuPreviewMap") then
		return true
	end
	if inst.Name == "PlankPreviewGhost" or inst.Name == "Debris" or inst.Name == "VoxelDebris" or inst.Name == "VoxelScrap" or inst.Name == "GlassShard" or inst.Name == "RPGRocket" or inst.Name == "BombEntity" then
		return true
	end
	if isPlayerCharacterPart(inst) then
		return true
	end
	return false
end

local function applyPhysicalProperties(part: BasePart)
	part.CustomPhysicalProperties = MATERIAL_PHYSICS[part.Material] or PhysicalProperties.new(1.6, 0.75, 0.06, 1.0, 0.5)
end

local barrelExplodedHandler = nil

function VoxelDestruction.setBarrelExplodedHandler(handler)
	barrelExplodedHandler = type(handler) == "function" and handler or nil
end

local function isBarrelName(value: string): boolean
	local normalized = normalizeProtectedText(string.lower(value))
	return string.find(normalized, "barrel", 1, true) ~= nil
		or string.find(normalized, "бочк", 1, true) ~= nil
end

local function getBarrelModel(part: BasePart): Model?
	local current = part.Parent
	while current do
		if current:IsA("Model") and isBarrelName(current.Name) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function isBarrelPart(part: BasePart): boolean
	if part:GetAttribute("ExplosiveBarrel") or isBarrelName(part.Name) then
		return true
	end
	local current = part.Parent
	while current do
		if isBarrelName(current.Name) then
			return true
		end
		current = current.Parent
	end
	return false
end

local function getBarrelRootPart(part: BasePart): BasePart
	local model = getBarrelModel(part)
	if not model then
		return part
	end
	local primary = model.PrimaryPart
	if primary and primary:IsA("BasePart") then
		return primary
	end
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			return descendant
		end
	end
	return part
end

local function bindExplosiveBarrel(part: BasePart)
	if not isBarrelPart(part) then
		return
	end
	local rootPart = getBarrelRootPart(part)
	if rootPart ~= part then
		return
	end
	local model = getBarrelModel(part)
	local root = model or part
	if root:GetAttribute("BarrelBound") then
		return
	end
	root:SetAttribute("BarrelBound", true)
	part:SetAttribute("BarrelBound", true)

	local detonated = false
	local function boom(sourcePart)
		if detonated or not part.Parent or isProtectedWorldObject(part) then
			return
		end
		detonated = true
		local pos = part.Position
		if type(barrelExplodedHandler) == "function" then
			local success = pcall(barrelExplodedHandler, part, pos, sourcePart)
			if success then
				return
			end
		end
		if part.Parent then
			part:Destroy()
		end
		local broken = VoxelDestruction.Destroy(pos, 8.5, 80, true)
		if broken > 0 and _G.AddDamageScore then
			_G.AddDamageScore(broken * 110)
		end
	end

	part.Touched:Connect(function(other)
		if not other or not other.CanCollide then
			return
		end
		if part.AssemblyLinearVelocity.Magnitude > 18 or other.AssemblyLinearVelocity.Magnitude > 22 then
			boom(other)
		end
	end)
end

local function autoTagWorldPart(inst: Instance)
	if not inst:IsA("BasePart") then return end
	if isProtectedWorldObject(inst) then return end
	CollectionService:AddTag(inst, DESTRUCTIBLE_TAG)
	applyPhysicalProperties(inst)
	bindExplosiveBarrel(inst)
end

for _, desc in ipairs(Workspace:GetDescendants()) do
	autoTagWorldPart(desc)
end
Workspace.DescendantAdded:Connect(autoTagWorldPart)

pcall(function()
	PhysicsService:RegisterCollisionGroup(DUST_GROUP)
	PhysicsService:RegisterCollisionGroup(STRUCTURE_GROUP)
	PhysicsService:RegisterCollisionGroup(PLAYER_GROUP)
end)

PhysicsService:CollisionGroupSetCollidable(DUST_GROUP, DUST_GROUP, true)
PhysicsService:CollisionGroupSetCollidable(DUST_GROUP, PLAYER_GROUP, false)
PhysicsService:CollisionGroupSetCollidable(DUST_GROUP, STRUCTURE_GROUP, true)
PhysicsService:CollisionGroupSetCollidable(DUST_GROUP, "Default", true)

PhysicsService:CollisionGroupSetCollidable(STRUCTURE_GROUP, STRUCTURE_GROUP, true)
PhysicsService:CollisionGroupSetCollidable(STRUCTURE_GROUP, PLAYER_GROUP, true)
PhysicsService:CollisionGroupSetCollidable(STRUCTURE_GROUP, "Default", true)

local function setupPlayerCollision(char: Model)
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CollisionGroup = PLAYER_GROUP
		end
	end
	char.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") then
			d.CollisionGroup = PLAYER_GROUP
		end
	end)
end

Players.PlayerAdded:Connect(function(plr)
	if plr.Character then
		setupPlayerCollision(plr.Character)
	end
	plr.CharacterAdded:Connect(setupPlayerCollision)
end)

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
		if sound.Parent and sound.IsLoaded then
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


local function spawnImpactFX(position: Vector3, color: Color3, scale: number, isExplosion: boolean, isGlass: boolean)
	local att = Instance.new("Attachment")
	att.WorldPosition = position
	att.Parent = Workspace.Terrain

	if not isGlass then
		local dust = Instance.new("ParticleEmitter")
		dust.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, color:Lerp(Color3.fromRGB(205, 200, 195), 0.35)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(115, 110, 105)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(55, 52, 50)),
		})
		dust.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55 * scale),
			NumberSequenceKeypoint.new(0.45, 1.6 * scale),
			NumberSequenceKeypoint.new(1, 2.8 * scale),
		})
		dust.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(0.7, 0.65),
			NumberSequenceKeypoint.new(1, 1),
		})
		dust.Lifetime = NumberRange.new(0.45, 0.9)
		dust.Speed = NumberRange.new(3.5 * scale, 10 * scale)
		dust.SpreadAngle = Vector2.new(105, 105)
		dust.Drag = 3.2
		dust.RotSpeed = NumberRange.new(-90, 90)
		dust.Acceleration = Vector3.new(0, -6, 0)
		dust.Enabled = false
		dust.Parent = att
		dust:Emit(math.max(4, math.min(14, math.floor(8 * scale))))
	end

	if isExplosion then
		local fire = Instance.new("ParticleEmitter")
		fire.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 245, 180)),
			ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 130, 25)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(180, 30, 10)),
		})
		fire.LightEmission = 1
		fire.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.4 * scale),
			NumberSequenceKeypoint.new(0.5, 3.2 * scale),
			NumberSequenceKeypoint.new(1, 0.8 * scale),
		})
		fire.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
		fire.Lifetime = NumberRange.new(0.2, 0.36)
		fire.Speed = NumberRange.new(12 * scale, 22 * scale)
		fire.SpreadAngle = Vector2.new(180, 180)
		fire.Enabled = false
		fire.Parent = att
		fire:Emit(14)
	end

	local snd = Instance.new("Sound")
	snd.SoundId = isExplosion and "rbxassetid://5801257793" or "rbxassetid://421058925"
	snd.Volume = math.max(0.3, math.min(0.85, 0.45 * scale))
	snd.PlaybackSpeed = isGlass and (1.42 + math.random() * 0.2) or (0.88 + math.random() * 0.22)
	snd.RollOffMaxDistance = isExplosion and 160 or 85
	snd.Parent = att
	playSoundWhenLoaded(snd)

	Debris:AddItem(att, 1.5)
end

local function copyProps(src: BasePart, dst: BasePart, scorch: boolean)
	if scorch then
		dst.Color = src.Color:Lerp(Color3.fromRGB(28, 25, 22), 0.35)
	else
		dst.Color = src.Color
	end
	dst.Material = src.Material
	dst.MaterialVariant = src.MaterialVariant
	dst.Transparency = src.Transparency
	dst.Reflectance = src.Reflectance
	dst.CastShadow = false
	applyPhysicalProperties(dst)
end

local CARDINAL_DIRS = {
	Vector3.new(0, 1, 0),
	Vector3.new(0, -1, 0),
	Vector3.new(1, 0, 0),
	Vector3.new(-1, 0, 0),
	Vector3.new(0, 0, 1),
	Vector3.new(0, 0, -1),
}

local function findOpenAirDirection(hitPos: Vector3): Vector3
	local bestPlayerDir: Vector3? = nil
	local bestDist = 80
	for _, plr in ipairs(Players:GetPlayers()) do
		local char = plr.Character
		local head = char and char:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			local diff = head.Position - hitPos
			local d = diff.Magnitude
			if d > 0.2 and d < bestDist then
				bestDist = d
				bestPlayerDir = diff.Unit
			end
		end
	end

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	local ignoreList: { Instance } = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then table.insert(ignoreList, plr.Character) end
	end
	rayParams.FilterDescendantsInstances = ignoreList

	local chosenDir = bestPlayerDir or Vector3.yAxis
	local bestScore = -999

	for _, dir in ipairs(CARDINAL_DIRS) do
		local blocked = Workspace:Raycast(hitPos + dir * 0.2, dir * 2.2, rayParams)
		local freeScore = blocked and -10 or 5
		if bestPlayerDir then
			freeScore += dir:Dot(bestPlayerDir) * 4
		end
		if freeScore > bestScore then
			bestScore = freeScore
			chosenDir = dir
		end
	end

	return chosenDir.Unit
end
-- Серверный модуль: прозрачные материалы тоже считаются стеклом.
local function isGlassPart(part: BasePart): boolean
	return part.Material == Enum.Material.Glass or part.Transparency > 0.2
end

local function spawnTriangleGlassShardsInHole(glassPart: BasePart, hitPos: Vector3, holeRadius: number, surfaceNormal: Vector3?, explosionMultiplier: number?, shardBudget: number?, velocityScale: number?)
	local outNormal = (surfaceNormal and surfaceNormal.Magnitude > 0.1) and surfaceNormal.Unit or findOpenAirDirection(hitPos)
	local size = glassPart.Size
	local exactThickness = math.max(0.05, math.min(size.X, size.Y, size.Z))
	local glassAnchor = glassPart:GetClosestPointOnSurface(hitPos)
	-- Общий бюджет одного Destroy распределяется между всеми задетыми вокселями стекла.
	local count = shardBudget or math.random(GLASS_SHARDS_MIN_PER_HIT, GLASS_SHARDS_MAX_PER_HIT)
	count = math.clamp(count, 0, MAX_GLASS_SHARDS)
	local maxShardSpan = math.max(0.05, math.min(0.8, exactThickness * 1.5))
	local minShardSpan = math.min(maxShardSpan, math.max(0.05, exactThickness * 0.5))

	for _ = 1, count do
		local tri = Instance.new("WedgePart")
		tri.Name = "GlassShard"
		tri:SetAttribute("IsDebrisShard", true)

		local triA = minShardSpan + math.random() * (maxShardSpan - minShardSpan)
		local triB = minShardSpan + math.random() * (maxShardSpan - minShardSpan)
		tri.Size = Vector3.new(exactThickness, triA, triB)

		local rndOffset = Vector3.new(
			(math.random() - 0.5) * math.min(size.X, holeRadius * 0.8),
			(math.random() - 0.5) * math.min(size.Y, holeRadius * 0.8),
			(math.random() - 0.5) * math.min(size.Z, holeRadius * 0.8)
		)
		local sideSign = (math.random() > 0.5) and 1 or -1
		tri.CFrame = CFrame.new(glassAnchor + outNormal * (exactThickness * 0.5 + 0.28) * sideSign + rndOffset) * CFrame.Angles(math.random() * 6.28, math.random() * 6.28, math.random() * 6.28)
		tri.Color = glassPart.Color
		tri.Material = Enum.Material.Glass
		tri.Transparency = glassPart.Transparency
		tri.Reflectance = 0.38
		tri.CanCollide = true
		tri.CanTouch = false
		tri.CastShadow = false
		tri.CanQuery = false
		tri.CollisionGroup = DUST_GROUP
		applyPhysicalProperties(tri)
		tri.Parent = Workspace
		registerGlassShard(tri)

		local scatter = Vector3.new((math.random() - 0.5) * 0.65, 0.2 + math.random() * 0.6, (math.random() - 0.5) * 0.65)
		local launch = (outNormal * sideSign * 0.8 + scatter).Unit
		local speed = (explosionMultiplier and math.random(28, 46) or math.random(18, 30))
		tri.AssemblyLinearVelocity = (launch * speed + Vector3.new(0, math.random(8, 18), 0)) * (velocityScale or 1)
		tri.AssemblyAngularVelocity = Vector3.new(math.random(-16, 16), math.random(-16, 16), math.random(-16, 16))

		scheduleDebrisLifecycle(tri)
	end
	return count
end

local function spawnClumpedVoxelScraps(srcPart: BasePart, hitPos: Vector3, radius: number, force: number, isExplosion: boolean, surfaceNormal: Vector3?, budgetCount: number?, glassShardBudget: number?, velocityScale: number?)
	if isGlassPart(srcPart) then
		return spawnTriangleGlassShardsInHole(srcPart, hitPos, radius, surfaceNormal, isExplosion and EXPLOSION_IMPULSE_MULTIPLIER or nil, glassShardBudget, velocityScale)
	end

	local maxAllowed = budgetCount or (isExplosion and 12 or 5)
	if maxAllowed <= 0 then return end

	local s = srcPart.Size
	local outNormal = (surfaceNormal and surfaceNormal.Magnitude > 0.1) and surfaceNormal.Unit or findOpenAirDirection(hitPos)
	local minAxis = math.min(s.X, s.Y, s.Z)
	local safeSpawnOrigin = srcPart:GetClosestPointOnSurface(hitPos) + outNormal * (minAxis * 0.5 + 0.55)

	local count = maxAllowed

	local maxSpan = math.max(0.05, math.min(1.3, minAxis * 1.5, radius * 0.65))
	local minSpan = math.min(maxSpan, math.max(0.05, minAxis * 0.9))

	local function randomSpan(): number
		return minSpan + math.random() * (maxSpan - minSpan)
	end

	for i = 1, count do
		local p = Instance.new("Part")
		p.Name = "VoxelScrap"
		p.Shape = Enum.PartType.Block
		p.Size = Vector3.new(randomSpan(), randomSpan(), randomSpan())

		local spread = isExplosion and 1.1 or 0.55
		local offset = Vector3.new((math.random() - 0.5) * spread, (math.random() - 0.5) * spread, (math.random() - 0.5) * spread)
		p.CFrame = (srcPart.CFrame.Rotation + safeSpawnOrigin + offset) * CFrame.Angles(math.random() * 0.5, math.random() * 0.5, math.random() * 0.5)
		p.CollisionGroup = DUST_GROUP
		p.CanCollide = true
		p.CanTouch = false
		p.CanQuery = false
		copyProps(srcPart, p, isExplosion and (i % 2 == 0))
		p.Parent = Workspace
		registerAndTrim(activeScrapsQueue, p, MAX_ACTIVE_CHUNKS)

		local densityFactor = math.max(0.45, math.min(1.3, 1.8 / p:GetMass()))
		local yBoost = (outNormal.Y < -0.5) and -0.4 or (0.35 + math.random() * 0.45)
		local randomCone = Vector3.new((math.random() - 0.5) * 0.9, yBoost, (math.random() - 0.5) * 0.9)
		local launchVec = (outNormal * 1.45 + randomCone).Unit
		local baseSpeed = isExplosion and math.random(30, 50) or math.random(20, 34)
		local speed = baseSpeed * densityFactor
		p.AssemblyLinearVelocity = (launchVec * speed + Vector3.new(0, math.random(10, 22), 0)) * (velocityScale or 1)
		p.AssemblyAngularVelocity = Vector3.new(math.random(-18, 18), math.random(-18, 18), math.random(-18, 18))

		scheduleDebrisLifecycle(p)
	end
	return count
end

local function getCutBounds(part: BasePart, localCenter: Vector3, radius: number)
	local half = part.Size * 0.5
	local originalMin = -half
	local originalMax = half
	local cutMin = Vector3.new(
		math.max(originalMin.X, localCenter.X - radius),
		math.max(originalMin.Y, localCenter.Y - radius),
		math.max(originalMin.Z, localCenter.Z - radius)
	)
	local cutMax = Vector3.new(
		math.min(originalMax.X, localCenter.X + radius),
		math.min(originalMax.Y, localCenter.Y + radius),
		math.min(originalMax.Z, localCenter.Z + radius)
	)
	if cutMin.X >= cutMax.X or cutMin.Y >= cutMax.Y or cutMin.Z >= cutMax.Z then
		return nil
	end
	return cutMin, cutMax
end


local function getEffectiveRadius(part: BasePart, radius: number, isExplosion: boolean): number
	if isGlassPart(part) then
		return math.clamp(radius, 2.5, 3)
	end
	return isExplosion and (radius * 0.92) or (radius * 0.78)
end


local function estimateDestroyedVolume(part: BasePart, hitPos: Vector3, radius: number, isExplosion: boolean): number
	local effectiveRadius = getEffectiveRadius(part, radius, isExplosion)
	local localHit = part.CFrame:PointToObjectSpace(hitPos)
	local cutMin, cutMax = getCutBounds(part, localHit, effectiveRadius)
	if not cutMin or not cutMax then
		return 0
	end

	local bounds = cutMax - cutMin
	local boundsVolume = bounds.X * bounds.Y * bounds.Z
	local sphereVolume = (4 / 3) * math.pi * effectiveRadius ^ 3
	local partVolume = part.Size.X * part.Size.Y * part.Size.Z
	return math.min(boundsVolume, sphereVolume, partVolume)
end


local function estimateDebrisCount(part: BasePart, hitPos: Vector3, radius: number, isExplosion: boolean, maximum: number): number
	local volume = estimateDestroyedVolume(part, hitPos, radius, isExplosion)
	if volume <= 0 then
		return 0
	end
	return math.min(maximum, math.max(2, math.ceil(volume * 0.22)))
end


-- earliest-алгоритм: оставшиеся блоки создаются крупными прямоугольниками.
local function createRemainingBox(template: BasePart, minimum: Vector3, maximum: Vector3, minimumSize: number?)
	local size = maximum - minimum
	local threshold = minimumSize or MIN_REMAINING_SIZE
	if size.X < threshold or size.Y < threshold or size.Z < threshold then
		return nil
	end

	local clone = Instance.new("Part")
	clone.Name = template.Name
	clone.Shape = Enum.PartType.Block
	clone.Size = size
	clone.CFrame = template.CFrame * CFrame.new((minimum + maximum) * 0.5)
	copyProps(template, clone, false)
	clone.Anchored = template.Anchored
	clone.CanCollide = template.CanCollide
	clone.CanQuery = template.CanQuery
	clone.CanTouch = template.CanTouch
	clone.CollisionGroup = template.CollisionGroup
	CollectionService:AddTag(clone, DESTRUCTIBLE_TAG)
	clone.Parent = template.Parent
	return clone
end


-- Вычитает локальный объём: крупные внешние блоки сохраняются, а край пробоины делится на ступени.
local function carveOriginalBlock(part: BasePart, cutMin: Vector3, cutMax: Vector3, hitPos: Vector3, radius: number)
	local half = part.Size * 0.5
	local originalMin = -half
	local originalMax = half
	local boxes = {
		{ Vector3.new(originalMin.X, originalMin.Y, originalMin.Z), Vector3.new(cutMin.X, originalMax.Y, originalMax.Z) },
		{ Vector3.new(cutMax.X, originalMin.Y, originalMin.Z), Vector3.new(originalMax.X, originalMax.Y, originalMax.Z) },
		{ Vector3.new(cutMin.X, originalMin.Y, originalMin.Z), Vector3.new(cutMax.X, cutMin.Y, originalMax.Z) },
		{ Vector3.new(cutMin.X, cutMax.Y, originalMin.Z), Vector3.new(cutMax.X, originalMax.Y, originalMax.Z) },
		{ Vector3.new(cutMin.X, cutMin.Y, originalMin.Z), Vector3.new(cutMax.X, cutMax.Y, cutMin.Z) },
		{ Vector3.new(cutMin.X, cutMin.Y, cutMax.Z), Vector3.new(cutMax.X, cutMax.Y, originalMax.Z) },
	}
	for _, box in ipairs(boxes) do
		createRemainingBox(part, box[1], box[2])
	end

	-- Внутри выреза оставляем только клетки вне случайного радиуса; размер клетки не меньше исходного вокселя.
	local cutSize = cutMax - cutMin
	local divX = math.clamp(math.ceil(cutSize.X / VOXEL_SIZE), 1, 4)
	local divY = math.clamp(math.ceil(cutSize.Y / VOXEL_SIZE), 1, 4)
	local divZ = math.clamp(math.ceil(cutSize.Z / VOXEL_SIZE), 1, 4)
	local cellSize = Vector3.new(cutSize.X / divX, cutSize.Y / divY, cutSize.Z / divZ)
	for ix = 0, divX - 1 do
		for iy = 0, divY - 1 do
			for iz = 0, divZ - 1 do
				local minimum = cutMin + Vector3.new(ix * cellSize.X, iy * cellSize.Y, iz * cellSize.Z)
				local maximum = Vector3.new(
					math.min(cutMax.X, minimum.X + cellSize.X),
					math.min(cutMax.Y, minimum.Y + cellSize.Y),
					math.min(cutMax.Z, minimum.Z + cellSize.Z)
				)
				local center = (minimum + maximum) * 0.5
				local worldCenter = (part.CFrame * CFrame.new(center)).Position
				local distance = (worldCenter - hitPos).Magnitude
				local jitter = 0.65 + math.random() * 0.70
				local broken = distance <= radius * jitter
				if not broken then
					createRemainingBox(part, minimum, maximum, 0.01)
				end
			end
		end
	end
	part:Destroy()
end


local function spawnCarvedDebris(part: BasePart, hitPos: Vector3, radius: number, force: number, isExplosion: boolean, surfaceNormal: Vector3?, scrapBudget: number?, glassShardBudget: number?, velocityScale: number?): number
	if isGlassPart(part) then
		return spawnTriangleGlassShardsInHole(
			part,
			hitPos,
			radius,
			surfaceNormal,
			isExplosion and EXPLOSION_IMPULSE_MULTIPLIER or nil,
			glassShardBudget,
			velocityScale
		) or 0
	end
	return spawnClumpedVoxelScraps(part, hitPos, radius, force, isExplosion, surfaceNormal, scrapBudget, glassShardBudget, velocityScale) or 0
end


-- Для небольших и не прямоугольных деталей используется исходная сетка не более 4×4×4.
local function shatterOriginalGrid(part: BasePart, hitPos: Vector3, radius: number, force: number, isExplosion: boolean, surfaceNormal: Vector3?, scrapBudget: number?, glassShardBudget: number?, velocityScale: number?): number
	local partSize = part.Size
	local partCFrame = part.CFrame
	local divX = math.clamp(math.ceil(partSize.X / VOXEL_SIZE), 1, 4)
	local divY = math.clamp(math.ceil(partSize.Y / VOXEL_SIZE), 1, 4)
	local divZ = math.clamp(math.ceil(partSize.Z / VOXEL_SIZE), 1, 4)
	local cellSize = Vector3.new(partSize.X / divX, partSize.Y / divY, partSize.Z / divZ)
	local startOffset = Vector3.new(
		-partSize.X * 0.5 + cellSize.X * 0.5,
		-partSize.Y * 0.5 + cellSize.Y * 0.5,
		-partSize.Z * 0.5 + cellSize.Z * 0.5
	)

	local destroyedCells = {}
	local survivingCells = {}
	for x = 0, divX - 1 do
		for y = 0, divY - 1 do
			for z = 0, divZ - 1 do
				local localPosition = startOffset + Vector3.new(x * cellSize.X, y * cellSize.Y, z * cellSize.Z)
				local worldPosition = (partCFrame * CFrame.new(localPosition)).Position
				local distance = (worldPosition - hitPos).Magnitude
				local jitter = 0.65 + math.random() * 0.70
				if distance <= radius * jitter then
					table.insert(destroyedCells, localPosition)
				else
					table.insert(survivingCells, localPosition)
				end
			end
		end
	end

	if #destroyedCells == 0 then
		return 0
	end

	local spawned = spawnCarvedDebris(part, hitPos, radius, force, isExplosion, surfaceNormal, scrapBudget, glassShardBudget, velocityScale)
	for _, localPosition in ipairs(survivingCells) do
		createRemainingBox(part, localPosition - cellSize * 0.5, localPosition + cellSize * 0.5, 0.01)
	end
	part:Destroy()
	return spawned
end


local function carveOriginalPart(part: BasePart, hitPos: Vector3, radius: number, force: number, isExplosion: boolean, surfaceNormal: Vector3?, scrapBudget: number?, glassShardBudget: number?, velocityScale: number?): number
	local localHit = part.CFrame:PointToObjectSpace(hitPos)
	local cutMin, cutMax = getCutBounds(part, localHit, radius)
	if not cutMin or not cutMax then
		return 0
	end

	local spawned = spawnCarvedDebris(part, hitPos, radius, force, isExplosion, surfaceNormal, scrapBudget, glassShardBudget, velocityScale)
	carveOriginalBlock(part, cutMin, cutMax, hitPos, radius)
	return spawned
end


local function fracturePartRealistic(part: BasePart, hitPos: Vector3, radius: number, force: number, isExplosion: boolean, surfaceNormal: Vector3?, scrapBudget: number?, glassShardBudget: number?, allowFloorBreak: boolean?, velocityScale: number?): number
	if isProtectedWorldObject(part, allowFloorBreak) or not part.Parent then
		return 0
	end

	local effectiveRadius = getEffectiveRadius(part, radius, isExplosion)
	if part:IsA("Part") and part.Shape == Enum.PartType.Block then
		return carveOriginalPart(part, hitPos, effectiveRadius, force, isExplosion, surfaceNormal, scrapBudget, glassShardBudget, velocityScale)
	end
	return shatterOriginalGrid(part, hitPos, effectiveRadius, force, isExplosion, surfaceNormal, scrapBudget, glassShardBudget, velocityScale)
end


local function isDebrisPart(part: BasePart): boolean
	if part.CollisionGroup == DUST_GROUP or part:GetAttribute("IsDebrisShard") then
		return true
	end
	local partName = string.lower(part.Name)
	return partName == "glassshard" or partName == "voxelscrap" or partName == "voxeldebris" or partName == "debris"
end


local function hasGroundName(value: string): boolean
	local normalized = normalizeProtectedText(string.lower(value))
	if normalized == "floor" or normalized == "ground" or normalized == "пол" or normalized == "земля" then
		return true
	end
	-- CamelCase имена вроде MapFloor не путаем с background.
	if string.find(value, "Floor", 1, true)
		or string.find(value, "Ground", 1, true)
		or string.find(value, "Пол", 1, true)
		or string.find(value, "Земл", 1, true) then
		return true
	end
	for _, token in ipairs({ "floor", "ground", "пол", "земля" }) do
		if string.find(normalized, "_" .. token, 1, true)
			or string.find(normalized, token .. "_", 1, true)
			or string.find(normalized, "-" .. token, 1, true)
			or string.find(normalized, token .. "-", 1, true) then
			return true
		end
	end
	return false
end


local function isGroundSupport(part: BasePart): boolean
	if isPlayerCharacterPart(part) or isNpcPart(part) or isDebrisPart(part) then
		return false
	end
	if part:IsA("SpawnLocation") or part.Name == "Baseplate" or part.Material == Enum.Material.Basalt then
		return true
	end
	if hasProtectedBasaltName(part.Name) or hasGroundName(part.Name) then
		return true
	end
	local parent = part.Parent
	if parent and (hasProtectedBasaltName(parent.Name) or hasGroundName(parent.Name)) then
		return true
	end

	-- Большая плоскость у нулевого уровня считается базовым полом карты.
	local bottom = part.Position.Y - part.Size.Y * 0.5
	return part.Anchored
		and part.Size.X > 60
		and part.Size.Z > 60
		and part.Size.Y <= 4
		and bottom <= 2
end


local function isStructuralNode(part: BasePart): boolean
	return part.Anchored
		and part.CanCollide
		and not part.Massless
		and not isPlayerCharacterPart(part)
		and not isNpcPart(part)
		and not isDebrisPart(part)
end


local function playHeavyFallingImpact(position: Vector3)
	local anchor = Instance.new("Attachment")
	anchor.Name = "FallingImpactAnchor"
	anchor.Parent = Workspace
	anchor.WorldPosition = position

	local sound = Instance.new("Sound")
	sound.Name = "FallingImpactSound"
	sound.SoundId = "rbxassetid://5801257793"
	sound.Volume = 0.85
	sound.PlaybackSpeed = 0.65
	sound.RollOffMaxDistance = 120
	sound.Parent = anchor
	playSoundWhenLoaded(sound)
	Debris:AddItem(anchor, 3)
end


-- При быстром ударе о землю от падающей группы откалываются обломки, а тяжёлый кусок пробивает перекрытие.
local function bindFallingBreak(part: BasePart, fallState)
	if part:GetAttribute("FallingBreakBound") then
		return
	end
	part:SetAttribute("FallingBreakBound", true)

	part.Touched:Connect(function(other)
		if fallState.Broken or not part.Parent or not other then
			return
		end
		local isTerrain = other:IsA("Terrain")
		if not isTerrain and not other:IsA("BasePart") then
			return
		end
		if not isTerrain then
			if not other.CanCollide
				or isPlayerCharacterPart(other)
				or isNpcPart(other)
				or isDebrisPart(other) then
				return
			end
			if not other.Anchored and not isGroundSupport(other) then
				return
			end
		end

		local velocity = part.AssemblyLinearVelocity
		if velocity.Magnitude < 12 then
			return
		end
		fallState.Broken = true
		local contactPosition = part.Position
		local surfaceNormal = Vector3.yAxis
		if not isTerrain then
			contactPosition = other:GetClosestPointOnSurface(part.Position)
			surfaceNormal = other.CFrame.UpVector
		else
			contactPosition = part.Position - Vector3.new(0, part.Size.Y * 0.5, 0)
		end

		spawnClumpedVoxelScraps(
			part,
			contactPosition,
			2.4,
			math.max(18, velocity.Magnitude * 0.55),
			false,
			surfaceNormal,
			5,
			5
		)
		playHeavyFallingImpact(contactPosition)

		-- Terrain и защищённые опоры не разрушаются; обычный этаж пробивается на скорости выше 18.
		if velocity.Magnitude > 18 and not isTerrain and not isProtectedWorldObject(other, true) then
			local fallRadius = math.clamp(math.max(part.Size.X, part.Size.Y, part.Size.Z) * 0.8, 3, 7)
			VoxelDestruction.Destroy(
				contactPosition,
				fallRadius,
				math.max(35, velocity.Magnitude * 1.6),
				false,
				surfaceNormal,
				true
			)
		end
		task.defer(function()
			if part.Parent then
				part:Destroy()
			end
		end)
	end)
end


local function performCollapseAround(center: Vector3, scanRadius: number)
	local boxSize = Vector3.new(scanRadius * 2, scanRadius * 2.5, scanRadius * 2)
	local nearby = Workspace:GetPartBoundsInBox(CFrame.new(center), boxSize)
	local nodes: { BasePart } = {}
	local nodeSet: { [BasePart]: boolean } = {}
	local releaseCandidate: { [BasePart]: boolean } = {}
	local contacts: { [BasePart]: { BasePart } } = {}
	local contactSet: { [BasePart]: { [BasePart]: boolean } } = {}
	local grounded: { [BasePart]: boolean } = {}

	local function addNode(part: BasePart)
		if nodeSet[part] or not isStructuralNode(part) then
			return
		end
		nodeSet[part] = true
		table.insert(nodes, part)
		releaseCandidate[part] = not isProtectedWorldObject(part)
		if isGroundSupport(part) then
			grounded[part] = true
		end
		contacts[part] = {}
		contactSet[part] = {}
	end

	for _, part in ipairs(nearby) do
		if part:IsA("BasePart") then
			addNode(part)
		end
	end
	if #nodes == 0 then
		return
	end

	local function addContact(from: BasePart, to: BasePart)
		if from == to or not nodeSet[from] or not nodeSet[to] then
			return
		end
		if not contactSet[from][to] then
			contactSet[from][to] = true
			table.insert(contacts[from], to)
		end
		if not contactSet[to][from] then
			contactSet[to][from] = true
			table.insert(contacts[to], from)
		end
	end

	local function registerHit(from: BasePart, other: Instance)
		if not other:IsA("BasePart") or other == from then
			return
		end
		local otherPart = other :: BasePart
		if isGroundSupport(otherPart) then
			grounded[from] = true
		end
		if not otherPart.CanCollide then
			return
		end
		if isStructuralNode(otherPart) then
			addNode(otherPart)
			if nodeSet[otherPart] then
				addContact(from, otherPart)
			end
		end
	end

	-- Небольшой допуск 0.2 studs для надёжного обнаружения касания.
	local probe = Instance.new("Part")
	probe.Name = "StructuralSupportProbe"
	probe:SetAttribute("Indestructible", true)
	probe.Anchored = true
	probe.CanCollide = false
	probe.CanTouch = false
	probe.CanQuery = true
	probe.Transparency = 1
	probe.Parent = Workspace

	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude

	-- BFS раскрытия графа: новые касающиеся anchored-части добавляются в очередь.
	local discoveryIndex = 1
	while discoveryIndex <= #nodes do
		local node = nodes[discoveryIndex]
		discoveryIndex += 1
		probe.Size = node.Size + Vector3.new(0.2, 0.2, 0.2)
		probe.CFrame = node.CFrame
		overlapParams.FilterDescendantsInstances = { node, probe }
		for _, other in ipairs(Workspace:GetPartsInPart(probe, overlapParams)) do
			registerHit(node, other)
		end

		-- Terrain не возвращается GetPartsInPart, поэтому проверяем короткий контакт вниз.
		rayParams.FilterDescendantsInstances = { node, probe }
		local origin = node.Position - Vector3.new(0, node.Size.Y * 0.5 + 0.05, 0)
		local hit = Workspace:Raycast(origin, Vector3.new(0, -0.3, 0), rayParams)
		if hit then
			if hit.Instance:IsA("Terrain") then
				grounded[node] = true
			else
				registerHit(node, hit.Instance)
			end
		end
	end
	probe:Destroy()

	-- Если хотя бы одна деталь компоненты касается земли, вся компонента опирается на неё.
	local groundedQueue: { BasePart } = {}
	for _, node in ipairs(nodes) do
		if grounded[node] then
			table.insert(groundedQueue, node)
		end
	end
	local groundedHead = 1
	while groundedHead <= #groundedQueue do
		local current = groundedQueue[groundedHead]
		groundedHead += 1
		for _, neighbor in ipairs(contacts[current] or {}) do
			if not grounded[neighbor] then
				grounded[neighbor] = true
				table.insert(groundedQueue, neighbor)
			end
		end
	end

	-- Отделяем каждую неподдержанную компоненту и освобождаем её целиком.
	local visited: { [BasePart]: boolean } = {}
	for _, node in ipairs(nodes) do
		if releaseCandidate[node] and node.Anchored and not grounded[node] and not visited[node] then
			local group: { BasePart } = {}
			local groupSet: { [BasePart]: boolean } = {}
			local groupQueue: { BasePart } = { node }
			visited[node] = true
			local groupHead = 1
			while groupHead <= #groupQueue do
				local current = groupQueue[groupHead]
				groupHead += 1
				table.insert(group, current)
				groupSet[current] = true
				for _, neighbor in ipairs(contacts[current] or {}) do
					if releaseCandidate[neighbor]
						and neighbor.Anchored
						and not grounded[neighbor]
						and not visited[neighbor] then
						visited[neighbor] = true
						table.insert(groupQueue, neighbor)
					end
				end
			end

			-- Внутренние welds сохраняем, внешние anchored-связи удаляем.
			for _, part in ipairs(group) do
				for _, joint in ipairs(part:GetJoints()) do
					local other = joint.Part0 == part and joint.Part1 or joint.Part0
					if not other or not groupSet[other] then
						joint:Destroy()
					end
				end
			end

			local fallState = { Broken = false }
			for _, part in ipairs(group) do
				if part.Parent then
					part.Anchored = false
					part.CanCollide = true
					part.CanTouch = true
					part.CollisionGroup = STRUCTURE_GROUP
					bindFallingBreak(part, fallState)
					if part == group[1] then
						-- Один импульс на сборку, чтобы сваренные части не ускорялись многократно.
						part:ApplyImpulse(Vector3.new(0, -math.max(2, part.AssemblyMass * 4), 0))
					end
				end
			end
		end
	end
end


local collapseRequests = {}
local COLLAPSE_DEBOUNCE = 0.12
local COLLAPSE_CELL_SIZE = 24

local function checkCollapseAround(center: Vector3, scanRadius: number)
	local cellX = math.floor(center.X / COLLAPSE_CELL_SIZE)
	local cellY = math.floor(center.Y / COLLAPSE_CELL_SIZE)
	local cellZ = math.floor(center.Z / COLLAPSE_CELL_SIZE)
	local key = string.format("%d:%d:%d", cellX, cellY, cellZ)
	local request = collapseRequests[key]
	if request then
		request.Radius = math.max(request.Radius, scanRadius + (center - request.Center).Magnitude)
		return
	end

	request = { Center = center, Radius = scanRadius }
	collapseRequests[key] = request
	task.delay(COLLAPSE_DEBOUNCE, function()
		if collapseRequests[key] ~= request then
			return
		end
		collapseRequests[key] = nil
		performCollapseAround(request.Center, request.Radius)
	end)
end


function VoxelDestruction.Destroy(hitPosition: Vector3, radius: number, force: number?, isExplosion: DestructionMode?, surfaceNormal: Vector3?, allowFloorBreak: boolean?)
	local power = force or 25
	local blast = isExplosion == true or isExplosion == "Bomb" or isExplosion == "Rocket" or isExplosion == "C4"
	local heavyBlast = isExplosion == "Rocket" or isExplosion == "C4" or isExplosion == "C4_NoFX"

	local rawHits = Workspace:GetPartBoundsInRadius(hitPosition, radius)
	local hitParts: { BasePart } = {}
	for _, obj in ipairs(rawHits) do
		if obj:IsA("BasePart") and not isProtectedWorldObject(obj, allowFloorBreak) then
			table.insert(hitParts, obj)
		end
	end

	if #hitParts > 0 or blast then
		local firstColor = Color3.fromRGB(165, 160, 155)
		local onlyGlass = true
		for _, p in ipairs(hitParts) do
			firstColor = p.Color
			if not isGlassPart(p) then
				onlyGlass = false
			end
		end
		local lightningBurst = isExplosion == "Lightning"
		spawnImpactFX(
			hitPosition,
			firstColor,
			math.max(0.55, math.min(1.6, radius / 3.5)),
			blast or lightningBurst,
			onlyGlass and #hitParts > 0
		)
	end

	if blast then
		-- Ударная волна крупных взрывов отбрасывает обломки на 25–30 студов.
		local pushRadius = math.clamp(radius * 2.8, 25, 30)
		for _, obj in ipairs(Workspace:GetPartBoundsInRadius(hitPosition, pushRadius)) do
			if obj:IsA("BasePart") and not obj.Anchored and not isProtectedWorldObject(obj) and obj.CollisionGroup ~= PLAYER_GROUP then
				local diff = obj.Position - hitPosition
				local dist = diff.Magnitude
				if dist > 0.1 and dist <= pushRadius then
					local atten = 1 / (1 + (dist / radius) ^ 2)
					local impulseVec = (diff.Unit + Vector3.new(0, 0.35, 0)).Unit * (power * 1.4 * atten) * obj:GetMass()
					impulseVec = impulseVec * EXPLOSION_IMPULSE_MULTIPLIER + Vector3.new(0, obj:GetMass() * EXPLOSION_LIFT_IMPULSE, 0)
					obj:ApplyImpulse(impulseVec)
				end
			end
		end
	end

	if #hitParts == 0 then
		if blast then
			checkCollapseAround(hitPosition, math.max(12, radius * 2))
		end
		return 0
	end

	local lightning = isExplosion == "Lightning"
	local maxDebris = heavyBlast and 35 or (blast and 12 or 8)
	local debrisBudget = lightning and math.max(1, math.ceil(maxDebris / 3)) or maxDebris

	for idx, part in ipairs(hitParts) do
		if part.Parent then
			local debrisBlast = blast or isExplosion == "Lightning"
			local estimatedCount = estimateDebrisCount(part, hitPosition, radius, debrisBlast, maxDebris)
			if lightning and estimatedCount > 0 then
				estimatedCount = math.max(1, math.ceil(estimatedCount / 3))
			end
			local perPartBudget = math.min(debrisBudget, estimatedCount)
			if isGlassPart(part) then
				local spawned = fracturePartRealistic(
					part,
					hitPosition,
					radius,
					power,
					debrisBlast,
					surfaceNormal,
					0,
					perPartBudget,
					allowFloorBreak,
					lightning and (1 / 3) or 1
				) or 0
				debrisBudget = math.max(0, debrisBudget - spawned)
			elseif idx > 32 and (part.Position - hitPosition).Magnitude < radius * 0.5 and debrisBudget <= 0 then
				part:Destroy()
			else
				local spawned = fracturePartRealistic(
					part,
					hitPosition,
					radius,
					power,
					debrisBlast,
					surfaceNormal,
					perPartBudget,
					nil,
					allowFloorBreak,
					lightning and (1 / 3) or 1
				) or 0
				debrisBudget = math.max(0, debrisBudget - spawned)
			end
		end
	end

	-- Проверяем опору после каждого разрушения, включая стеклянные панели.
	checkCollapseAround(hitPosition, math.max(12, radius * 2))
	return #hitParts
end

VoxelDestruction.GetBarrelRoot = function(part: BasePart): BasePart?
	if not isBarrelPart(part) then
		return nil
	end
	return getBarrelRootPart(part)
end

VoxelDestruction.IsProtected = isProtectedWorldObject

return VoxelDestruction

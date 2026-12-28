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
local MAX_GRID_CELLS = 180
local MAX_ACTIVE_CHUNKS = 450
local MAX_GLASS_SHARDS = 400
local GLASS_SHARDS_PER_HIT = 5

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
local activeFallSplits = 0


local function fadeDebris(part: BasePart)
	if not part.Parent or part:GetAttribute("DebrisFading") then
		return
	end
	part:SetAttribute("DebrisFading", true)
	local tween = TweenService:Create(part, TweenInfo.new(1.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Size = Vector3.zero,
		Transparency = 1,
	})
	tween:Play()
	task.delay(1.6, function()
		if part.Parent then
			part:Destroy()
		end
	end)
end


local function scheduleDebrisLifecycle(part: BasePart)
	if part:GetAttribute("DebrisLifecycleStarted") then
		return
	end
	part:SetAttribute("DebrisLifecycleStarted", true)
	local landed = false
	local touchConnection = nil

	local function onLanded()
		if landed or not part.Parent then
			return
		end
		landed = true
		if touchConnection then
			touchConnection:Disconnect()
			touchConnection = nil
		end
		task.delay(8 + math.random() * 2, function()
			fadeDebris(part)
		end)
	end

	touchConnection = part.Touched:Connect(function(other)
		if other and other:IsA("BasePart") and other.Anchored and other ~= part and other.Position.Y < part.Position.Y - 0.1 then
			onLanded()
		end
	end)

	-- Если частица уже лежит на земле, Touched мог сработать до подключения.
	task.delay(0.5, function()
		if landed or not part.Parent then
			return
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { part }
		local origin = part.Position - Vector3.new(0, part.Size.Y * 0.5 + 0.05, 0)
		local hit = workspace:Raycast(origin, Vector3.new(0, -0.4, 0), params)
		if hit then
			onLanded()
		end
	end)

	-- Страховка для частиц, улетевших за карту: удаление всё равно плавное.
	task.delay(14 + math.random() * 4, function()
		if touchConnection then
			touchConnection:Disconnect()
			touchConnection = nil
		end
		if not landed then
			fadeDebris(part)
		end
	end)
end


local function registerAndTrim(queue: { BasePart }, item: BasePart, limit: number)
	table.insert(queue, item)
	while #queue > limit do
		local oldest = table.remove(queue, 1)
		if oldest and oldest.Parent then
			scheduleDebrisLifecycle(oldest)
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

local function isProtectedWorldObject(inst: BasePart): boolean
	if inst:IsA("SpawnLocation") or inst:IsA("Terrain") then
		return true
	end
	local partName = string.lower(inst.Name)
	local parentName = inst.Parent and string.lower(inst.Parent.Name) or ""
	local fullName = string.lower(inst:GetFullName())
	if inst.Name == "Baseplate"
		or inst.Material == Enum.Material.Basalt
		or hasProtectedBasaltName(partName)
		or hasProtectedBasaltName(parentName)
		or hasProtectedBasaltName(fullName) then
		return true
	end
	if inst.Size.X > 60 and inst.Size.Z > 60 and inst.Size.Y <= 4 then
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
		local broken = VoxelDestruction.Destroy(pos, 6.5, 80, true)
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
	snd.SoundId = isExplosion and "rbxassetid://5801257793" or (isGlass and "rbxassetid://9114122625" or "rbxassetid://9114221580")
	snd.Volume = math.max(0.3, math.min(0.85, 0.45 * scale))
	snd.PlaybackSpeed = isGlass and (1.42 + math.random() * 0.2) or (0.88 + math.random() * 0.22)
	snd.RollOffMaxDistance = isExplosion and 160 or 85
	snd.Parent = att
	snd:Play()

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

local function spawnTriangleGlassShardsInHole(glassPart: BasePart, hitPos: Vector3, holeRadius: number, surfaceNormal: Vector3?, shardBudget: number?)
	local outNormal = (surfaceNormal and surfaceNormal.Magnitude > 0.1) and surfaceNormal.Unit or findOpenAirDirection(hitPos)
	local size = glassPart.Size
	local exactThickness = math.max(0.05, math.min(size.X, size.Y, size.Z))
	local glassAnchor = glassPart:GetClosestPointOnSurface(hitPos)
	-- Ровно пять крупных осколков вместо десятков мелких частиц.
	local count = math.max(0, math.min(GLASS_SHARDS_PER_HIT, shardBudget or GLASS_SHARDS_PER_HIT))

	for _ = 1, count do
		local tri = Instance.new("WedgePart")
		tri.Name = "GlassShard"
		tri:SetAttribute("IsDebrisShard", true)

		local triA = 0.45 + math.random() * 0.55
		local triB = 0.45 + math.random() * 0.55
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
		tri.Transparency = math.max(0.28, math.min(0.58, glassPart.Transparency))
		tri.Reflectance = 0.38
		tri.CanCollide = true
		tri.CanTouch = false
		tri.CanQuery = false
		tri.CollisionGroup = DUST_GROUP
		applyPhysicalProperties(tri)
		tri.Parent = Workspace
		registerAndTrim(activeGlassQueue, tri, MAX_GLASS_SHARDS)

		local scatter = Vector3.new((math.random() - 0.5) * 0.65, -0.15 + math.random() * 0.25, (math.random() - 0.5) * 0.65)
		local launch = (outNormal * sideSign * 0.8 + scatter).Unit
		local lowSpeed = 4.5 + math.random() * 5.0
		tri:ApplyImpulse(launch * lowSpeed * tri.Mass)
		tri:ApplyAngularImpulse(Vector3.new(math.random(-12, 12), math.random(-12, 12), math.random(-12, 12)) * tri.Mass)

		scheduleDebrisLifecycle(tri)
	end
	return count
end

local function spawnClumpedVoxelScraps(srcPart: BasePart, hitPos: Vector3, radius: number, force: number, isExplosion: boolean, surfaceNormal: Vector3?, budgetCount: number?)
	if isGlassPart(srcPart) then
		spawnTriangleGlassShardsInHole(srcPart, hitPos, radius, surfaceNormal)
		return
	end

	local maxAllowed = budgetCount or (isExplosion and 12 or 5)
	if maxAllowed <= 0 then return end

	local s = srcPart.Size
	local outNormal = (surfaceNormal and surfaceNormal.Magnitude > 0.1) and surfaceNormal.Unit or findOpenAirDirection(hitPos)
	local minAxis = math.min(s.X, s.Y, s.Z)
	local safeSpawnOrigin = srcPart:GetClosestPointOnSurface(hitPos) + outNormal * (minAxis * 0.5 + 0.55)

	local count = maxAllowed

	local maxSpan = math.max(0.35, math.min(1.3, radius * 0.65))
	local limitX = math.max(0.18, math.min(maxSpan, s.X * 0.7))
	local limitY = math.max(0.18, math.min(maxSpan, s.Y * 0.7))
	local limitZ = math.max(0.18, math.min(maxSpan, s.Z * 0.7))

	for i = 1, count do
		local w1 = 0.18 + math.random() * math.max(0.05, limitX - 0.18)
		local w2 = 0.18 + math.random() * math.max(0.05, limitY - 0.18)
		local w3 = 0.18 + math.random() * math.max(0.05, limitZ - 0.18)

		local scrapSize: Vector3
		if s.X <= s.Y and s.X <= s.Z then
			scrapSize = Vector3.new(math.min(s.X, 1.2), w2, w3)
		elseif s.Y <= s.X and s.Y <= s.Z then
			scrapSize = Vector3.new(w1, math.min(s.Y, 1.2), w3)
		else
			scrapSize = Vector3.new(w1, w2, math.min(s.Z, 1.2))
		end

		local p = Instance.new("Part")
		p.Name = "VoxelScrap"
		p.Shape = Enum.PartType.Block
		p.Size = scrapSize

		local spread = isExplosion and 1.1 or 0.55
		local offset = Vector3.new((math.random() - 0.5) * spread, (math.random() - 0.5) * spread, (math.random() - 0.5) * spread)
		p.CFrame = (srcPart.CFrame.Rotation + safeSpawnOrigin + offset) * CFrame.Angles(math.random() * 0.5, math.random() * 0.5, math.random() * 0.5)
		p.CollisionGroup = DUST_GROUP
		p.CanCollide = true
		p.CanQuery = false
		copyProps(srcPart, p, isExplosion and (i % 2 == 0))
		p.Parent = Workspace
		registerAndTrim(activeScrapsQueue, p, MAX_ACTIVE_CHUNKS)

		local densityFactor = math.max(0.45, math.min(1.3, 1.8 / p:GetMass()))
		local yBoost = (outNormal.Y < -0.5) and -0.4 or (0.35 + math.random() * 0.45)
		local randomCone = Vector3.new((math.random() - 0.5) * 0.9, yBoost, (math.random() - 0.5) * 0.9)
		local launchVec = (outNormal * 1.45 + randomCone).Unit
		local powerScale = (isExplosion and (force * 0.88) or (force * 0.62)) * densityFactor
		p:ApplyImpulse(launchVec * powerScale * p.Mass)
		p:ApplyAngularImpulse(Vector3.new(math.random(-15, 15), math.random(-15, 15), math.random(-15, 15)) * p.Mass)

		scheduleDebrisLifecycle(p)
	end
end

local function isWedgeShape(part: BasePart): boolean
	if part:IsA("WedgePart") then
		return true
	end
	if part:IsA("Part") and part.Shape == Enum.PartType.Wedge then
		return true
	end
	return false
end

local function fracturePartRealistic(part: BasePart, hitPos: Vector3, radius: number, force: number, isExplosion: boolean, surfaceNormal: Vector3?, scrapBudget: number?, shardBudget: number?)
	if isProtectedWorldObject(part) then
		return 0
	end
	local isGlass = isGlassPart(part)
	local effectiveRadius = isExplosion and (radius * 0.92) or (radius * 0.78)
	if isGlass then
		-- Стекло не проходит voxel-grid: иначе появлялись бы дополнительные WedgePart.
		local spawned = spawnTriangleGlassShardsInHole(part, hitPos, effectiveRadius, surfaceNormal, shardBudget)
		part:Destroy()
		return spawned
	end

	local cf = part.CFrame
	local size = part.Size
	local half = size * 0.5
	local localHit = cf:PointToObjectSpace(hitPos)
	local isWedge = isWedgeShape(part)
	local wasAnchored = part.Anchored
	local cellStep = VOXEL_SIZE
	local voxX = math.min(cellStep, size.X)
	local voxY = math.min(cellStep, size.Y)
	local voxZ = math.min(cellStep, size.Z)

	local maxReach = effectiveRadius * 1.3 + 0.5
	local minGrid = Vector3.new(
		math.max(-half.X, localHit.X - maxReach),
		math.max(-half.Y, localHit.Y - maxReach),
		math.max(-half.Z, localHit.Z - maxReach)
	)
	local maxGrid = Vector3.new(
		math.min(half.X, localHit.X + maxReach),
		math.min(half.Y, localHit.Y + maxReach),
		math.min(half.Z, localHit.Z + maxReach)
	)

	local function snapDown(val: number, minB: number, step: number): number
		if step <= 0.05 then return minB end
		local s = minB + math.floor((val - minB) / step) * step
		return (s - minB < MIN_REMAINING_SIZE) and minB or s
	end

	local function snapUp(val: number, minB: number, maxB: number, step: number): number
		if step <= 0.05 then return maxB end
		local s = minB + math.ceil((val - minB) / step) * step
		return (maxB - s < MIN_REMAINING_SIZE) and maxB or s
	end

	local gx0 = snapDown(minGrid.X, -half.X, voxX)
	local gx1 = snapUp(maxGrid.X, -half.X, half.X, voxX)
	local gy0 = snapDown(minGrid.Y, -half.Y, voxY)
	local gy1 = snapUp(maxGrid.Y, -half.Y, half.Y, voxY)
	local gz0 = snapDown(minGrid.Z, -half.Z, voxZ)
	local gz1 = snapUp(maxGrid.Z, -half.Z, half.Z, voxZ)

	local parent = part.Parent
	local oldGroup = part.CollisionGroup

	local function getWedgeMaxYAtZ(localZ: number): number
		local t = math.max(0, math.min(1, (localZ + half.Z) / math.max(0.01, size.Z)))
		return -half.Y + t * size.Y
	end

	local function createWallPiece(pSize: Vector3, localCenter: Vector3, isCutEdge: boolean, preserveWedge: boolean, cornerQuadrant: number?)
		if pSize.X < MIN_REMAINING_SIZE or pSize.Y < MIN_REMAINING_SIZE or pSize.Z < MIN_REMAINING_SIZE then
			return
		end

		local p: BasePart
		local extraRot = CFrame.new()

		if isGlass and cornerQuadrant ~= nil then
			local w = Instance.new("WedgePart")
			if size.Z <= size.X and size.Z <= size.Y then
				w.Size = Vector3.new(pSize.Z, pSize.Y, pSize.X)
				local base = CFrame.Angles(0, math.rad(-90), 0)
				if cornerQuadrant == 1 then
					extraRot = base
				elseif cornerQuadrant == 2 then
					extraRot = CFrame.Angles(0, math.rad(90), 0)
				elseif cornerQuadrant == 3 then
					extraRot = base * CFrame.Angles(math.rad(180), 0, 0) * CFrame.Angles(0, math.rad(180), 0)
				else
					extraRot = CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(math.rad(180), 0, 0) * CFrame.Angles(0, math.rad(180), 0)
				end
			elseif size.X <= size.Z and size.X <= size.Y then
				w.Size = pSize
				if cornerQuadrant == 1 then
					extraRot = CFrame.new()
				elseif cornerQuadrant == 2 then
					extraRot = CFrame.Angles(0, math.rad(180), 0)
				elseif cornerQuadrant == 3 then
					extraRot = CFrame.Angles(math.rad(180), 0, 0) * CFrame.Angles(0, math.rad(180), 0)
				else
					extraRot = CFrame.Angles(math.rad(180), 0, 0)
				end
			else
				w.Size = pSize
			end
			p = w
		elseif preserveWedge and isWedge then
			local w = Instance.new("WedgePart")
			w.Size = pSize
			p = w
		else
			local b = Instance.new("Part")
			b.Size = pSize
			p = b
		end

		p.Name = part.Name
		p.CFrame = cf * CFrame.new(localCenter) * extraRot
		p.Anchored = wasAnchored
		p.CanCollide = true
		p.CanTouch = not wasAnchored
		p.CollisionGroup = wasAnchored and "Default" or oldGroup
		copyProps(part, p, isCutEdge and isExplosion and not isGlass)
		CollectionService:AddTag(p, DESTRUCTIBLE_TAG)
		p.Parent = parent
	end

	if isWedge then
		local leftSize = Vector3.new(gx0 - (-half.X), size.Y, size.Z)
		if leftSize.X >= MIN_REMAINING_SIZE then
			createWallPiece(leftSize, Vector3.new((-half.X + gx0) * 0.5, 0, 0), false, true, nil)
		end

		local rightSize = Vector3.new(half.X - gx1, size.Y, size.Z)
		if rightSize.X >= MIN_REMAINING_SIZE then
			createWallPiece(rightSize, Vector3.new((gx1 + half.X) * 0.5, 0, 0), false, true, nil)
		end

		gy0 = -half.Y
		gy1 = half.Y
		gz0 = -half.Z
		gz1 = half.Z
	else
		local outerBoxes = {
			{ Vector3.new(-half.X, -half.Y, -half.Z), Vector3.new(gx0, half.Y, half.Z) },
			{ Vector3.new(gx1, -half.Y, -half.Z), Vector3.new(half.X, half.Y, half.Z) },
			{ Vector3.new(gx0, -half.Y, -half.Z), Vector3.new(gx1, gy0, half.Z) },
			{ Vector3.new(gx0, gy1, -half.Z), Vector3.new(gx1, half.Y, half.Z) },
			{ Vector3.new(gx0, gy0, -half.Z), Vector3.new(gx1, gy1, gz0) },
			{ Vector3.new(gx0, gy0, gz1), Vector3.new(gx1, gy1, half.Z) },
		}

		for _, box in ipairs(outerBoxes) do
			local bSize = box[2] - box[1]
			if bSize.X >= MIN_REMAINING_SIZE and bSize.Y >= MIN_REMAINING_SIZE and bSize.Z >= MIN_REMAINING_SIZE then
				createWallPiece(bSize, (box[1] + box[2]) * 0.5, false, false, nil)
			end
		end
	end

	local spanX = math.max(0.15, gx1 - gx0)
	local spanY = math.max(0.15, gy1 - gy0)
	local spanZ = math.max(0.15, gz1 - gz0)

	local maxCells = isGlass and 320 or MAX_GRID_CELLS
	local nx = math.max(1, math.round(spanX / math.max(0.2, voxX)))
	local ny = math.max(1, math.round(spanY / math.max(0.2, voxY)))
	local nz = math.max(1, math.round(spanZ / math.max(0.2, voxZ)))

	while nx * ny * nz > maxCells do
		if nx >= ny and nx >= nz and nx > 1 then
			nx = math.max(1, math.floor(nx * 0.75))
		elseif ny >= nx and ny >= nz and ny > 1 then
			ny = math.max(1, math.floor(ny * 0.75))
		elseif nz > 1 then
			nz = math.max(1, math.floor(nz * 0.75))
		else
			break
		end
	end

	local stepX = spanX / nx
	local stepY = spanY / ny
	local stepZ = spanZ / nz
	local seed = (hitPos.X * 2.3 + hitPos.Y * 4.1 + hitPos.Z * 5.7) % 100
	local solid, visited = {}, {}

	for ix = 1, nx do
		solid[ix] = {}
		visited[ix] = {}
		local cx = gx0 + (ix - 0.5) * stepX
		for iy = 1, ny do
			solid[ix][iy] = {}
			visited[ix][iy] = {}
			local cy = gy0 + (iy - 0.5) * stepY
			for iz = 1, nz do
				local cz = gz0 + (iz - 0.5) * stepZ

				if isWedge and cy > getWedgeMaxYAtZ(cz) then
					solid[ix][iy][iz] = false
					visited[ix][iy][iz] = true
				else
					local worldCell = (cf * CFrame.new(cx, cy, cz)).Position
					local diff = worldCell - hitPos
					local dist = Vector3.new(diff.X, diff.Y * 0.92, diff.Z).Magnitude

					local rLimit = effectiveRadius
					local skipBoundary = false
					if isGlass then
						local angle = math.atan2(cy - localHit.Y, (size.Z <= size.X) and (cx - localHit.X) or (cz - localHit.Z))
						local rayWave = math.sin(angle * 7 + seed) * 0.22 + math.cos(angle * 11 - seed) * 0.16
						local jagged = math.noise(math.cos(angle) * 3.1 + seed, math.sin(angle) * 3.1) * 0.35 + rayWave
						rLimit = effectiveRadius * (1 + jagged)
					else
						-- Пер-voxel разброс и пропуск граничных блоков дают зубчатый край.
						local edgeFactor = math.clamp(dist / math.max(effectiveRadius, 0.01), 0, 1)
						local edgeNoise = math.noise(cx * 3.1 + seed, cy * 3.1 + cz * 2.7) * 0.22
						local jaggedRadius = effectiveRadius * (0.65 + math.random() * 0.65)
						rLimit = jaggedRadius + edgeNoise * edgeFactor
						skipBoundary = edgeFactor > 0.65 and math.random() < 0.2
					end

					local broken = not skipBoundary and dist <= rLimit
					solid[ix][iy][iz] = not broken
					visited[ix][iy][iz] = broken
				end
			end
		end
	end

	local function getGlassCornerQuadrant(ix: number, iy: number, iz: number): number?
		if not isGlass then return nil end
		local leftOpen = (ix > 1) and not solid[ix - 1][iy][iz]
		local rightOpen = (ix < nx) and not solid[ix + 1][iy][iz]
		local downOpen = (iy > 1) and not solid[ix][iy - 1][iz]
		local upOpen = (iy < ny) and not solid[ix][iy + 1][iz]
		local backOpen = (iz > 1) and not solid[ix][iy][iz - 1]
		local frontOpen = (iz < nz) and not solid[ix][iy][iz + 1]

		if size.Z <= size.X and size.Z <= size.Y then
			if leftOpen and upOpen and not rightOpen and not downOpen then return 1 end
			if rightOpen and upOpen and not leftOpen and not downOpen then return 2 end
			if leftOpen and downOpen and not rightOpen and not upOpen then return 3 end
			if rightOpen and downOpen and not leftOpen and not upOpen then return 4 end
			if leftOpen and upOpen and rightOpen then return (ix % 2 == 0) and 1 or 2 end
			if leftOpen and downOpen and rightOpen then return (ix % 2 == 0) and 3 or 4 end
		elseif size.X <= size.Z and size.X <= size.Y then
			if backOpen and upOpen and not frontOpen and not downOpen then return 1 end
			if frontOpen and upOpen and not backOpen and not downOpen then return 2 end
			if backOpen and downOpen and not frontOpen and not upOpen then return 3 end
			if frontOpen and downOpen and not backOpen and not upOpen then return 4 end
			if backOpen and upOpen and frontOpen then return (iz % 2 == 0) and 1 or 2 end
			if backOpen and downOpen and frontOpen then return (iz % 2 == 0) and 3 or 4 end
		end
		return nil
	end

	for ix = 1, nx do
		for iy = 1, ny do
			for iz = 1, nz do
				if solid[ix][iy][iz] and not visited[ix][iy][iz] then
					local quad = getGlassCornerQuadrant(ix, iy, iz)
					if isGlass and quad ~= nil then
						visited[ix][iy][iz] = true
						createWallPiece(
							Vector3.new(stepX, stepY, stepZ),
							Vector3.new(gx0 + (ix - 0.5) * stepX, gy0 + (iy - 0.5) * stepY, gz0 + (iz - 0.5) * stepZ),
							true,
							false,
							quad
						)
					else
						local maxX = ix
						while maxX < nx and solid[maxX + 1][iy][iz] and not visited[maxX + 1][iy][iz] and getGlassCornerQuadrant(maxX + 1, iy, iz) == nil do
							maxX += 1
						end

						local maxY = iy
						while maxY < ny do
							local okY = true
							for tx = ix, maxX do
								if not solid[tx][maxY + 1][iz] or visited[tx][maxY + 1][iz] or getGlassCornerQuadrant(tx, maxY + 1, iz) ~= nil then
									okY = false
									break
								end
							end
							if okY then maxY += 1 else break end
						end

						local maxZ = iz
						while maxZ < nz do
							local okZ = true
							for tx = ix, maxX do
								for ty = iy, maxY do
									if not solid[tx][ty][maxZ + 1] or visited[tx][ty][maxZ + 1] or getGlassCornerQuadrant(tx, ty, maxZ + 1) ~= nil then
										okZ = false
										break
									end
								end
								if not okZ then break end
							end
							if okZ then maxZ += 1 else break end
						end

						for tx = ix, maxX do
							for ty = iy, maxY do
								for tz = iz, maxZ do
									visited[tx][ty][tz] = true
								end
							end
						end

						createWallPiece(
							Vector3.new((maxX - ix + 1) * stepX, (maxY - iy + 1) * stepY, (maxZ - iz + 1) * stepZ),
							Vector3.new(
								gx0 + ((ix - 1 + maxX) * 0.5) * stepX,
								gy0 + ((iy - 1 + maxY) * 0.5) * stepY,
								gz0 + ((iz - 1 + maxZ) * 0.5) * stepZ
							),
							true,
							false,
							nil
						)
					end
				end
			end
		end
	end

	spawnClumpedVoxelScraps(part, hitPos, effectiveRadius, force, isExplosion, surfaceNormal, scrapBudget)
	part:Destroy()
	return 0
end

local function bindFallingCollisionBreak(cluster: { BasePart })
	local brokeOnce = false
	for _, part in ipairs(cluster) do
		part.Touched:Connect(function(other)
			if brokeOnce or activeFallSplits >= 4 or not part.Parent or part.Anchored then return end
			if not other or not other.CanCollide or other.CollisionGroup == DUST_GROUP or isPlayerCharacterPart(other) then return end
			for _, j in ipairs(part:GetJoints()) do
				if j:IsA("WeldConstraint") and (j.Part0 == other or j.Part1 == other) then
					return
				end
			end

			local speed = part.AssemblyLinearVelocity.Magnitude
			if speed < 22 then return end

			brokeOnce = true
			activeFallSplits += 1
			local hitPos = other:GetClosestPointOnSurface(part.Position)
			local breakRadius = math.max(1.8, math.min(3.5, speed * 0.08))

			if part and part.Parent and not isProtectedWorldObject(part) then
				VoxelDestruction.Destroy(hitPos, breakRadius, speed * 0.45, false)
			end
			task.delay(0.35, function()
				activeFallSplits = math.max(0, activeFallSplits - 1)
			end)
		end)
	end
end

local function releaseDetachedAssembly(cluster: { BasePart })
	if #cluster == 0 then return end

	local rootPart = cluster[1]
	local maxMass = 0
	for _, p in ipairs(cluster) do
		local m = p:GetMass()
		if m > maxMass then
			maxMass = m
			rootPart = p
		end
	end

	for _, p in ipairs(cluster) do
		p.CollisionGroup = STRUCTURE_GROUP
		p.CanCollide = true
		p.CanTouch = true
		if p ~= rootPart then
			local w = Instance.new("WeldConstraint")
			w.Part0 = rootPart
			w.Part1 = p
			w.Parent = rootPart
		end
	end

	for _, p in ipairs(cluster) do
		p.Anchored = false
	end

	rootPart:ApplyImpulse(Vector3.new(0, -18, 0) * rootPart.AssemblyMass)
	bindFallingCollisionBreak(cluster)
end

local function checkCollapseAround(center: Vector3, scanRadius: number)
	local boxSize = Vector3.new(scanRadius * 2, scanRadius * 2.5, scanRadius * 2)
	local nearby = Workspace:GetPartBoundsInBox(CFrame.new(center), boxSize)

	local allParts: { BasePart } = {}
	for _, p in ipairs(nearby) do
		if p:IsA("BasePart") and p.Anchored and p.CanCollide and not isProtectedWorldObject(p) then
			table.insert(allParts, p)
		end
	end
	if #allParts == 0 then return end

	local foundationParams = OverlapParams.new()
	foundationParams.FilterType = Enum.RaycastFilterType.Exclude
	foundationParams.FilterDescendantsInstances = allParts

	local grounded: { [BasePart]: boolean } = {}
	local queue: { BasePart } = {}

	for _, p in ipairs(allParts) do
		local bottomY = p.Position.Y - p.Size.Y * 0.5
		if bottomY <= 3.0 then
			grounded[p] = true
			table.insert(queue, p)
		else
			local hits = Workspace:GetPartBoundsInBox(p.CFrame, p.Size + Vector3.new(0.45, 0.65, 0.45), foundationParams)
			for _, h in ipairs(hits) do
				if h:IsA("BasePart") and h.Anchored and h.CanCollide and not isPlayerCharacterPart(h) then
					grounded[p] = true
					table.insert(queue, p)
					break
				end
			end
		end
	end

	local neighborParams = OverlapParams.new()
	neighborParams.FilterType = Enum.RaycastFilterType.Include
	neighborParams.FilterDescendantsInstances = allParts

	local head = 1
	while head <= #queue do
		local curr = queue[head]
		head += 1

		local neighbors = Workspace:GetPartBoundsInBox(curr.CFrame, curr.Size + Vector3.new(0.45, 0.45, 0.45), neighborParams)
		for _, nb in ipairs(neighbors) do
			if nb:IsA("BasePart") and not grounded[nb] then
				grounded[nb] = true
				table.insert(queue, nb)
			end
		end
	end

	local ungroundedSet: { [BasePart]: boolean } = {}
	for _, p in ipairs(allParts) do
		if not grounded[p] then
			ungroundedSet[p] = true
		end
	end

	local visitedCluster: { [BasePart]: boolean } = {}
	for _, p in ipairs(allParts) do
		if ungroundedSet[p] and not visitedCluster[p] then
			local cluster: { BasePart } = { p }
			visitedCluster[p] = true
			local cHead = 1
			while cHead <= #cluster do
				local cCurr = cluster[cHead]
				cHead += 1
				local nbs = Workspace:GetPartBoundsInBox(cCurr.CFrame, cCurr.Size + Vector3.new(0.55, 0.55, 0.55), neighborParams)
				for _, nb in ipairs(nbs) do
					if nb:IsA("BasePart") and ungroundedSet[nb] and not visitedCluster[nb] then
						visitedCluster[nb] = true
						table.insert(cluster, nb)
					end
				end
			end
			releaseDetachedAssembly(cluster)
		end
	end
end

function VoxelDestruction.Destroy(hitPosition: Vector3, radius: number, force: number?, isExplosion: boolean?, surfaceNormal: Vector3?)
	local power = force or 25
	local blast = (isExplosion == true) or (isExplosion == "Bomb")

	local rawHits = Workspace:GetPartBoundsInRadius(hitPosition, radius)
	local hitParts: { BasePart } = {}
	for _, obj in ipairs(rawHits) do
		if obj:IsA("BasePart") and not isProtectedWorldObject(obj) then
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
		spawnImpactFX(hitPosition, firstColor, math.max(0.55, math.min(1.6, radius / 3.5)), blast, onlyGlass and #hitParts > 0)
	end

	if blast then
		local pushRadius = radius * 2.2
		for _, obj in ipairs(Workspace:GetPartBoundsInRadius(hitPosition, pushRadius)) do
			if obj:IsA("BasePart") and not obj.Anchored and not isProtectedWorldObject(obj) and obj.CollisionGroup ~= PLAYER_GROUP then
				local diff = obj.Position - hitPosition
				local dist = diff.Magnitude
				if dist > 0.1 and dist <= pushRadius then
					local atten = 1 / (1 + (dist / radius) ^ 2)
					local impulseVec = (diff.Unit + Vector3.new(0, 0.35, 0)).Unit * (power * 1.4 * atten) * obj:GetMass()
					obj:ApplyImpulse(impulseVec)
				end
			end
		end
	end

	if #hitParts == 0 then return 0 end

	local totalScrapBudget = blast and 26 or 10
	local glassShardsRemaining = GLASS_SHARDS_PER_HIT

	for idx, part in ipairs(hitParts) do
		if part.Parent then
			if isGlassPart(part) then
				if glassShardsRemaining > 0 then
					local spawned = fracturePartRealistic(part, hitPosition, radius, power, blast, surfaceNormal, 0, glassShardsRemaining) or 0
					glassShardsRemaining = math.max(0, glassShardsRemaining - spawned)
				else
					part:Destroy()
				end
			elseif idx > 32 and (part.Position - hitPosition).Magnitude < radius * 0.5 then
				part:Destroy()
			else
				local perPartBudget = (totalScrapBudget > 0) and math.min(totalScrapBudget, blast and 8 or 4) or 0
				totalScrapBudget -= perPartBudget
				fracturePartRealistic(part, hitPosition, radius, power, blast, surfaceNormal, perPartBudget)
			end
		end
	end

	checkCollapseAround(hitPosition, math.max(24, radius * 5))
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

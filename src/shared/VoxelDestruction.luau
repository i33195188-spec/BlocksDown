-- Воксельное разрушение BLOCKS DOWN.
-- Алгоритм разбиения и физические осколки адаптирован из прикреплённого модуля.
-- Большие блоки разрезаются только в локальной области, чтобы стена не разваливалась целиком.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Debris = game:GetService("Debris")

local VoxelDestruction = {}

-- В BlocksDown используется воксель 1×1×1; разбиение большой детали ограничено 4×4×4.
local MIN_VOXEL_SIZE = 1
local MAX_SCRAPS_PER_HIT = 28
local SCRAP_LIFETIME = 7.5

local QUALITY_SCRAP_LIMITS = {
	Low = 8,
	Medium = 20,
	High = 28,
}

local EXPLOSIVE_KINDS = {
	Rocket = true,
	C4 = true,
	Dynamite = true,
	Firecracker = true,
}

local FORCE_BY_KIND = {
	Melee = 24,
	Shotgun = 32,
	Burner = 12,
	Rocket = 55,
	C4 = 60,
	Dynamite = 55,
	Firecracker = 28,
	Extinguisher = 10,
	Planks = 10,
}

local IGNORED_NAMES = {
	VoxelDebris = true,
	VoxelScrap = true,
	GlassShard = true,
	VoxelEffect = true,
	DestructionFXAnchor = true,
	ImpactSound = true,
}


local function isPlayerPart(part)
	local current = part
	while current and current ~= workspace do
		if current:IsA("Model") and Players:GetPlayerFromCharacter(current) then
			return true
		end
		current = current.Parent
	end
	return false
end


-- Жёсткая защита: персонажи, спавн, Basalt и технические объекты никогда не разрушаются.
function VoxelDestruction.isIndestructible(part)
	if not part or not part:IsA("BasePart") or not part.Parent then
		return true
	end

	-- GetFullName включает название детали и всех родителей, без учёта регистра.
	local fullName = string.lower(part:GetFullName())
	if part.Material == Enum.Material.Basalt or string.find(fullName, "basalt", 1, true) then
		return true
	end
	if part:IsA("SpawnLocation") or string.find(fullName, "spawn", 1, true) or isPlayerPart(part) then
		return true
	end
	if IGNORED_NAMES[part.Name] or string.find(fullName, "blocksdownviewmodel", 1, true) then
		return true
	end
	return false
end


local function canDestroyPart(part)
	return not VoxelDestruction.isIndestructible(part)
end


local function isGlass(part)
	return part.Material == Enum.Material.Glass or part.Transparency > 0.2
end


local function createBudget(quality)
	return {
		Remaining = math.min(MAX_SCRAPS_PER_HIT, QUALITY_SCRAP_LIMITS[quality] or QUALITY_SCRAP_LIMITS.Medium),
	}
end


local function copyDestructibleTag(source, destination)
	if CollectionService:HasTag(source, "Destructible") then
		CollectionService:AddTag(destination, "Destructible")
	end
end


-- Создаёт физический осколок по алгоритму прикреплённого модуля.
local function spawnDebrisPiece(cf, size, color, material, transparency, blastPos, force, budget, glass)
	if budget.Remaining <= 0 then
		return false
	end
	budget.Remaining -= 1

	local piece = Instance.new("Part")
	piece.Name = glass and "GlassShard" or "VoxelDebris"
	piece.Shape = glass and Enum.PartType.Wedge or Enum.PartType.Block
	piece.Size = glass and Vector3.new(size.X, size.Y, math.min(size.Z, 0.18)) or size
	piece.Color = color
	piece.Material = material
	piece.Transparency = transparency
	piece.Anchored = false
	piece.CanCollide = true
	piece.CanQuery = false
	piece.CanTouch = true
	piece.CastShadow = false
	piece.Parent = workspace
	piece.CFrame = cf

	local difference = piece.Position - blastPos
	local fallback = Vector3.new(math.random() - 0.5, 0.8, math.random() - 0.5)
	if fallback.Magnitude < 0.01 then
		fallback = Vector3.new(0, 1, 0)
	end
	local direction = difference.Magnitude > 0.05 and difference.Unit or fallback.Unit
	local impulse = (direction * force * (0.65 + math.random() * 0.6) + Vector3.new(0, force * 0.35, 0))
		* piece:GetMass()
	piece:ApplyImpulse(impulse)
	piece.AssemblyAngularVelocity = Vector3.new(
		math.random(-18, 18),
		math.random(-18, 18),
		math.random(-18, 18)
	) * piece:GetMass()

	Debris:AddItem(piece, SCRAP_LIFETIME + math.random() * 1.5)
	return true
end


-- Границы локального выреза для большой прямоугольной детали.
local function getCutBounds(part, localCenter, radius)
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


local function createRemainingBox(template, minimum, maximum)
	local size = maximum - minimum
	if size.X <= 0.01 or size.Y <= 0.01 or size.Z <= 0.01 then
		return nil
	end

	local clone = Instance.new("Part")
	clone.Name = template.Name
	clone.Shape = Enum.PartType.Block
	clone.Size = size
	clone.Color = template.Color
	clone.Material = template.Material
	clone.Transparency = template.Transparency
	clone.Anchored = template.Anchored
	clone.CanCollide = template.CanCollide
	clone.CanQuery = template.CanQuery
	clone.CanTouch = template.CanTouch
	clone.CastShadow = template.CastShadow
	clone.CFrame = template.CFrame * CFrame.new((minimum + maximum) / 2)
	clone.Parent = template.Parent
	copyDestructibleTag(template, clone)
	return clone
end


-- Локальные осколки большой детали создаются только внутри радиуса удара.
local function spawnLocalDebris(part, localCenter, center, radius, force, budget)
	local glass = isGlass(part)
	local half = part.Size * 0.5
	local minimum = localCenter - Vector3.new(radius, radius, radius)
	local maximum = localCenter + Vector3.new(radius, radius, radius)
	local startX = math.floor(math.max(-half.X, minimum.X))
	local endX = math.ceil(math.min(half.X, maximum.X))
	local startY = math.floor(math.max(-half.Y, minimum.Y))
	local endY = math.ceil(math.min(half.Y, maximum.Y))
	local startZ = math.floor(math.max(-half.Z, minimum.Z))
	local endZ = math.ceil(math.min(half.Z, maximum.Z))
	local created = 0

	for x = startX, endX do
		for y = startY, endY do
			for z = startZ, endZ do
				if budget.Remaining <= 0 then
					return created
				end
				local point = Vector3.new(x, y, z)
				local inside = math.abs(point.X) <= half.X
					and math.abs(point.Y) <= half.Y
					and math.abs(point.Z) <= half.Z
				local distance = (point - localCenter).Magnitude
				if inside and distance <= radius + math.random(-0.35, 0.35) then
					local size = Vector3.new(0.85, 0.85, 0.85)
					if spawnDebrisPiece(part.CFrame * CFrame.new(point), size, part.Color, part.Material, part.Transparency, center, force, budget, glass) then
						created += 1
					end
				end
			end
		end
	end

	-- Для тонкой детали хотя бы один осколок сохраняет материал и цвет.
	local centerInside = math.abs(localCenter.X) <= half.X
		and math.abs(localCenter.Y) <= half.Y
		and math.abs(localCenter.Z) <= half.Z
	if created == 0 and centerInside and budget.Remaining > 0 then
		spawnDebrisPiece(part.CFrame * CFrame.new(localCenter), Vector3.new(0.85, 0.85, 0.85), part.Color, part.Material, part.Transparency, center, force, budget, glass)
	end
	return created
end


-- Вычитает только локальный куб из большой Block-детали.
local function carveLargeBlock(part, center, radius, force, budget)
	local localCenter = part.CFrame:PointToObjectSpace(center)
	local cutMin, cutMax = getCutBounds(part, localCenter, radius)
	if not cutMin then
		return 0
	end

	spawnLocalDebris(part, localCenter, center, radius, force, budget)
	local half = part.Size * 0.5
	local originalMin = -half
	local originalMax = half

	createRemainingBox(part, Vector3.new(originalMin.X, originalMin.Y, originalMin.Z), Vector3.new(cutMin.X, originalMax.Y, originalMax.Z))
	createRemainingBox(part, Vector3.new(cutMax.X, originalMin.Y, originalMin.Z), Vector3.new(originalMax.X, originalMax.Y, originalMax.Z))
	createRemainingBox(part, Vector3.new(cutMin.X, originalMin.Y, originalMin.Z), Vector3.new(cutMax.X, cutMin.Y, originalMax.Z))
	createRemainingBox(part, Vector3.new(cutMin.X, cutMax.Y, originalMin.Z), Vector3.new(cutMax.X, originalMax.Y, originalMax.Z))
	createRemainingBox(part, Vector3.new(cutMin.X, cutMin.Y, originalMin.Z), Vector3.new(cutMax.X, cutMax.Y, cutMin.Z))
	createRemainingBox(part, Vector3.new(cutMin.X, cutMin.Y, cutMax.Z), Vector3.new(cutMax.X, cutMax.Y, originalMax.Z))
	part:Destroy()
	return 1
end


-- Разбиение детали на воксельную сетку по прикреплённому алгоритму.
-- Уцелевшие клетки сохраняют исходный Anchored и родительскую иерархию.
local function shatterGridPart(part, blastPos, radius, force, budget)
	local partSize = part.Size
	local partCFrame = part.CFrame
	local partColor = part.Color
	local partMaterial = part.Material
	local partTransparency = part.Transparency
	local parent = part.Parent
	local anchored = part.Anchored
	local canCollide = part.CanCollide
	local canQuery = part.CanQuery
	local canTouch = part.CanTouch
	local castShadow = part.CastShadow
	local glass = isGlass(part)
	local wasTagged = CollectionService:HasTag(part, "Destructible")

	local divX = math.clamp(math.ceil(partSize.X / MIN_VOXEL_SIZE), 1, 4)
	local divY = math.clamp(math.ceil(partSize.Y / MIN_VOXEL_SIZE), 1, 4)
	local divZ = math.clamp(math.ceil(partSize.Z / MIN_VOXEL_SIZE), 1, 4)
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
				local worldCFrame = partCFrame * CFrame.new(localPosition)
				local distance = (worldCFrame.Position - blastPos).Magnitude
				if distance <= radius + math.random(-0.25, 0.25) then
					table.insert(destroyedCells, { CFrame = worldCFrame })
				else
					table.insert(survivingCells, { CFrame = worldCFrame })
				end
			end
		end
	end

	if #destroyedCells == 0 then
		return 0
	end

	-- Сначала создаём уцелевшие части, затем удаляем исходную деталь.
	for _, cell in ipairs(survivingCells) do
		local block = Instance.new("Part")
		block.Name = part.Name
		block.Shape = Enum.PartType.Block
		block.Size = cellSize
		block.Color = partColor
		block.Material = partMaterial
		block.Transparency = partTransparency
		block.Anchored = anchored
		block.CanCollide = canCollide
		block.CanQuery = canQuery
		block.CanTouch = canTouch
		block.CastShadow = castShadow
		block.CFrame = cell.CFrame
		block.Parent = parent
		if wasTagged then
			CollectionService:AddTag(block, "Destructible")
		end
	end

	part:Destroy()
	for _, cell in ipairs(destroyedCells) do
		if budget.Remaining <= 0 then
			break
		end
		if math.random() < 0.75 then
			local shardSize = cellSize * (0.72 + math.random() * 0.22)
			spawnDebrisPiece(cell.CFrame, shardSize, partColor, partMaterial, partTransparency, blastPos, force, budget, glass)
		end
	end
	return #destroyedCells
end


local function shatterPartIntoVoxels(part, blastPos, radius, force, budget)
	if not canDestroyPart(part) then
		return 0
	end
	local largestDimension = math.max(part.Size.X, part.Size.Y, part.Size.Z)
	-- Для крупной стены используем точный локальный вырез вместо крупных клеток.
	if part.Shape == Enum.PartType.Block and largestDimension > math.max(4, radius * 3) then
		return carveLargeBlock(part, blastPos, radius, force, budget)
	end
	return shatterGridPart(part, blastPos, radius, force, budget)
end


local function destroyInternal(position, radius, force, isExplosion, quality, primaryPart)
	if _G.IsTimeStopped then
		return 0
	end

	local effectiveRadius = math.max(0.1, radius or 4)
	local effectiveForce = force or 45
	local budget = createBudget(quality)
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	local ignoredCharacters = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			table.insert(ignoredCharacters, player.Character)
		end
	end
	overlap.FilterDescendantsInstances = ignoredCharacters

	local partsInBlast = workspace:GetPartBoundsInRadius(position, effectiveRadius, overlap)
	local processed = {}
	local totalBroken = 0

	local function process(part)
		if processed[part] or not canDestroyPart(part) then
			return
		end
		processed[part] = true
		totalBroken += shatterPartIntoVoxels(part, position, effectiveRadius, effectiveForce, budget)
	end

	if primaryPart then
		process(primaryPart)
	end
	for _, part in ipairs(partsInBlast) do
		process(part)
	end

	-- Ударная волна применяется только к взрывчатым инструментам.
	if isExplosion then
		local pushRadius = effectiveRadius * 1.8
		local nearbyParts = workspace:GetPartBoundsInRadius(position, pushRadius, overlap)
		for _, part in ipairs(nearbyParts) do
			if part:IsA("BasePart") and not part.Anchored and canDestroyPart(part) then
				local difference = part.Position - position
				if difference.Magnitude > 0.01 then
					local distance = math.max(1, difference.Magnitude)
					local factor = math.clamp(1 - distance / pushRadius, 0.15, 1)
					local direction = (difference.Unit + Vector3.new(0, 0.45, 0)).Unit
					part:ApplyImpulse(direction * (effectiveForce * 0.8 * factor) * part:GetMass())
				end
			end
		end
	end

	return totalBroken
end


-- Совместимый с прикреплённым модулем публичный метод Destroy.
function VoxelDestruction.Destroy(position, radius, force, isExplosion, _normal, quality, primaryPart)
	return destroyInternal(position, radius, force, isExplosion == true, quality, primaryPart)
end


-- Адаптер для серверного DestructionEngine: радиус берётся из Shared.Weapons.
function VoxelDestruction.destroyInRadius(center, radius, quality, primaryPart, kind)
	local isExplosion = EXPLOSIVE_KINDS[kind] == true
	local force = FORCE_BY_KIND[kind] or 45
	return destroyInternal(center, radius, force, isExplosion, quality, primaryPart)
end


return VoxelDestruction

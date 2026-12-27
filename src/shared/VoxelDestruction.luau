-- Серверная воксельная деструкция.
-- Разрушается только локальная область: прямоугольная деталь разрезается на
-- оставшиеся блоки, а внутри радиуса создаются отдельные физические воксели.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local VoxelDestruction = {}

local QUALITY_LIMITS = {
	Low = 140,
	Medium = 360,
	High = 700,
}
local MAX_PARTS_PER_ACTION = 24


local function nameContains(instance, word)
	local current = instance
	while current and current ~= workspace do
		if string.find(string.lower(current.Name), word) then
			return true
		end
		current = current.Parent
	end
	return false
end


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


-- Правило неуязвимости: персонажи, спавн и Basalt полностью исключены.
-- Viewmodel дополнительно скрыт от серверной деструкции как технический объект.
function VoxelDestruction.isIndestructible(part)
	if not part or not part:IsA("BasePart") then
		return true
	end
	if part:IsA("SpawnLocation") or isPlayerPart(part) or nameContains(part, "spawn") then
		return true
	end
	if part.Material == Enum.Material.Basalt or nameContains(part, "basalt") then
		return true
	end
	if nameContains(part, "blocksdownviewmodel") then
		return true
	end
	return false
end


local function isGlass(part)
	return part.Material == Enum.Material.Glass or part.Transparency > 0.2
end


-- Границы пересечения сферы удара с локальным AABB детали.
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
	return clone
end


-- Вычитает локальный прямоугольный объём из Block-детали, сохраняя остальную геометрию.
local function carveBlock(part, cutMin, cutMax)
	local half = part.Size * 0.5
	local originalMin = -half
	local originalMax = half

	createRemainingBox(part,
		Vector3.new(originalMin.X, originalMin.Y, originalMin.Z),
		Vector3.new(cutMin.X, originalMax.Y, originalMax.Z))
	createRemainingBox(part,
		Vector3.new(cutMax.X, originalMin.Y, originalMin.Z),
		Vector3.new(originalMax.X, originalMax.Y, originalMax.Z))
	createRemainingBox(part,
		Vector3.new(cutMin.X, originalMin.Y, originalMin.Z),
		Vector3.new(cutMax.X, cutMin.Y, originalMax.Z))
	createRemainingBox(part,
		Vector3.new(cutMin.X, cutMax.Y, originalMin.Z),
		Vector3.new(cutMax.X, originalMax.Y, originalMax.Z))
	createRemainingBox(part,
		Vector3.new(cutMin.X, cutMin.Y, originalMin.Z),
		Vector3.new(cutMax.X, cutMax.Y, cutMin.Z))
	createRemainingBox(part,
		Vector3.new(cutMin.X, cutMin.Y, cutMax.Z),
		Vector3.new(cutMax.X, cutMax.Y, originalMax.Z))

	part:Destroy()
end


local function createFragment(part, localPoint, center, radius, budget, glass)
	if budget.Remaining <= 0 then
		return false
	end
	budget.Remaining -= 1

	local fragment = Instance.new("Part")
	fragment.Name = "VoxelDebris"
	fragment.Shape = glass and Enum.PartType.Wedge or Enum.PartType.Block
	fragment.Size = glass and Vector3.new(1, 1, 0.18) or Vector3.new(1, 1, 1)
	fragment.Color = part.Color
	fragment.Material = part.Material
	fragment.Transparency = part.Transparency
	fragment.CFrame = part.CFrame
		* CFrame.new(localPoint)
		* CFrame.fromEulerAngles(math.random() * math.pi, math.random() * math.pi, math.random() * math.pi)
	fragment.Anchored = false
	fragment.CanCollide = true
	fragment.CanQuery = false
	fragment.CanTouch = true
	fragment.CastShadow = false
	fragment.Parent = workspace

	local direction = fragment.Position - center
	if direction.Magnitude < 0.01 then
		direction = Vector3.new(math.random(-1, 1), math.random(0, 1), math.random(-1, 1)).Unit
	else
		direction = direction.Unit
	end
	local force = 18 + radius * 6
	fragment:ApplyImpulse(direction * force + Vector3.new(0, force * 0.35, 0))
	-- AssemblyAngularVelocity надёжно задаёт вращение без вызова несуществующего метода.
	fragment.AssemblyAngularVelocity = Vector3.new(
		math.random(-1, 1),
		math.random(-1, 1),
		math.random(-1, 1)
	) * force * 0.08

	task.delay(math.random(6, 8), function()
		if fragment.Parent then
			fragment:Destroy()
		end
	end)
	return true
end


-- Создаёт осколки только внутри локального радиуса с шумом на границе.
local function spawnFragments(part, localCenter, center, radius, budget)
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
				local boundaryNoise = math.random(-0.45, 0.45)
				if inside and distance <= radius + boundaryNoise then
					if createFragment(part, point, center, radius, budget, glass) then
						created += 1
					end
				end
			end
		end
	end

	-- Для очень тонких деталей хотя бы один осколок сохраняет материал и цвет.
	if created == 0 and budget.Remaining > 0 then
		createFragment(part, localCenter, center, radius, budget, glass)
	end
	return created
end


local function carvePart(part, center, radius, budget)
	if not part.Parent or VoxelDestruction.isIndestructible(part) or part.Name == "VoxelDebris" or part.Name == "VoxelEffect" then
		return
	end
	local localCenter = part.CFrame:PointToObjectSpace(center)

	if part.Shape == Enum.PartType.Block then
		local cutMin, cutMax = getCutBounds(part, localCenter, radius)
		if not cutMin then
			return
		end
		spawnFragments(part, localCenter, center, radius, budget)
		carveBlock(part, cutMin, cutMax)
	else
		spawnFragments(part, localCenter, center, radius, budget)
		-- Небольшую не прямоугольную деталь можно удалить целиком,
		-- большая остаётся, пока осколки показывают локальное разрушение.
		if part.Size.Magnitude * 0.5 <= radius then
			part:Destroy()
		end
	end
end


local MAX_STRUCTURAL_PARTS = 30


local function isSupported(part, parts)
	local bottom = part.Position.Y - part.Size.Y * 0.5
	for _, support in ipairs(parts) do
		if support ~= part and support.Anchored and not isPlayerPart(support) then
			local top = support.Position.Y + support.Size.Y * 0.5
			local verticalGap = bottom - top
			local overlapX = math.abs(part.Position.X - support.Position.X) <= (part.Size.X + support.Size.X) * 0.45
			local overlapZ = math.abs(part.Position.Z - support.Position.Z) <= (part.Size.Z + support.Size.Z) * 0.45
			if verticalGap >= -0.6 and verticalGap <= 1.5 and overlapX and overlapZ then
				return true
			end
		end
	end
	return false
end


local function shatterFallingPart(part, startY)
	local connection = nil
	connection = RunService.Heartbeat:Connect(function()
		if not part.Parent then
			connection:Disconnect()
			return
		end
		if part.Position.Y < startY - 1.5 and part.AssemblyLinearVelocity.Y < -4 then
			connection:Disconnect()
			VoxelDestruction.destroyInRadius(part.Position, 2, "Medium", part)
			if part.Parent then
				part:Destroy()
			end
		end
	end)
	task.delay(6, function()
		if connection then
			connection:Disconnect()
		end
	end)
end


local function releasePart(part)
	if not part.Parent or not part.Anchored or VoxelDestruction.isIndestructible(part)
		or part.Name == "VoxelDebris" or part.Name == "VoxelEffect" then
		return
	end
	part.Anchored = false
	part.AssemblyLinearVelocity = part.AssemblyLinearVelocity + Vector3.new(
		math.random(-1, 1),
		0,
		math.random(-1, 1)
	)
	part.AssemblyAngularVelocity = Vector3.new(
		math.random(-1, 1),
		math.random(-1, 1),
		math.random(-1, 1)
	) * 2
	shatterFallingPart(part, part.Position.Y)
end


-- Упрощённая структурная целостность: деталь без опоры снизу теряет Anchored.
local function releaseUnsupportedParts(center, radius)
	local parts = workspace:GetPartBoundsInRadius(center, radius * 2 + 6)
	local released = 0
	for _, part in ipairs(parts) do
		if released >= MAX_STRUCTURAL_PARTS then
			break
		end
		if part.Anchored
			and not VoxelDestruction.isIndestructible(part)
			and part.Name ~= "VoxelDebris"
			and part.Name ~= "VoxelEffect"
			and part.Position.Y > center.Y + 0.5
			and (part.Position - center).Magnitude <= radius * 2 + 6
			and not isSupported(part, parts) then
			releasePart(part)
			released += 1
		end
	end
end


-- Разрушает все подходящие детали в радиусе, начиная с primaryPart.
function VoxelDestruction.destroyInRadius(center, radius, quality, primaryPart)
	local budget = { Remaining = QUALITY_LIMITS[quality] or QUALITY_LIMITS.Medium }
	local processed = {}
	local processedCount = 0

	local function process(part)
		if processedCount >= MAX_PARTS_PER_ACTION or processed[part] then
			return
		end
		if VoxelDestruction.isIndestructible(part) or part.Name == "VoxelDebris" or part.Name == "VoxelEffect" then
			return
		end
		processed[part] = true
		processedCount += 1
		carvePart(part, center, radius, budget)
	end

	-- Сnapshot берём до разрезания, чтобы новые блоки не обрабатывались повторно.
	local partsInRadius = workspace:GetPartBoundsInRadius(center, radius)
	if primaryPart then
		process(primaryPart)
	end
	for _, part in ipairs(partsInRadius) do
		process(part)
	end
	if radius >= 1 then
		releaseUnsupportedParts(center, radius)
	end
end


return VoxelDestruction

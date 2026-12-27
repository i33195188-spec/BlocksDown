-- ServerScriptService -> ModuleScript "VoxelDestruction" (Часть 1/2)
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Debris = game:GetService("Debris")

local VoxelDestruction = {}

local MIN_VOXEL_SIZE = 1.6
local MAX_SCRAPS_PER_HIT = 28
local SCRAP_LIFETIME = 7.5

local IGNORED_NAMES = {
	Baseplate = true,
	Terrain = true,
	PlankPreviewGhost = true,
	SprayPaint = true,
	VoxelScrap = true,
	GlassShard = true,
}

local function isPlayerCharacterPart(part: Instance): boolean
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character and part:IsDescendantOf(plr.Character) then
			return true
		end
	end
	return false
end

local function isProtectedPart(part: Instance?): boolean
	if not part or not part:IsA("BasePart") then
		return true
	end
	if part:IsA("SpawnLocation") or isPlayerCharacterPart(part) then
		return true
	end
	local fullName = string.lower(part:GetFullName())
	return part.Material == Enum.Material.Basalt or string.find(fullName, "basalt", 1, true) ~= nil
end


local function canDestroyPart(part: Instance?): boolean
	if isProtectedPart(part) then return false end
	if not part or not part:IsA("BasePart") then return false end
	if not part.Parent or IGNORED_NAMES[part.Name] then return false end
	if part:IsA("SpawnLocation") or part:IsA("Terrain") then return false end
	if part:GetAttribute("AnchoredPermanent") or part:GetAttribute("IsFoundation") then return false end
	if part.Position.Y - (part.Size.Y * 0.5) <= 0.6 and part.Size.X > 40 and part.Size.Z > 40 then
		return false
	end
	if isPlayerCharacterPart(part) then return false end

	-- Разрушаем всё, что помечено тегом Destructible, либо любые обычные детали построек/стёкла
	if CollectionService:HasTag(part, "Destructible") then
		return true
	end
	if part.Material == Enum.Material.Glass or part.Name == "WoodPlank" or part:GetAttribute("CollapsedPart") then
		return true
	end
	if part.Anchored and part.CanCollide and part.Size.Magnitude < 120 then
		return true
	end
	return false
end

local function playDestructionFX(pos: Vector3, radius: number, isExplosion: boolean, isGlass: boolean)
	local anchor = Instance.new("Part")
	anchor.Name = "DestructionFXAnchor"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Position = pos
	anchor.Parent = workspace
	Debris:AddItem(anchor, 3.5)

	local snd = Instance.new("Sound", anchor)
	if isGlass then
		snd.SoundId = "rbxassetid://9114122625"
		snd.Volume = 0.75
		snd.PlaybackSpeed = 1.65
	elseif isExplosion then
		snd.SoundId = "rbxassetid://165969964"
		snd.Volume = math.clamp(0.65 + radius * 0.04, 0.7, 1.4)
		snd.PlaybackSpeed = math.clamp(1.1 - radius * 0.015, 0.7, 1.1)
	else
		snd.SoundId = "rbxassetid://9114122625"
		snd.Volume = 0.65
		snd.PlaybackSpeed = 0.85
	end
	snd:Play()

	if isExplosion then
		local flash = Instance.new("PointLight", anchor)
		flash.Color = Color3.fromRGB(255, 175, 55)
		flash.Range = math.clamp(radius * 3.5, 14, 55)
		flash.Brightness = 6
		Debris:AddItem(flash, 0.16)

		local firePe = Instance.new("ParticleEmitter", anchor)
		firePe.Color = ColorSequence.new(Color3.fromRGB(255, 225, 110), Color3.fromRGB(235, 75, 20))
		firePe.Size = NumberSequence.new(math.max(1.5, radius * 0.45), math.max(3.5, radius * 1.1))
		firePe.Transparency = NumberSequence.new(0.1, 1)
		firePe.Lifetime = NumberRange.new(0.25, 0.55)
		firePe.Speed = NumberRange.new(radius * 1.8, radius * 4.2)
		firePe.SpreadAngle = Vector2.new(180, 180)
		firePe.LightEmission = 1
		firePe.Enabled = false
		firePe:Emit(math.clamp(math.floor(radius * 4), 14, 48))

		local smokePe = Instance.new("ParticleEmitter", anchor)
		smokePe.Color = ColorSequence.new(Color3.fromRGB(65, 65, 70), Color3.fromRGB(35, 35, 38))
		smokePe.Size = NumberSequence.new(math.max(2.0, radius * 0.6), math.max(5.0, radius * 1.5))
		smokePe.Transparency = NumberSequence.new(0.35, 1)
		smokePe.Lifetime = NumberRange.new(0.8, 1.6)
		smokePe.Speed = NumberRange.new(radius * 0.8, radius * 2.2)
		smokePe.SpreadAngle = Vector2.new(180, 180)
		smokePe.Enabled = false
		smokePe:Emit(math.clamp(math.floor(radius * 3), 10, 36))
	else
		local dustPe = Instance.new("ParticleEmitter", anchor)
		dustPe.Color = ColorSequence.new(isGlass and Color3.fromRGB(215, 240, 255) or Color3.fromRGB(165, 160, 150))
		dustPe.Size = NumberSequence.new(0.6, 1.8)
		dustPe.Transparency = NumberSequence.new(0.3, 1)
		dustPe.Lifetime = NumberRange.new(0.35, 0.7)
		dustPe.Speed = NumberRange.new(5, 14)
		dustPe.SpreadAngle = Vector2.new(180, 180)
		dustPe.Enabled = false
		dustPe:Emit(12)
	end
end
-- ServerScriptService -> ModuleScript "VoxelDestruction" (Часть 2/2)
local function spawnDebrisPiece(cf: CFrame, size: Vector3, color: Color3, mat: Enum.Material, transparency: number, blastPos: Vector3, force: number)
	local piece = Instance.new("Part")
	piece.Name = (mat == Enum.Material.Glass) and "GlassShard" or "VoxelScrap"
	piece.Size = size
	piece.CFrame = cf
	piece.Color = color
	piece.Material = mat
	piece.Transparency = transparency
	piece.Anchored = false
	piece.CanCollide = true
	piece.Parent = workspace

	local diff = piece.Position - blastPos
	local dir = (diff.Magnitude > 0.05) and diff.Unit or Vector3.new(math.random() - 0.5, 0.8, math.random() - 0.5).Unit
	local impulseVec = (dir * force * (0.65 + math.random() * 0.6)) + Vector3.new(0, force * 0.35, 0)

	piece:ApplyImpulse(impulseVec * piece:GetMass())
	piece:ApplyAngularImpulse(Vector3.new(math.random(-18, 18), math.random(-18, 18), math.random(-18, 18)) * piece:GetMass())

	Debris:AddItem(piece, SCRAP_LIFETIME + math.random() * 2.5)
end

-- Деление крупной детали на воксельные блоки вокруг точки удара
local function shatterPartIntoVoxels(part: BasePart, blastPos: Vector3, radius: number, force: number, scrapBudget: { Count: number }): number
	local pSize = part.Size
	local pCF = part.CFrame
	local pColor = part.Color
	local pMat = part.Material
	local pTrans = part.Transparency
	local parentFolder = part.Parent
	local wasTagged = CollectionService:HasTag(part, "Destructible")

	-- Если деталь уже достаточно маленькая — превращаем её целиком в летящий обломок
	if pSize.X <= MIN_VOXEL_SIZE * 1.45 and pSize.Y <= MIN_VOXEL_SIZE * 1.45 and pSize.Z <= MIN_VOXEL_SIZE * 1.45 then
		part:Destroy()
		if scrapBudget.Count < MAX_SCRAPS_PER_HIT then
			scrapBudget.Count += 1
			spawnDebrisPiece(pCF, pSize, pColor, pMat, pTrans, blastPos, force)
		end
		return 1
	end

	-- Вычисляем шаг сетки вокселей (не более 4x4x4 = 64 кусков за раз для стабильного FPS)
	local divX = math.clamp(math.floor(pSize.X / MIN_VOXEL_SIZE), 1, 4)
	local divY = math.clamp(math.floor(pSize.Y / MIN_VOXEL_SIZE), 1, 4)
	local divZ = math.clamp(math.floor(pSize.Z / MIN_VOXEL_SIZE), 1, 4)

	if divX == 1 and divY == 1 and divZ == 1 then
		part:Destroy()
		if scrapBudget.Count < MAX_SCRAPS_PER_HIT then
			scrapBudget.Count += 1
			spawnDebrisPiece(pCF, pSize, pColor, pMat, pTrans, blastPos, force)
		end
		return 1
	end

	local cellSize = Vector3.new(pSize.X / divX, pSize.Y / divY, pSize.Z / divZ)
	local startOffset = Vector3.new(-pSize.X * 0.5 + cellSize.X * 0.5, -pSize.Y * 0.5 + cellSize.Y * 0.5, -pSize.Z * 0.5 + cellSize.Z * 0.5)
	local destroyedCount = 0

	part:Destroy()

	for ix = 0, divX - 1 do
		for iy = 0, divY - 1 do
			for iz = 0, divZ - 1 do
				local localPos = startOffset + Vector3.new(ix * cellSize.X, iy * cellSize.Y, iz * cellSize.Z)
				local worldCF = pCF * CFrame.new(localPos)
				local dist = (worldCF.Position - blastPos).Magnitude

				if dist <= radius * 1.15 then
					destroyedCount += 1
					if scrapBudget.Count < MAX_SCRAPS_PER_HIT and math.random() < 0.75 then
						scrapBudget.Count += 1
						local shardSize = cellSize * (0.72 + math.random() * 0.22)
						spawnDebrisPiece(worldCF, shardSize, pColor, pMat, pTrans, blastPos, force)
					end
				else
					-- Уцелевший воксель остаётся частью постройки
					local block = Instance.new("Part")
					block.Name = "VoxelBlock"
					block.Size = cellSize
					block.CFrame = worldCF
					block.Color = pColor
					block.Material = pMat
					block.Transparency = pTrans
					block.Anchored = true
					block.CanCollide = true
					if wasTagged then
						CollectionService:AddTag(block, "Destructible")
					end
					block.Parent = parentFolder
				end
			end
		end
	end

	return math.max(1, destroyedCount)
end

-- Основная функция разрушения в радиусе
function VoxelDestruction.Destroy(pos: Vector3, radius: number, force: number, isExplosion: boolean?, normal: Vector3?): number
	if _G.IsTimeStopped then
		return 0
	end

	local effectiveRadius = math.max(1.2, radius or 4.0)
	local effectiveForce = force or 45
	local expl = (isExplosion == true)

	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then table.insert(ignore, plr.Character) end
	end
	overlap.FilterDescendantsInstances = ignore

	local partsInBlast = workspace:GetPartBoundsInRadius(pos, effectiveRadius, overlap)
	local totalBroken = 0
	local hitAnyGlass = false
	local scrapBudget = { Count = 0 }

	for _, obj in ipairs(partsInBlast) do
		if canDestroyPart(obj) then
			local part = obj :: BasePart
			if part.Material == Enum.Material.Glass then
				hitAnyGlass = true
			end
			totalBroken += shatterPartIntoVoxels(part, pos, effectiveRadius, effectiveForce, scrapBudget)
		end
	end

	-- Толкаем уже лежащие рядом обломки и бочки ударной волной
	if expl then
		local pushRadius = effectiveRadius * 1.8
		local nearbyDynamic = workspace:GetPartBoundsInRadius(pos, pushRadius, overlap)
		for _, obj in ipairs(nearbyDynamic) do
			if obj:IsA("BasePart") and not obj.Anchored and not isProtectedPart(obj) then
				local diff = obj.Position - pos
				local dist = math.max(1, diff.Magnitude)
				local factor = math.clamp(1 - (dist / pushRadius), 0.15, 1.0)
				obj:ApplyImpulse((diff.Unit + Vector3.new(0, 0.45, 0)).Unit * (effectiveForce * 0.8 * factor) * obj:GetMass())
			end
		end

		-- Отправляем клиентам эффект тряски камеры и красной виньетки
		local fxRemote = ReplicatedStorage:FindFirstChild("TeardownFXRemote")
		if fxRemote and fxRemote:IsA("RemoteEvent") then
			for _, plr in ipairs(Players:GetPlayers()) do
				local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") then
					local shakeRad = math.max(32, effectiveRadius * 3.2)
					if (root.Position - pos).Magnitude <= shakeRad then
						fxRemote:FireClient(plr, "BarrelRagdoll", pos, effectiveForce, shakeRad)
					end
				end
			end
		end
	end

	if totalBroken > 0 or expl then
		playDestructionFX(pos, effectiveRadius, expl, hitAnyGlass and not expl)
	end

	return totalBroken
end

-- Адаптер BLOCKS DOWN: радиус передаётся из Shared.Weapons,
-- основная физика и эффекты остаются в прикреплённом методе Destroy.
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

function VoxelDestruction.destroyInRadius(center, radius, _quality, _primaryPart, kind)
	return VoxelDestruction.Destroy(
		center,
		radius,
		FORCE_BY_KIND[kind] or 45,
		EXPLOSIVE_KINDS[kind] == true,
		nil
	)
end


return VoxelDestruction

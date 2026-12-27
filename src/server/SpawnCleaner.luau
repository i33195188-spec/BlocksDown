-- Очистка стартовой площадки от лишних кубов и обломков до спавна игроков.

local CollectionService = game:GetService("CollectionService")

local SpawnCleaner = {}

local SPAWN_CENTER = Vector3.new(0, 0, 0)
-- Радиус зоны спавна: рыхлые части внутри неё могут блокировать появление игрока.
local SPAWN_CLEAR_RADIUS = 24


local function isSpawnDebris(part)
	if not part:IsA("BasePart") or part.Anchored then
		return false -- якорные части карты не трогаем
	end
	if CollectionService:HasTag(part, "SpawnDebris") then
		return true
	end
	if string.find(string.lower(part.Name), "spawncube") then
		return true
	end
	return (part.Position - SPAWN_CENTER).Magnitude <= SPAWN_CLEAR_RADIUS
end


function SpawnCleaner.run()
	-- Даём карте загрузиться, затем очищаем зону спавна от рыхлых кубов.
	workspace:WaitForChild("Baseplate", 5)
	for _, descendant in ipairs(workspace:GetDescendants()) do
		if isSpawnDebris(descendant) then
			descendant:Destroy()
		end
	end

	-- Удаляем обломки с тегом SpawnDebris, которые появятся на карте позже.
	CollectionService:GetTagSignal("SpawnDebris"):Connect(function(part)
		if part and part:IsA("BasePart") then
			part:Destroy()
		end
	end)
end


return SpawnCleaner

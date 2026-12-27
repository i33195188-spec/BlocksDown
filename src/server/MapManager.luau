-- Серверный менеджер карт "BLOCKS DOWN".
-- Карты хранятся в ServerStorage.Map и не удаляются Rojo-безопасной настройкой.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local MapManager = {}

local mapFolder = nil
local previewFolder = nil
local initialized = false


local function ensureFolder(parent, name)
	local folder = parent:FindFirstChild(name)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = parent
	end
	return folder
end


local function isMapContainer(instance)
	return instance:IsA("Model") or instance:IsA("Folder")
end


local function getThumbnail(map)
	local success, value = pcall(function()
		return map:GetAttribute("ThumbnailId")
	end)
	if not success or value == nil then
		return nil
	end
	if type(value) == "number" then
		return tostring(value)
	end
	if type(value) == "string" and value ~= "" then
		return value
	end
	return nil
end


local function stripScripts(model)
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("Script") or descendant:IsA("LocalScript") then
			descendant:Destroy()
		end
	end
end


-- Превью создаётся как Model, даже если исходная карта — Folder.
local function createPreview(map)
	local preview
	if map:IsA("Model") then
		preview = map:Clone()
	else
		preview = Instance.new("Model")
		for _, child in ipairs(map:GetChildren()) do
			if not child:IsA("Script") and not child:IsA("LocalScript") then
				child:Clone().Parent = preview
			end
		end
	end
	preview.Name = map.Name
	stripScripts(preview)
	for _, descendant in ipairs(preview:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
		end
	end
	return preview
end


local function refreshPreviews()
	if not mapFolder or not previewFolder then
		return
	end
	for _, map in ipairs(mapFolder:GetChildren()) do
		if isMapContainer(map) and not getThumbnail(map) and not previewFolder:FindFirstChild(map.Name) then
			local success, preview = pcall(createPreview, map)
			if success and preview then
				preview.Parent = previewFolder
			end
		end
	end
end


local function getMaps()
	refreshPreviews()
	local result = {}
	for _, map in ipairs(mapFolder:GetChildren()) do
		if isMapContainer(map) then
			table.insert(result, {
				Name = map.Name,
				ThumbnailId = getThumbnail(map),
			})
		end
	end
	return result
end


local function findSpawn(root)
	if root:IsA("SpawnLocation") then
		return root
	end
	for _, descendant in ipairs(root:GetDescendants()) do
		if descendant:IsA("SpawnLocation") then
			return descendant
		end
	end
	return nil
end


local function teleportToCharacter(character, spawn)
	local root = character:FindFirstChild("HumanoidRootPart")
	if root then
		root.CFrame = spawn.CFrame * CFrame.new(0, 3, 0)
	end
end


local function teleportPlayer(player, spawn)
	if not spawn then
		return
	end
	local character = player.Character
	if character then
		teleportToCharacter(character, spawn)
		return
	end

	local connection = nil
	connection = player.CharacterAdded:Connect(function(newCharacter)
		if connection then
			connection:Disconnect()
		end
		teleportToCharacter(newCharacter, spawn)
	end)
	pcall(function()
		player:LoadCharacter()
	end)
end


local function selectMap(player, mapName)
	if type(mapName) ~= "string" then
		return
	end
	local map = mapFolder:FindFirstChild(mapName)
	if not map or not isMapContainer(map) then
		return
	end

	local previousMap = workspace:FindFirstChild("ActiveMap")
	if previousMap then
		previousMap:Destroy()
	end
	local activeMap = Instance.new("Folder")
	activeMap.Name = "ActiveMap"
	activeMap.Parent = workspace

	local clone = map:Clone()
	clone.Name = map.Name
	clone.Parent = activeMap
	-- VoxelDestruction применяет правила ко всем клонированным частям:
	-- SpawnLocation, персонажи и Basalt остаются неуязвимыми.

	teleportPlayer(player, findSpawn(clone))
end


function MapManager.setup()
	if initialized then
		return
	end
	mapFolder = ensureFolder(ServerStorage, "Map")
	previewFolder = ensureFolder(ReplicatedStorage, "MapPreviews")
	local remotes = ensureFolder(ReplicatedStorage, "BlocksDownRemotes")

	local mapList = remotes:FindFirstChild("MapList")
	if not mapList then
		mapList = Instance.new("RemoteFunction")
		mapList.Name = "MapList"
		mapList.Parent = remotes
	end
	mapList.OnServerInvoke = function()
		return getMaps()
	end

	local selectMapEvent = remotes:FindFirstChild("SelectMap")
	if not selectMapEvent then
		selectMapEvent = Instance.new("RemoteEvent")
		selectMapEvent.Name = "SelectMap"
		selectMapEvent.Parent = remotes
	end
	selectMapEvent.OnServerEvent:Connect(selectMap)

	-- Превью готовятся асинхронно, не блокируя создание RemoteEvent.
	task.spawn(refreshPreviews)
	initialized = true
end


return MapManager

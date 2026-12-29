-- Серверный учёт и фоновый трекер достижений "BLOCKS DOWN".
-- Прогресс хранится в памяти текущего сервера и не требует внешнего DataStore.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AchievementsData = require(ReplicatedStorage.Shared.AchievementsData)

local AchievementManager = {}

local playerData = {}
local remotes = nil
local initialized = false
local trackerAccumulator = 0


local function ensureRemotes()
	if remotes then
		return remotes
	end
	local folder = ReplicatedStorage:FindFirstChild("BlocksDownRemotes")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "BlocksDownRemotes"
		folder.Parent = ReplicatedStorage
	end

	local function ensureInstance(name, className)
		local instance = folder:FindFirstChild(name)
		if not instance then
			instance = Instance.new(className)
			instance.Name = name
			instance.Parent = folder
		end
		return instance
	end

	remotes = {
		List = ensureInstance("AchievementList", "RemoteFunction"),
		Unlocked = ensureInstance("AchievementUnlocked", "RemoteEvent"),
		Progress = ensureInstance("AchievementProgress", "RemoteEvent"),
	}
	return remotes
end


local function getPlayerData(player)
	local data = playerData[player]
	if not data then
		data = {
			Stats = {},
			Unlocked = {},
			VisitedMaps = {},
		}
		playerData[player] = data
	end
	return data
end


local function getProgress(player)
	local data = getPlayerData(player)
	local unlockedList = {}
	for id in pairs(data.Unlocked) do
		table.insert(unlockedList, id)
	end
	return {
		Total = AchievementsData.Total,
		UnlockedCount = #unlockedList,
		Unlocked = unlockedList,
		Stats = data.Stats,
	}
end


local function sendProgress(player)
	local events = ensureRemotes()
	events.Progress:FireClient(player, getProgress(player))
end


local function unlock(player, data, achievement)
	if data.Unlocked[achievement.Id] then
		return
	end
	data.Unlocked[achievement.Id] = true
	local events = ensureRemotes()
	events.Unlocked:FireClient(player, achievement)
	sendProgress(player)
end


-- Проверяет все условия, а не только достижения с именем последнего события.
local function checkPlayer(player)
	local data = playerData[player]
	if not data then
		return
	end
	for _, achievement in ipairs(AchievementsData.Achievements) do
		local value = data.Stats[achievement.Metric] or 0
		if value >= achievement.Target then
			unlock(player, data, achievement)
		end
	end
end


-- Записывает событие и мгновенно проверяет условия достижений.
function AchievementManager.record(player, eventName, amount, metadata)
	if not player or type(eventName) ~= "string" then
		return
	end
	amount = tonumber(amount) or 0
	if amount <= 0 then
		return
	end
	metadata = type(metadata) == "table" and metadata or {}
	local data = getPlayerData(player)

	if eventName == "MapVisit" and type(metadata.MapName) == "string" then
		if not data.VisitedMaps[metadata.MapName] then
			data.VisitedMaps[metadata.MapName] = true
			data.VisitedMapCount = (data.VisitedMapCount or 0) + 1
			data.Stats.MapVisit = data.VisitedMapCount
		end
	else
		data.Stats[eventName] = (data.Stats[eventName] or 0) + amount
	end

	checkPlayer(player)
	return data.Stats[eventName] or 0
end


function AchievementManager.check(player)
	checkPlayer(player)
end


function AchievementManager.getProgress(player)
	return getProgress(player)
end


function AchievementManager.setup()
	if initialized then
		return
	end
	initialized = true
	local events = ensureRemotes()
	events.List.OnServerInvoke = function(player)
		return getProgress(player)
	end

	for _, player in ipairs(Players:GetPlayers()) do
		getPlayerData(player)
	end
	Players.PlayerAdded:Connect(function(player)
		getPlayerData(player)
		checkPlayer(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		playerData[player] = nil
	end)

	-- Фоновая страховка для событий, изменивших статистику вне record().
	RunService.Heartbeat:Connect(function(deltaTime)
		trackerAccumulator += deltaTime
		if trackerAccumulator < 0.25 then
			return
		end
		trackerAccumulator = 0
		for _, player in ipairs(Players:GetPlayers()) do
			checkPlayer(player)
		end
	end)
end


return AchievementManager

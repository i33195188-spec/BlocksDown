-- Серверный учёт достижений.
-- Прогресс хранится в памяти текущего сервера и не требует внешнего DataStore.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AchievementsData = require(ReplicatedStorage.Shared.AchievementsData)

local AchievementManager = {}

local playerData = {}
local achievementsByEvent = {}
local remotes = nil
local initialized = false

for _, achievement in ipairs(AchievementsData.Achievements) do
	local list = achievementsByEvent[achievement.Event]
	if not list then
		list = {}
		achievementsByEvent[achievement.Event] = list
	end
	table.insert(list, achievement)
end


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


-- Записывает событие и открывает все достижения, порог которых достигнут.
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

	for _, achievement in ipairs(achievementsByEvent[eventName] or {}) do
		local value = data.Stats[achievement.Metric] or 0
		if value >= achievement.Target then
			unlock(player, data, achievement)
		end
	end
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

	Players.PlayerRemoving:Connect(function(player)
		playerData[player] = nil
	end)
end


return AchievementManager

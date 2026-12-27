-- Глобальное замедление и остановка времени.
-- Скорости динамических частей сохраняются до изменения времени и восстанавливаются при возврате.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AchievementManager = require(script.Parent.AchievementManager)
local NPCManager = require(script.Parent.NPCManager)

local TimeManager = {}

local timeRemote = nil
local initialized = false
local baseGravity = workspace.Gravity
local currentScale = 1
local previousScale = 1
local stopped = false
local partStates = {}
local scanAccumulator = 0


local function ensureRemote()
	if timeRemote then
		return timeRemote
	end
	local folder = ReplicatedStorage:FindFirstChild("BlocksDownRemotes")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "BlocksDownRemotes"
		folder.Parent = ReplicatedStorage
	end
	timeRemote = folder:FindFirstChild("TimeState")
	if not timeRemote then
		timeRemote = Instance.new("RemoteEvent")
		timeRemote.Name = "TimeState"
		timeRemote.Parent = folder
	end
	return timeRemote
end


local function isPlayerPart(part)
	local ancestor = part.Parent
	while ancestor do
		if ancestor:IsA("Model") and Players:GetPlayerFromCharacter(ancestor) ~= nil then
			return true
		end
		ancestor = ancestor.Parent
	end
	return false
end


local function isNpcPart(part)
	local ancestor = part.Parent
	while ancestor do
		if ancestor:IsA("Model") and ancestor:GetAttribute("Npc") == true then
			return true
		end
		ancestor = ancestor.Parent
	end
	return false
end


local function shouldAffect(part)
	if not part:IsA("BasePart") or part.Anchored then
		return false
	end
	if part:GetAttribute("NoTimeControl") or isPlayerPart(part) or isNpcPart(part) then
		return false
	end
	return true
end


local function saveAndApply(part)
	if (not stopped and currentScale >= 1) or not part.Parent or partStates[part] or not shouldAffect(part) then
		return
	end
	local state = {
		Linear = part.AssemblyLinearVelocity,
		Angular = part.AssemblyAngularVelocity,
	}
	partStates[part] = state
	if stopped then
		part.AssemblyLinearVelocity = Vector3.zero
		part.AssemblyAngularVelocity = Vector3.zero
		part.Anchored = true
	elseif currentScale < 1 then
		part.AssemblyLinearVelocity = state.Linear * currentScale
		part.AssemblyAngularVelocity = state.Angular * currentScale
	end
end


local function restorePart(part)
	local state = partStates[part]
	if not state then
		return
	end
	partStates[part] = nil
	if not part.Parent then
		return
	end
	part.Anchored = false
	part.AssemblyLinearVelocity = state.Linear
	part.AssemblyAngularVelocity = state.Angular
end


local function restoreAll()
	for part in pairs(partStates) do
		restorePart(part)
	end
end


local function broadcast()
	ensureRemote():FireAllClients({
		Scale = currentScale,
		Stopped = stopped,
	})
end


local function applyState()
	restoreAll()
	-- Во время полной остановки игрок остаётся управляемым, а мир замирает.
	workspace.Gravity = stopped and baseGravity or baseGravity * currentScale
	for _, descendant in ipairs(workspace:GetDescendants()) do
		saveAndApply(descendant)
	end
	NPCManager.setTimeState(stopped, currentScale)
	broadcast()
end


local function notifyTimeEvent(player, kind)
	if not player then
		return
	end
	if kind == "SlowMo" then
		AchievementManager.record(player, "SlowMo", 1)
	elseif kind == "TimeStop" then
		AchievementManager.record(player, "TimeStop", 1)
	end
	NPCManager.notify(kind, nil, player)
end


function TimeManager.toggleSlowMo(player)
	local enabled = false
	if stopped then
		stopped = false
		currentScale = previousScale == 0.25 and 0.25 or 1
	else
		currentScale = currentScale == 0.25 and 1 or 0.25
		enabled = currentScale == 0.25
	end
	previousScale = currentScale
	applyState()
	if enabled then
		notifyTimeEvent(player, "SlowMo")
	end
end


function TimeManager.toggleTimeStop(player)
	if stopped then
		stopped = false
		currentScale = previousScale or 1
	else
		previousScale = currentScale
		stopped = true
	end
	applyState()
	if stopped then
		notifyTimeEvent(player, "TimeStop")
	end
end


function TimeManager.reset()
	currentScale = 1
	previousScale = 1
	stopped = false
	applyState()
end


function TimeManager.getState()
	return {
		Scale = currentScale,
		Stopped = stopped,
	}
end


function TimeManager.isTimeStopped()
	return stopped
end


function TimeManager.sendState(player)
	ensureRemote():FireClient(player, TimeManager.getState())
end


function TimeManager.setup()
	if initialized then
		return
	end
	initialized = true
	ensureRemote()

	workspace.DescendantAdded:Connect(function(instance)
		if stopped or currentScale < 1 then
			task.defer(saveAndApply, instance)
		end
	end)

	RunService.Heartbeat:Connect(function(deltaTime)
		if not stopped and currentScale >= 1 then
			return
		end
		scanAccumulator += deltaTime
		if scanAccumulator < 0.25 then
			return
		end
		scanAccumulator = 0
		for part in pairs(partStates) do
			if not part.Parent then
				partStates[part] = nil
			end
		end
		for _, descendant in ipairs(workspace:GetDescendants()) do
			saveAndApply(descendant)
			if stopped and partStates[descendant] and descendant.Parent then
				descendant.Anchored = true
				descendant.AssemblyLinearVelocity = Vector3.zero
				descendant.AssemblyAngularVelocity = Vector3.zero
			end
		end
	end)

	Players.PlayerAdded:Connect(function(player)
		TimeManager.sendState(player)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		TimeManager.sendState(player)
	end
end


return TimeManager

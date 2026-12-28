-- Точка входа серверной части "BLOCKS DOWN" (Rojo: src/server -> ServerScriptService).

local Players = game:GetService("Players")
Players.CharacterAutoLoads = false

-- На старте сервера игроки находятся в меню и не должны падать или умирать.
for _, player in ipairs(Players:GetPlayers()) do
	local character = player.Character
	if character then
		local success = pcall(function()
			player.Character = nil
		end)
		if not success then
			character:Destroy()
		end
	end
end


local function requireServerModule(name)
	local module = script:FindFirstChild(name)
	if not module and script.Parent then
		module = script.Parent:FindFirstChild(name)
	end
	if not module and script.Parent then
		local serverContainer = script.Parent:FindFirstChild("Server")
		if serverContainer then
			module = serverContainer:FindFirstChild(name)
		end
	end
	return require(module)
end

local AchievementManager = requireServerModule("AchievementManager")
AchievementManager.setup()

local NPCManager = requireServerModule("NPCManager")
NPCManager.setup()

local TimeManager = requireServerModule("TimeManager")
TimeManager.setup()

local GameplayManager = requireServerModule("GameplayManager")
GameplayManager.setup()

local DestructionEngine = requireServerModule("DestructionEngine")

-- RemoteEvent создаётся до загрузки остальных серверных модулей.
DestructionEngine.setup()

local WeatherManager = requireServerModule("WeatherManager")
WeatherManager.setup()

local FallImpactManager = requireServerModule("FallImpactManager")
FallImpactManager.setup()

local MapManager = requireServerModule("MapManager")
MapManager.setup()

local SpawnCleaner = requireServerModule("SpawnCleaner")
SpawnCleaner.run()

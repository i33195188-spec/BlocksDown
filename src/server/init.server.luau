-- Точка входа серверной части "BLOCKS DOWN" (Rojo: src/server -> ServerScriptService).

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

local DestructionEngine = requireServerModule("DestructionEngine")

-- RemoteEvent создаётся до загрузки остальных серверных модулей.
DestructionEngine.setup()

local MapManager = requireServerModule("MapManager")
MapManager.setup()

local SpawnCleaner = requireServerModule("SpawnCleaner")
SpawnCleaner.run()

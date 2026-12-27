-- Точка входа серверной части "BLOCKS DOWN" (Rojo: src/server -> ServerScriptService).

local DestructionEngine = require(script.DestructionEngine)

-- RemoteEvent создаётся до загрузки остальных серверных модулей.
DestructionEngine.setup()

local SpawnCleaner = require(script.SpawnCleaner)
SpawnCleaner.run()

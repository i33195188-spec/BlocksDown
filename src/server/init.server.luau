-- Точка входа серверной части "BLOCKS DOWN" (Rojo: src/server -> ServerScriptService).

local DestructionEngine = require(script.DestructionEngine)
local SpawnCleaner = require(script.SpawnCleaner)

-- RemoteEvent создаётся до запуска клиентского контроллера инструментов.
DestructionEngine.setup()
SpawnCleaner.run()

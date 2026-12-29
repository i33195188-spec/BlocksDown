-- Клиентский контроллер инструментов.
-- Отвечает за ввод, выбор слота, отправку действий на сервер и анимации viewmodel.
-- Сервер самостоятельно выполняет raycast и проверяет все разрушения.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Hotbar = require(script.Parent.Hotbar)
local ViewModel = require(script.Parent.ViewModel)
local WeatherHotbar = require(script.Parent.WeatherHotbar)
local WeatherEffects = require(script.Parent.WeatherEffects)

local WeaponController = {}

local player = nil
local settings = nil
local cameraController = nil
local hotbar = nil
local weatherHotbar = nil
local weatherEffects = nil
local weatherActive = false
local actionRemote = nil
local enabled = false
local selected = 1
local triggerHeld = false
local lastUsed = {}
local weapons = nil
local hud = nil
local targetUpdateElapsed = 0

local KEY_TO_SLOT = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
}


local function getAimHit(camera, range)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignored = {}
	if player and player.Character then
		table.insert(ignored, player.Character)
	end
	params.FilterDescendantsInstances = ignored
	return workspace:Raycast(camera.CFrame.Position, camera.CFrame.LookVector * range, params)
end


local function isDestructibleAimPart(part)
	if not part or not part:IsA("BasePart") then
		return false
	end
	if part:IsA("SpawnLocation") or part.Material == Enum.Material.Basalt then
		return false
	end
	if part.Size.X > 60 and part.Size.Z > 60 and part.Size.Y <= 4
		and part.Position.Y - part.Size.Y * 0.5 <= 2 then
		return false
	end

	local current = part
	while current do
		if current:GetAttribute("Indestructible")
			or current:GetAttribute("Npc")
			or current:GetAttribute("NpcSpawnPosition") then
			return false
		end
		if current:IsA("Model") and Players:GetPlayerFromCharacter(current) then
			return false
		end
		local currentName = current.Name
		local normalizedName = string.lower(currentName)
		if string.find(normalizedName, "basalt", 1, true)
			or string.find(normalizedName, "базальт", 1, true)
			or string.find(currentName, "Базальт", 1, true) then
			return false
		end
		current = current.Parent
	end

	local partName = string.lower(part.Name)
	return partName ~= "glassshard"
		and partName ~= "voxelscrap"
		and partName ~= "voxeldebris"
		and partName ~= "debris"
end


local function updateCrosshairTarget()
	if not hud or not hud.setCrosshairTargeting then
		return
	end
	local definition = weapons and weapons[selected]
	local canAim = enabled and (weatherActive or (definition
		and (definition.Kind == "Melee" or definition.Kind == "Burner" or definition.Kind == "Rocket")))
	if not canAim then
		hud.setCrosshairTargeting(false)
		return
	end

	local camera = workspace.CurrentCamera
	local range = weatherActive and 120 or (definition and definition.Range or 10)
	local hit = camera and getAimHit(camera, range) or nil
	hud.setCrosshairTargeting(hit ~= nil and isDestructibleAimPart(hit.Instance))
end


local function useWeapon(altClick)
	if not enabled or not actionRemote or not weapons then
		return
	end
	local definition = weapons[selected]
	local camera = workspace.CurrentCamera
	if not definition or not camera then
		return
	end

	if weatherActive then
		local now = os.clock()
		if lastUsed.weather and now - lastUsed.weather < 1 then
			return
		end
		-- Клиентская проверка только убирает пустые выстрелы; сервер выполняет свой raycast.
		local hit = getAimHit(camera, 120)
		if not hit or not weatherEffects then
			return
		end
		if weatherEffects.strike(camera.CFrame.LookVector) then
			lastUsed.weather = now
			if hud and hud.pulseCrosshair then
				hud.pulseCrosshair()
			end
		end
		return
	end

	local payload = {
		Weapon = selected,
		Direction = camera.CFrame.LookVector,
		Quality = settings.DebrisQuality,
		AltClick = altClick,
	}

	if definition.Kind == "C4" then
		if altClick then
			-- ПКМ детонирует все установленные заряды игрока.
			payload.Command = "DetonateC4"
			payload.C4Action = "DetonateC4"
		else
			-- ЛКМ отправляет серверу точную точку, нормаль и деталь попадания.
			local hit = getAimHit(camera, definition.Range)
			if not hit then
				return
			end
			payload.C4Action = "Install"
			payload.HitPosition = hit.Position
			payload.HitNormal = hit.Normal
			payload.HitPart = hit.Instance
		end
	end

	local now = os.clock()
	if lastUsed[selected] and now - lastUsed[selected] < definition.Cooldown then
		return
	end
	lastUsed[selected] = now

	actionRemote:FireServer(payload)
	ViewModel.playAction(selected)
	if cameraController and cameraController.addFovKick then
		cameraController.addFovKick(definition.Kind == "Rocket" and 3.5 or 1.2)
	end
	if hud and hud.pulseCrosshair then
		hud.pulseCrosshair()
	end

	if cameraController and definition.Kind == "Melee" then
		cameraController.addShake(0.45, 0.18)
	elseif cameraController and cameraController.addShake then
		cameraController.addShake(definition.Kind == "Rocket" and 0.9 or 0.3, 0.2)
	end
end


local function setWeatherMode(value)
	weatherActive = value == true
	triggerHeld = false
	if weatherHotbar then
		weatherHotbar.setActive(weatherActive)
	end
	ViewModel.setWeatherMode(weatherActive)
	if weatherActive and hud and hud.setCrosshairTargeting then
		hud.setCrosshairTargeting(false)
	end
end


function WeaponController.create(dependencies)
	player = dependencies.player
	settings = dependencies.settings
	cameraController = dependencies.camera
	hud = dependencies.hud
	weapons = require(ReplicatedStorage.Shared.Weapons)

	ViewModel.initialize(player)
	weatherEffects = WeatherEffects.create(player, cameraController)
	local playerGui = player:WaitForChild("PlayerGui")
	weatherHotbar = WeatherHotbar.create(playerGui, setWeatherMode)
	hotbar = Hotbar.create(playerGui, function(index)
		setWeatherMode(false)
		selected = index
		ViewModel.setWeapon(index)
	end)
	ViewModel.setWeapon(selected)

	-- Ограниченное ожидание не даёт Infinite yield, если сервер ещё не запустился.
	task.spawn(function()
		for _ = 1, 30 do
			local remotes = ReplicatedStorage:WaitForChild("BlocksDownRemotes", 1)
			if remotes then
				actionRemote = remotes:WaitForChild("ToolAction", 1)
				if actionRemote then
					return
				end
			end
			task.wait(0.5)
		end
	end)

	-- Сервер передаёт силу тряски с учётом дистанции до эпицентра.
	task.spawn(function()
		for _ = 1, 30 do
			local remotes = ReplicatedStorage:FindFirstChild("BlocksDownRemotes")
			local explosionRemote = remotes and remotes:FindFirstChild("ExplosionFX")
			if explosionRemote then
				explosionRemote.OnClientEvent:Connect(function(_position, strength)
					if cameraController and typeof(strength) == "number" then
						local clampedStrength = math.clamp(strength, 0.1, 1.5)
						cameraController.addShake(clampedStrength, 0.2 + clampedStrength * 0.35)
						if cameraController.addFovKick then
							cameraController.addFovKick(clampedStrength * 2)
						end
						if clampedStrength > 0.7 and cameraController.addHitstop then
							cameraController.addHitstop(0.035)
						end
					end
				end)
				return
			end
			task.wait(0.5)
		end
	end)

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not enabled then
			return
		end

		-- Детонацию не фильтруем по gameProcessed: ПКМ и F должны работать всегда.
		local isC4Detonation = input.UserInputType == Enum.UserInputType.MouseButton2
		if input.KeyCode == Enum.KeyCode.F then
			isC4Detonation = true
		end
		if isC4Detonation then
			if actionRemote then
				actionRemote:FireServer({
					Command = "DetonateC4",
					C4Action = "DetonateC4",
					Quality = settings and settings.DebrisQuality or "Medium",
				})
			end
			if hud and hud.pulseCrosshair then
				hud.pulseCrosshair()
			end
			local definition = weapons and weapons[selected]
			if definition and definition.Kind == "C4" then
				ViewModel.playAction(selected)
			end
			return
		end

		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Six then
			setWeatherMode(not weatherActive)
			return
		end
		local slot = KEY_TO_SLOT[input.KeyCode]
		if slot then
			hotbar.select(slot)
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			triggerHeld = true
			useWeapon(false)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			triggerHeld = false
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not enabled or input.UserInputType ~= Enum.UserInputType.MouseWheel then
			return
		end
		setWeatherMode(false)
		local direction = input.Position.Z > 0 and -1 or 1
		local nextSlot = ((selected - 1 + direction) % #weapons) + 1
		hotbar.select(nextSlot)
	end)

	-- Горелка работает как непрерывный поток, прицел обновляет aim не чаще 12 раз в секунду.
	RunService.Heartbeat:Connect(function(deltaTime)
		if not enabled then
			return
		end
		targetUpdateElapsed += deltaTime
		if targetUpdateElapsed >= 0.08 then
			targetUpdateElapsed = 0
			updateCrosshairTarget()
		end
		if triggerHeld and not weatherActive and selected == 3 then
			useWeapon(false)
		end
	end)

	return {
		setEnabled = function(value)
			enabled = value == true
			triggerHeld = false
			setWeatherMode(false)
			if not enabled and hud and hud.setCrosshairTargeting then
				hud.setCrosshairTargeting(false)
			end
			hotbar.setVisible(enabled)
			weatherHotbar.setVisible(enabled)
			ViewModel.setEnabled(enabled)
			if enabled then
				ViewModel.setWeapon(selected)
			end
		end,
		isWeatherActive = function()
			return weatherActive
		end,
	}
end


return WeaponController

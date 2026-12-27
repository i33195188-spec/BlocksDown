-- Клиентский контроллер инструментов.
-- Отвечает за ввод, выбор слота, отправку действий на сервер и анимации viewmodel.
-- Сервер самостоятельно выполняет raycast и проверяет все разрушения.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Hotbar = require(script.Parent.Hotbar)
local ViewModel = require(script.Parent.ViewModel)

local WeaponController = {}

local player = nil
local settings = nil
local cameraController = nil
local hotbar = nil
local actionRemote = nil
local enabled = false
local selected = 1
local triggerHeld = false
local reloading = false
local lastUsed = {}
local weapons = nil

local KEY_TO_SLOT = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.Eight] = 8,
	[Enum.KeyCode.Nine] = 9,
}


local function useWeapon(altClick)
	if not enabled or reloading or not actionRemote or not weapons then
		return
	end
	local definition = weapons[selected]
	if not definition then
		return
	end
	-- C4 управляется только правой кнопкой: первая установка, следующая — взрыв.
	if definition.Kind == "C4" and not altClick then
		return
	end

	local now = os.clock()
	if lastUsed[selected] and now - lastUsed[selected] < definition.Cooldown then
		return
	end
	lastUsed[selected] = now

	actionRemote:FireServer({
		Weapon = selected,
		Direction = workspace.CurrentCamera.CFrame.LookVector,
		Quality = settings.DebrisQuality,
		AltClick = altClick,
	})
	ViewModel.playAction(selected)

	if cameraController then
		if definition.Kind == "Melee" then
			cameraController.addShake(0.45, 0.18)
		elseif definition.Kind == "Shotgun" then
			cameraController.addShake(0.8, 0.25)
		elseif definition.Kind == "Rocket" then
			cameraController.addShake(1.2, 0.4)
		end
	end
end


local function reloadWeapon()
	if not enabled or reloading then
		return
	end
	if selected ~= 5 and selected ~= 6 then
		return
	end
	reloading = true
	ViewModel.playReload()
	task.delay(0.8, function()
		reloading = false
	end)
end


function WeaponController.create(dependencies)
	player = dependencies.player
	settings = dependencies.settings
	cameraController = dependencies.camera
	weapons = require(ReplicatedStorage.Shared.Weapons)

	ViewModel.initialize(player)
	hotbar = Hotbar.create(player:WaitForChild("PlayerGui"), function(index)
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

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or not enabled then
			return
		end
		local slot = KEY_TO_SLOT[input.KeyCode]
		if slot then
			hotbar.select(slot)
			return
		end
		if input.KeyCode == Enum.KeyCode.R then
			reloadWeapon()
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			triggerHeld = true
			useWeapon(false)
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			useWeapon(true)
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
		local direction = input.Position.Z > 0 and -1 or 1
		local nextSlot = ((selected - 1 + direction) % #weapons) + 1
		hotbar.select(nextSlot)
	end)

	-- Горелка работает как непрерывный поток, остальные инструменты — по клику.
	RunService.Heartbeat:Connect(function()
		if enabled and triggerHeld and selected == 3 then
			useWeapon(false)
		end
	end)

	return {
		setEnabled = function(value)
			enabled = value
			triggerHeld = false
			hotbar.setVisible(value)
			ViewModel.setEnabled(value)
			if value then
				ViewModel.setWeapon(selected)
			end
		end,
	}
end


return WeaponController

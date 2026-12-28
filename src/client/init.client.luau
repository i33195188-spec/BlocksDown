-- Точка входа клиентской части "BLOCKS DOWN" (Rojo: src/client -> StarterPlayerScripts).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

local CameraController = require(script.CameraController)
local UiManager = require(script.UiManager)
local WeaponController = require(script.WeaponController)
local GameHud = require(script.GameHud)
local MovementController = require(script.MovementController)

local settings = require(ReplicatedStorage.Shared.Settings)

local player = Players.LocalPlayer

-- Стандартный рюкзак Roblox заменён хотбаром из 5 слотов и отдельной панелью погоды.
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end)
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
end)
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Crosshair, false)
end)

CameraController.initialize(player, settings)
local gameHud = GameHud.create(player)
local weaponController = WeaponController.create({
	player = player,
	settings = settings,
	camera = CameraController,
	hud = gameHud,
})
local movementController = MovementController.create({
	player = player,
	settings = settings,
	camera = CameraController,
	hud = gameHud,
})
local uiManager = UiManager.create({
	player = player,
	camera = CameraController,
	settings = settings,
	weapons = weaponController,
	hud = gameHud,
	movement = movementController,
})
gameHud.setHandlers({
	onCursor = function(free)
		movementController.setCursorFree(free)
	end,
	onSettings = function()
		uiManager.openSettings()
	end,
})

-- Пока открыто меню — плавный облет карты.
CameraController.enterOrbit()

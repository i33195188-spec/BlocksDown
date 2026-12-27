-- Точка входа клиентской части "BLOCKS DOWN" (Rojo: src/client -> StarterPlayerScripts).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

local CameraController = require(script.CameraController)
local UiManager = require(script.UiManager)
local WeaponController = require(script.WeaponController)

local settings = require(ReplicatedStorage.Shared.Settings)

local player = Players.LocalPlayer

-- Стандартный рюкзак Roblox заменён кастомным хотбаром из 9 слотов.
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end)

CameraController.initialize(player, settings)
local weaponController = WeaponController.create({
	player = player,
	settings = settings,
	camera = CameraController,
})
UiManager.create({
	player = player,
	camera = CameraController,
	settings = settings,
	weapons = weaponController,
})

-- Пока открыто меню — плавный облет карты.
CameraController.enterOrbit()

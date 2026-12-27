-- Точка входа клиентской части "BLOCKS DOWN" (Rojo: src/client -> StarterPlayerScripts).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local CameraController = require(script.CameraController)
local UiManager = require(script.UiManager)

local settings = require(ReplicatedStorage.Shared.Settings)

local player = Players.LocalPlayer

CameraController.initialize(player, settings)
UiManager.create({
	player = player,
	camera = CameraController,
	settings = settings,
})

-- Пока открыто меню — плавный облет карты.
CameraController.enterOrbit()

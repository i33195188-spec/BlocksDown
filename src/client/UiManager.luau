-- Полная пересборка интерфейса "BLOCKS DOWN": меню, настройки, статус и горячие клавиши.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Atmosphere = require(script.Parent.Atmosphere)
local MapSelector = require(script.Parent.MapSelector)
local WelcomeWindow = require(script.Parent.WelcomeWindow)
local Theme = require(script.Parent.Theme)
local Components = require(script.Parent.Components)
local MenuShowcase = require(script.Parent.MenuShowcase)

local UiManager = {}


function UiManager.create(dependencies)
	local player = dependencies.player
	local camera = dependencies.camera
	local settings = dependencies.settings
	local hud = dependencies.hud
	local movement = dependencies.movement

	local playerGui = player:WaitForChild("PlayerGui")

	-- Затемнение и сканлайны живут в отдельном нижнем слое, а не поверх кнопок.
	local atmosphereScreenGui = Instance.new("ScreenGui")
	atmosphereScreenGui.Name = "BlocksDownAtmosphere"
	atmosphereScreenGui.ResetOnSpawn = false
	atmosphereScreenGui.IgnoreGuiInset = true
	atmosphereScreenGui.DisplayOrder = 1
	atmosphereScreenGui.Parent = playerGui

	-- Меню, окна и HUD используют один верхний DisplayOrder.
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "BlocksDownInterface"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 10
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local modalCursorUnlocker = Instance.new("TextButton")
	modalCursorUnlocker.Name = "ModalCursorUnlocker"
	modalCursorUnlocker.Size = UDim2.new(0, 0, 0, 0)
	modalCursorUnlocker.BackgroundTransparency = 1
	modalCursorUnlocker.Text = ""
	modalCursorUnlocker.Active = true
	modalCursorUnlocker.Visible = false
	pcall(function()
		modalCursorUnlocker.Modal = true
	end)
	modalCursorUnlocker.Parent = screenGui

	local atmosphere = Atmosphere.create(atmosphereScreenGui)
	local isInGame = false
	local returnToMainMenu = nil
	local cursorFree = _G.cursorFree == true

	local function applyCursorState(free)
		cursorFree = free == true
		_G.cursorFree = cursorFree
		if not isInGame then
			modalCursorUnlocker.Visible = false
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			UserInputService.MouseIconEnabled = true
			return
		end

		modalCursorUnlocker.Visible = cursorFree
		player.CameraMode = cursorFree and Enum.CameraMode.Classic or Enum.CameraMode.LockFirstPerson
		UserInputService.MouseBehavior = cursorFree and Enum.MouseBehavior.Default or Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = cursorFree
	end

	local function setCursor(free)
		applyCursorState(free)
		if movement then
			movement.setCursorFree(free)
		end
	end

	RunService.RenderStepped:Connect(function()
		cursorFree = _G.cursorFree == true
		applyCursorState(cursorFree)
	end)

	-- ===== Главное меню =====
	local mainMenu = Instance.new("Frame")
	mainMenu.Name = "MainMenu"
	mainMenu.ZIndex = 10
	mainMenu.BackgroundTransparency = 1
	mainMenu.Position = UDim2.new(0, 42, 0.5, -290)
	mainMenu.Size = UDim2.fromOffset(460, 580)
	mainMenu.Visible = false
	mainMenu.Parent = screenGui

	local backdrop = Instance.new("Frame")
	backdrop.Name = "MenuBackdrop"
	backdrop.ZIndex = 0
	backdrop.BackgroundColor3 = Theme.Colors.Graphite
	backdrop.BackgroundTransparency = 0.28
	backdrop.BorderSizePixel = 0
	backdrop.Size = UDim2.fromScale(1, 1)
	Theme.addCorner(backdrop, 14)
	Theme.addSoftShadow(backdrop)
	Theme.addPanelGradient(backdrop, Color3.fromRGB(32, 38, 46), Theme.Colors.Graphite, 90)
	Theme.addStroke(backdrop, Theme.Colors.Accent, 0.48, 1)
	backdrop.Parent = mainMenu

	local topAccent = Theme.createGradientDivider(420)
	topAccent.ZIndex = 0
	topAccent.Position = UDim2.fromOffset(20, 0)
	topAccent.Parent = mainMenu

	local menuContent = Instance.new("Frame")
	menuContent.Name = "MenuContent"
	menuContent.ZIndex = 10
	menuContent.BackgroundTransparency = 1
	menuContent.Size = UDim2.fromOffset(420, 540)
	menuContent.Position = UDim2.fromOffset(20, 20)
	menuContent.Parent = mainMenu

	local badge = Theme.createBadge("// VOXEL DESTRUCTION SANDBOX // v0.1")
	badge.ZIndex = 10
	badge.Position = UDim2.fromOffset(0, 0)
	badge.Size = UDim2.fromOffset(420, 28)
	badge.Parent = menuContent

	local titleFrame = Instance.new("Frame")
	titleFrame.Name = "TitleFrame"
	titleFrame.ClipsDescendants = true
	titleFrame.ZIndex = 10
	titleFrame.BackgroundTransparency = 1
	titleFrame.Position = UDim2.fromOffset(0, 44)
	titleFrame.Size = UDim2.fromOffset(420, 76)
	titleFrame.Parent = menuContent

	local blocksTitle = Theme.createLabel("BLOCKS", 48, Theme.Colors.Text, Theme.Fonts.Black)
	blocksTitle.AutomaticSize = Enum.AutomaticSize.None
	blocksTitle.Position = UDim2.fromOffset(0, 0)
	blocksTitle.Size = UDim2.fromOffset(235, 76)
	Theme.addTitleShadow(blocksTitle)
	blocksTitle.Parent = titleFrame

	local downTitle = Theme.createLabel("DOWN", 48, Theme.Colors.Accent, Theme.Fonts.Black)
	downTitle.AutomaticSize = Enum.AutomaticSize.None
	downTitle.Position = UDim2.fromOffset(235, 0)
	downTitle.Size = UDim2.fromOffset(185, 76)
	Theme.addTitleShadow(downTitle)
	downTitle.Parent = titleFrame

	local titleDivider = Theme.createGradientDivider(420)
	titleDivider.Position = UDim2.fromOffset(0, 130)
	titleDivider.Parent = menuContent

	local menuShowcase = MenuShowcase.create(menuContent, mainMenu, titleFrame)

	local menuButtons = Instance.new("Frame")
	menuButtons.Name = "MenuButtons"
	menuButtons.ZIndex = 10
	menuButtons.BackgroundTransparency = 1
	menuButtons.Position = UDim2.fromOffset(0, 156)
	menuButtons.Size = UDim2.fromOffset(380, 302)
	menuButtons.Parent = menuContent

	local menuLayout = Instance.new("UIListLayout")
	menuLayout.FillDirection = Enum.FillDirection.Vertical
	menuLayout.Padding = UDim.new(0, 10)
	menuLayout.Parent = menuButtons

	local sandboxButton = Theme.createMenuButton("ПЕСОЧНИЦА", "Свободная постройка и разрушение", UDim2.fromOffset(380, 68))
	sandboxButton.Parent = menuButtons
	local questsButton = Theme.createMenuButton("КВЕСТЫ", "", UDim2.fromOffset(380, 68), nil, true)
	questsButton.Parent = menuButtons
	local multiplayerButton = Theme.createMenuButton("МУЛЬТИПЛЕЕР", "", UDim2.fromOffset(380, 68), nil, true)
	multiplayerButton.Parent = menuButtons
	local settingsButton = Theme.createMenuButton("НАСТРОЙКИ", "Управление, графика и камера", UDim2.fromOffset(380, 68))
	settingsButton.Parent = menuButtons

	local footerLabel = Theme.createLabel("ВЫБЕРИТЕ РЕЖИМ // M — НАСТРОЙКИ // J — ДОСТИЖЕНИЯ", 10, Theme.Colors.TextMuted, Theme.Fonts.Medium)
	footerLabel.AutomaticSize = Enum.AutomaticSize.None
	footerLabel.Position = UDim2.fromOffset(0, 492)
	footerLabel.Size = UDim2.fromOffset(420, 20)
	footerLabel.Parent = menuContent

	-- Параллакс двигает только содержимое, фон остаётся стабильным.
	local parallaxX = 0
	local parallaxY = 0
	RunService.RenderStepped:Connect(function(deltaTime)
		if not mainMenu.Visible then
			return
		end
		local mousePosition = UserInputService:GetMouseLocation()
		local viewportSize = workspace.CurrentCamera.ViewportSize
		local targetX = math.clamp((viewportSize.X * 0.5 - mousePosition.X) * 0.02, -10, 10)
		local targetY = math.clamp((viewportSize.Y * 0.5 - mousePosition.Y) * 0.012, -6, 6)
		local interpolation = 1 - math.exp(-deltaTime * 8)
		parallaxX += (targetX - parallaxX) * interpolation
		parallaxY += (targetY - parallaxY) * interpolation
		menuContent.Position = UDim2.fromOffset(20 + parallaxX, 20 + parallaxY)
	end)

	-- ===== Большое окно настроек =====
	local settingsWindow = nil
	settingsWindow = Theme.createWindow(
		"НАСТРОЙКИ",
		UDim2.fromOffset(780, 660),
		UDim2.new(0.5, -390, 0.5, -330),
		function()
			Theme.hide(settingsWindow)
			setCursor(not isInGame)
		end
	)
	settingsWindow.Name = "SettingsWindow"
	settingsWindow.Visible = false
	settingsWindow.Parent = screenGui

	local settingsList = Instance.new("ScrollingFrame")
	settingsList.BackgroundTransparency = 1
	settingsList.Position = UDim2.fromOffset(24, 84)
	settingsList.Size = UDim2.fromOffset(732, 552)
	settingsList.ScrollBarThickness = 4
	settingsList.Parent = settingsWindow

	local settingsLayout = Instance.new("UIListLayout")
	settingsLayout.Padding = UDim.new(0, 12)
	settingsLayout.Parent = settingsList
	local settingsPadding = Instance.new("UIPadding")
	settingsPadding.PaddingRight = UDim.new(0, 4)
	settingsPadding.Parent = settingsList
	local function bindCanvasSize()
		settingsLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
			settingsList.CanvasSize = UDim2.fromOffset(0, settingsLayout.AbsoluteContentSize.Y)
		end)
		settingsList.CanvasSize = UDim2.fromOffset(0, settingsLayout.AbsoluteContentSize.Y)
	end
	bindCanvasSize()

	local function createSettingRow(title, description, control)
		local row = Instance.new("Frame")
		row.BackgroundTransparency = 1
		row.Size = UDim2.fromOffset(700, 108)

		local titleLabel = Theme.createLabel(title, 20, Theme.Colors.Text, Theme.Fonts.Bold)
		titleLabel.AutomaticSize = Enum.AutomaticSize.None
		titleLabel.Position = UDim2.fromOffset(0, 0)
		titleLabel.Size = UDim2.fromOffset(360, 28)
		titleLabel.Parent = row

		local descriptionLabel = Theme.createWrappedLabel(description, 13, Theme.Colors.TextMuted, 350, 64)
		descriptionLabel.Position = UDim2.fromOffset(0, 32)
		descriptionLabel.Parent = row

		control.Position = UDim2.fromOffset(390, 38)
		control.Parent = row

		local separator = Instance.new("Frame")
		separator.BackgroundColor3 = Theme.Colors.GraphiteLight
		separator.BackgroundTransparency = 0.35
		separator.BorderSizePixel = 0
		separator.Position = UDim2.fromOffset(0, 107)
		separator.Size = UDim2.fromOffset(700, 1)
		separator.Active = false
		separator.Parent = row
		return row
	end

	local sensitivitySlider = Components.createSlider(0.1, 2, settings.MouseSensitivity, function(value)
		settings.MouseSensitivity = value
		UserInputService.MouseDeltaSensitivity = value
	end, function(value)
		return string.format("Чувствительность: %.2f", value)
	end)
	createSettingRow(
		"Чувствительность мыши",
		"Скорость поворота обзора. Меньше значение — точнее и плавнее прицеливание.",
		sensitivitySlider
	).Parent = settingsList

	local fovSlider = Components.createSlider(70, 110, settings.Fov, function(value)
		local fov = math.round(value)
		settings.Fov = fov
		camera.applyFov()
	end, function(value)
		return "FOV: " .. tostring(math.round(value))
	end)
	createSettingRow("Угол обзора (FOV)", "Ширина обзора камеры от 70 до 110 градусов.", fovSlider).Parent = settingsList

	local qualityIndex = ({ Low = 1, Medium = 2, High = 3 })[settings.DebrisQuality] or 2
	local debrisSegmented = Components.createSegmented({ "НИЗКО", "СРЕДНЕ", "ВЫСОКО" }, qualityIndex, function(index)
		settings.DebrisQuality = ({ "Low", "Medium", "High" })[index]
	end)
	createSettingRow("Качество разрушений", "Предельное число осколков и нагрузка на FPS.", debrisSegmented).Parent = settingsList

	local sfxSlider = Components.createSlider(0, 1, settings.SfxVolume, function(value)
		settings.SfxVolume = value
	end, function(value)
		return string.format("SFX: %.0f%%", value * 100)
	end)
	createSettingRow("Громкость звуков SFX", "Громкость разрушений, шагов и взрывов.", sfxSlider).Parent = settingsList

	local shakeToggle = Components.createToggle(settings.CameraShake, function(value)
		settings.CameraShake = value
	end)
	createSettingRow("Тряска камеры", "Лёгкая вибрация при взрывах и ударах.", shakeToggle).Parent = settingsList

	local bobToggle = Components.createToggle(settings.WalkBob, function(value)
		settings.WalkBob = value
	end)
	createSettingRow("Покачивание при ходьбе", "Плавное покачивание камеры в такт шагам.", bobToggle).Parent = settingsList

	local exitToMenuButton = Theme.createButton("ВЫЙТИ В ГЛАВНОЕ МЕНЮ", UDim2.fromOffset(700, 52), 16)
	exitToMenuButton.BackgroundColor3 = Color3.fromRGB(150, 55, 35)
	exitToMenuButton.Parent = settingsList
	exitToMenuButton.Activated:Connect(function()
		if returnToMainMenu then
			returnToMainMenu()
		end
	end)

	local function openSettings()
		Theme.show(settingsWindow)
		setCursor(true)
	end

	local function toggleSettings()
		if settingsWindow.Visible then
			Theme.hide(settingsWindow)
			setCursor(not isInGame)
		else
			openSettings()
		end
	end

	settingsButton.Activated:Connect(toggleSettings)

	-- ===== Компактный статус и подсказки =====
	local statusBar = Instance.new("Frame")
	statusBar.Name = "StatusBar"
	statusBar.ZIndex = 10
	statusBar.BackgroundColor3 = Theme.Colors.Graphite
	statusBar.BackgroundTransparency = 0.18
	statusBar.BorderSizePixel = 0
	statusBar.Position = UDim2.new(0, 24, 1, -72)
	statusBar.Size = UDim2.fromOffset(280, 48)
	statusBar.Visible = false
	Theme.addCorner(statusBar, 9)
	Theme.addStroke(statusBar, Theme.Colors.Accent, 0.55, 1)
	statusBar.Parent = screenGui

	local statusLabel = Theme.createLabel("", 12, Theme.Colors.Text, Theme.Fonts.Medium)
	statusLabel.AutomaticSize = Enum.AutomaticSize.None
	statusLabel.Position = UDim2.fromOffset(12, 0)
	statusLabel.Size = UDim2.fromOffset(256, 48)
	statusLabel.Parent = statusBar

	local function updateStatusBar()
		statusBar.Visible = isInGame
		statusLabel.Text = string.format("BLOCKS DOWN  //  Игроков: %d  //  ПЕСОЧНИЦА", #Players:GetPlayers())
	end
	updateStatusBar()
	Players.PlayerAdded:Connect(updateStatusBar)
	Players.PlayerRemoving:Connect(function()
		task.defer(updateStatusBar)
	end)

	-- ===== Выбор карты и предупреждение =====
	local welcomeWindow = nil
	local mapSelector = MapSelector.create({
		parent = screenGui,
		onPlay = function()
			local started = camera.enterFirstPerson()
			if started == false then
				return
			end
			isInGame = true
			updateStatusBar()
			if hud then
				hud.setInGame(true)
			end
			if movement then
				movement.setEnabled(true)
			end
			Atmosphere.fadeOut(atmosphere)
			if dependencies.weapons then
				dependencies.weapons.setEnabled(true)
			end
			Theme.hide(welcomeWindow)
			Theme.hide(mainMenu)
			Theme.hide(settingsWindow)
		end,
	})

	welcomeWindow = WelcomeWindow.create(screenGui, function()
		task.delay(0.25, function()
			if welcomeWindow and not welcomeWindow.Visible then
				menuShowcase.play(0)
			end
		end)
	end)

	returnToMainMenu = function()
		isInGame = false
		updateStatusBar()
		if hud then
			hud.setInGame(false)
		end
		if movement then
			movement.notifyMenu()
		end
		if dependencies.weapons then
			dependencies.weapons.setEnabled(false)
		end
		mapSelector.close()
		Atmosphere.fadeIn(atmosphere)
		camera.enterOrbit()
		Theme.hide(settingsWindow)
		Theme.show(mainMenu)
		if not welcomeWindow or not welcomeWindow.Visible then
			menuShowcase.play()
		end
	end

	sandboxButton.Activated:Connect(function()
		mapSelector.open()
		setCursor(true)
	end)

	-- Tab и LeftAlt переключают курсор до стандартной обработки Roblox.
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if input.KeyCode == Enum.KeyCode.Tab or input.KeyCode == Enum.KeyCode.LeftAlt then
			setCursor(not cursorFree)
			return
		end
		if input.KeyCode == Enum.KeyCode.M then
			toggleSettings()
			return
		elseif input.KeyCode == Enum.KeyCode.J then
			if hud and hud.toggleAchievements then
				hud.toggleAchievements()
			end
			return
		end
		if gameProcessed or input.KeyCode ~= Enum.KeyCode.Escape then
			return
		end
		if hud and hud.handleEscape and hud.handleEscape() then
			return
		end
		if mapSelector.isOpen() then
			mapSelector.close()
		elseif settingsWindow.Visible then
			Theme.hide(settingsWindow)
			setCursor(not isInGame)
		elseif isInGame then
			returnToMainMenu()
		end
	end)

	-- Пока предупреждение открыто, анимация молота не запускается.
	Theme.show(mainMenu)
	Theme.show(welcomeWindow)

	return {
		openMainMenu = function()
			Theme.show(mainMenu)
		end,
		openSettings = openSettings,
		returnToMainMenu = returnToMainMenu,
	}
end


return UiManager

-- Менеджер интерфейсов "BLOCKS DOWN": главное меню, окно мультиплеера
-- и большое окно настроек с описанием каждого пункта.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SocialService = game:GetService("SocialService")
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

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "BlocksDownInterface"
	screenGui.ResetOnSpawn = false
	pcall(function()
		screenGui.IgnoreGuiInset = true
	end)
	pcall(function()
		screenGui.DisplayOrder = 100
	end)
	screenGui.Parent = player:WaitForChild("PlayerGui")

	-- Фоновый слой создаётся первым, поэтому он находится под всеми окнами.
	local atmosphere = Atmosphere.create(screenGui)

	local isInGame = false
	local returnToMainMenu = nil

	local function openWindow(window)
		Theme.show(window)
	end

	local function closeWindow(window)
		Theme.hide(window)
	end

	-- ===== Главное меню =====
	local mainMenu = Instance.new("Frame")
	mainMenu.Name = "MainMenu"
	mainMenu.BackgroundTransparency = 1
	mainMenu.Size = UDim2.fromOffset(420, 540)
	mainMenu.Position = UDim2.new(0, 48, 0.5, -270)
	mainMenu.Visible = false
	mainMenu.Parent = screenGui

	-- Внутренний контейнер двигается параллаксом, не споря с анимацией появления mainMenu.
	local menuContent = Instance.new("Frame")
	menuContent.BackgroundTransparency = 1
	menuContent.Size = UDim2.fromScale(1, 1)
	menuContent.Parent = mainMenu

	local badge = Theme.createBadge("// VOXEL DESTRUCTION SANDBOX // v0.1")
	badge.Position = UDim2.fromOffset(0, 0)
	badge.Parent = menuContent

	local titleRow = Instance.new("Frame")
	titleRow.BackgroundTransparency = 1
	titleRow.Position = UDim2.fromOffset(0, 38)
	titleRow.Size = UDim2.fromOffset(380, 72)
	titleRow.Parent = menuContent
	local menuShowcase = MenuShowcase.create(menuContent, mainMenu)

	local titleLayout = Instance.new("UIListLayout")
	titleLayout.FillDirection = Enum.FillDirection.Horizontal
	titleLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	titleLayout.Padding = UDim.new(0, 12)
	titleLayout.Parent = titleRow

	-- Заголовок: массивный "BLOCKS" белым, "DOWN" акцентным жёлтым.
	local blocksTitle = Theme.createLabel("BLOCKS", 50, Theme.Colors.Text, Theme.Fonts.Black)
	Theme.addTitleShadow(blocksTitle)
	blocksTitle.Parent = titleRow
	local downTitle = Theme.createLabel("DOWN", 50, Theme.Colors.Accent, Theme.Fonts.Black)
	Theme.addTitleShadow(downTitle)
	downTitle.Parent = titleRow

	local titleDivider = Theme.createGradientDivider(380)
	titleDivider.Position = UDim2.fromOffset(0, 116)
	titleDivider.Parent = menuContent

	local menuButtons = Instance.new("Frame")
	menuButtons.BackgroundTransparency = 1
	menuButtons.Position = UDim2.fromOffset(0, 140)
	menuButtons.Size = UDim2.fromOffset(320, 310)
	menuButtons.Parent = menuContent

	local menuLayout = Instance.new("UIListLayout")
	menuLayout.FillDirection = Enum.FillDirection.Vertical
	menuLayout.Padding = UDim.new(0, 10)
	menuLayout.Parent = menuButtons

	local sandboxButton = Theme.createMenuButton("ПЕСОЧНИЦА", "Свободная постройка и разрушение", UDim2.fromOffset(320, 68))
	sandboxButton.Parent = menuButtons
	local questsButton = Theme.createMenuButton("КВЕСТЫ", "", UDim2.fromOffset(320, 68), nil, true)
	questsButton.Parent = menuButtons
	local multiplayerButton = Theme.createMenuButton("МУЛЬТИПЛЕЕР", "", UDim2.fromOffset(320, 68), nil, true)
	multiplayerButton.Parent = menuButtons
	local settingsButton = Theme.createMenuButton("НАСТРОЙКИ", "Управление, графика и камера", UDim2.fromOffset(320, 68))
	settingsButton.Parent = menuButtons

	local footerLabel = Theme.createLabel("ВЫБЕРИТЕ РЕЖИМ // ESC ДЛЯ ВОЗВРАТА", 11, Theme.Colors.TextMuted, Theme.Fonts.Medium)
	footerLabel.Position = UDim2.fromOffset(0, 466)
	footerLabel.Parent = menuContent

	-- Лёгкий параллакс левого меню: курсор смещает контейнер в противоположную сторону.
	local parallaxX = 0
	local parallaxY = 0
	RunService.RenderStepped:Connect(function(deltaTime)
		if not mainMenu.Visible then
			return
		end
		local mousePosition = UserInputService:GetMouseLocation()
		local viewportSize = workspace.CurrentCamera.ViewportSize
		local targetX = math.clamp((viewportSize.X * 0.5 - mousePosition.X) * 0.025, -10, 10)
		local targetY = math.clamp((viewportSize.Y * 0.5 - mousePosition.Y) * 0.015, -6, 6)
		local interpolation = 1 - math.exp(-deltaTime * 8)
		parallaxX = parallaxX + (targetX - parallaxX) * interpolation
		parallaxY = parallaxY + (targetY - parallaxY) * interpolation
		menuContent.Position = UDim2.fromOffset(parallaxX, parallaxY)
	end)

	-- ===== Окно мультиплеера =====
	local multiplayerWindow = nil
	multiplayerWindow = Theme.createWindow(
		"МУЛЬТИПЛЕЕР",
		UDim2.fromOffset(440, 560),
		UDim2.new(0.5, -220, 0.5, -280),
		function()
			closeWindow(multiplayerWindow)
		end
	)
	multiplayerWindow.Name = "MultiplayerWindow"
	multiplayerWindow.Visible = false
	multiplayerWindow.Parent = screenGui

	-- Высота холста списков считается по UIListLayout.
	local function bindCanvasSize(scrollingFrame, layout)
		local function updateCanvasSize()
			scrollingFrame.CanvasSize = UDim2.fromOffset(0, layout.AbsoluteContentSize.Y)
		end
		layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(updateCanvasSize)
		updateCanvasSize()
	end

	local playerList = Instance.new("ScrollingFrame")
	playerList.BackgroundTransparency = 1
	playerList.Position = UDim2.fromOffset(24, 72)
	playerList.Size = UDim2.fromOffset(392, 380)
	playerList.ScrollBarThickness = 4
	playerList.Parent = multiplayerWindow

	local playerListLayout = Instance.new("UIListLayout")
	playerListLayout.Padding = UDim.new(0, 8)
	playerListLayout.Parent = playerList
	local playerListPadding = Instance.new("UIPadding")
	playerListPadding.PaddingRight = UDim.new(0, 4)
	playerListPadding.Parent = playerList
	bindCanvasSize(playerList, playerListLayout)

	-- Строка игрока: круглая аватарка, ник и тонкая рамка карточки.
	local function createPlayerRow(targetPlayer)
		local row = Instance.new("Frame")
		row.BackgroundColor3 = Theme.Colors.GraphiteLight
		row.BackgroundTransparency = 0.3
		row.BorderSizePixel = 0
		row.Size = UDim2.fromOffset(376, 56)
		Theme.addCorner(row, Theme.CornerRadius)
		Theme.addStroke(row, Theme.Colors.GraphiteLight, 0.55, 1)

		local avatar = Instance.new("ImageLabel")
		avatar.BackgroundTransparency = 1
		avatar.Size = UDim2.fromOffset(40, 40)
		avatar.Position = UDim2.fromOffset(8, 8)
		Theme.addCorner(avatar, 20)
		avatar.Parent = row

		local nameLabel = Theme.createLabel(targetPlayer.Name, 16, Theme.Colors.Text, Theme.Fonts.Medium)
		nameLabel.AutomaticSize = Enum.AutomaticSize.None
		nameLabel.Size = UDim2.fromOffset(300, 56)
		nameLabel.Position = UDim2.fromOffset(60, 0)
		nameLabel.Parent = row

		task.spawn(function()
			local success, content = pcall(function()
				return Players:GetUserThumbnailAsync(targetPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
			end)
			if success and content and avatar.Parent then
				avatar.Image = content
			end
		end)
		return row
	end

	local function refreshPlayerList()
		for _, child in ipairs(playerList:GetChildren()) do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		for _, targetPlayer in ipairs(Players:GetPlayers()) do
			createPlayerRow(targetPlayer).Parent = playerList
		end
	end

	local inviteButton = Theme.createButton("ПРИГЛАСИТЬ ДРУЗЕЙ", UDim2.fromOffset(392, 48), 16, function()
		SocialService:PromptGameInvite(player)
	end)
	inviteButton.Position = UDim2.fromOffset(24, 480)
	inviteButton.Parent = multiplayerWindow

	-- ===== Большое окно настроек =====
	local settingsWindow = nil
	settingsWindow = Theme.createWindow(
		"НАСТРОЙКИ",
		UDim2.fromOffset(760, 640),
		UDim2.new(0.5, -380, 0.5, -320),
		function()
			closeWindow(settingsWindow)
			if movement then
				movement.setCursorFree(not isInGame)
			end
		end
	)
	settingsWindow.Name = "SettingsWindow"
	settingsWindow.Visible = false
	settingsWindow.Parent = screenGui

	local settingsList = Instance.new("ScrollingFrame")
	settingsList.BackgroundTransparency = 1
	settingsList.Position = UDim2.fromOffset(24, 72)
	settingsList.Size = UDim2.fromOffset(712, 544)
	settingsList.ScrollBarThickness = 4
	settingsList.Parent = settingsWindow

	local settingsLayout = Instance.new("UIListLayout")
	settingsLayout.Padding = UDim.new(0, 12)
	settingsLayout.Parent = settingsList
	local settingsListPadding = Instance.new("UIPadding")
	settingsListPadding.PaddingRight = UDim.new(0, 4)
	settingsListPadding.Parent = settingsList
	bindCanvasSize(settingsList, settingsLayout)

	-- Строка настройки: название, описание, управляющий элемент и разделитель.
	local function createSettingRow(title, description, control)
		local row = Instance.new("Frame")
		row.BackgroundTransparency = 1
		row.Size = UDim2.fromOffset(700, 112)

		local titleLabel = Theme.createLabel(title, 20, Theme.Colors.Text, Theme.Fonts.Bold)
		titleLabel.Parent = row

		local descriptionLabel = Theme.createWrappedLabel(description, 14, Theme.Colors.TextMuted, 340, 72)
		descriptionLabel.Position = UDim2.fromOffset(0, 32)
		descriptionLabel.Parent = row

		control.Position = UDim2.fromOffset(370, 38)
		control.Parent = row

		local separator = Instance.new("Frame")
		separator.BackgroundColor3 = Theme.Colors.GraphiteLight
		separator.BackgroundTransparency = 0.35
		separator.BorderSizePixel = 0
		separator.Position = UDim2.fromOffset(0, 111)
		separator.Size = UDim2.fromOffset(700, 1)
		separator.Active = false
		separator.Parent = row
		return row
	end

	-- 1. Чувствительность мыши.
	local sensitivitySlider = Components.createSlider(0.1, 2, settings.MouseSensitivity, function(value)
		settings.MouseSensitivity = value
		UserInputService.MouseDeltaSensitivity = value
	end, function(value)
		return string.format("Чувствительность: %.2f", value)
	end)
	createSettingRow(
		"Чувствительность мыши",
		"Определяет скорость поворота обзора при движении мыши: меньше значение — более точное и плавное прицеливание, больше — резкие повороты.",
		sensitivitySlider
	).Parent = settingsList

	-- 2. Угол обзора FOV.
	local fovSlider = Components.createSlider(70, 110, settings.Fov, function(value)
		local fov = math.round(value)
		settings.Fov = fov
		camera.applyFov()
	end, function(value)
		return "FOV: " .. tostring(math.round(value))
	end)
	createSettingRow(
		"Угол обзора (FOV)",
		"Ширина обзора камеры от 70 до 110 градусов. Широкий обзор видит больше мира по бокам, узкий даёт более кинематичную картинку.",
		fovSlider
	).Parent = settingsList

	-- 3. Качество разрушений / лимит осколков.
	local qualityIndex = ({ Low = 1, Medium = 2, High = 3 })[settings.DebrisQuality] or 2
	local debrisSegmented = Components.createSegmented({ "НИЗКО", "СРЕДНЕ", "ВЫСОКО" }, qualityIndex, function(index)
		settings.DebrisQuality = ({ "Low", "Medium", "High" })[index]
	end)
	createSettingRow(
		"Качество разрушений",
		"Предельное число осколков при разрушении блоков. «Низкое» снижает нагрузку и поднимает FPS, «Высокое» добавляет больше осколков, но снижает FPS.",
		debrisSegmented
	).Parent = settingsList

	-- 4. Громкость звуков SFX.
	local sfxSlider = Components.createSlider(0, 1, settings.SfxVolume, function(value)
		-- Значение читают звуковые эффекты игры через общий модуль Settings.
		settings.SfxVolume = value
	end, function(value)
		return string.format("SFX: %.0f%%", value * 100)
	end)
	createSettingRow(
		"Громкость звуков SFX",
		"Громкость звуковых эффектов: разрушение блоков, шаги, взрывы. От 0 (полная тишина) до 1 (максимальная громкость).",
		sfxSlider
	).Parent = settingsList

	-- 5. Тряска камеры.
	local shakeToggle = Components.createToggle(settings.CameraShake, function(value)
		settings.CameraShake = value
	end)
	createSettingRow(
		"Тряска камеры",
		"Лёгкая вибрация камеры при взрывах и ударах. Отключите, если нужна полностью неподвижная картинка.",
		shakeToggle
	).Parent = settingsList

	-- 6. Покачивание при ходьбе.
	local bobToggle = Components.createToggle(settings.WalkBob, function(value)
		settings.WalkBob = value
	end)
	createSettingRow(
		"Покачивание при ходьбе",
		"Плавное покачивание камеры в такт шагам персонажа. Отключите для максимально стабильного обзора.",
		bobToggle
	).Parent = settingsList

	local exitToMenuButton = Theme.createButton("ВЫЙТИ В ГЛАВНОЕ МЕНЮ", UDim2.fromOffset(700, 52), 16)
	exitToMenuButton.BackgroundColor3 = Color3.fromRGB(150, 55, 35)
	exitToMenuButton.Parent = settingsList
	exitToMenuButton.Activated:Connect(function()
		if returnToMainMenu then
			returnToMainMenu()
		end
	end)

	-- ===== Статус-бар в нижнем левом углу =====
	local statusBar = Instance.new("Frame")
	statusBar.Name = "StatusBar"
	statusBar.BackgroundColor3 = Theme.Colors.Graphite
	statusBar.BackgroundTransparency = 0.2
	statusBar.BorderSizePixel = 0
	statusBar.Position = UDim2.new(0, 24, 1, -110)
	statusBar.Size = UDim2.fromOffset(400, 88)
	Theme.addCorner(statusBar, 10)
	Theme.addStroke(statusBar, Theme.Colors.GraphiteLight, 0.6, 1)
	statusBar.Parent = screenGui

	local function createStatusLabel(text, textSize, color, font, x, y, width, height)
		local label = Theme.createLabel(text, textSize, color, font)
		label.AutomaticSize = Enum.AutomaticSize.None
		label.Position = UDim2.fromOffset(x, y)
		label.Size = UDim2.fromOffset(width, height)
		label.Parent = statusBar
		return label
	end

	createStatusLabel("BLOCKS DOWN // STATUS", 10, Theme.Colors.Accent, Theme.Fonts.Medium, 16, 10, 360, 14)
	local playerStatusLabel = createStatusLabel("", 14, Theme.Colors.Text, Theme.Fonts.Bold, 16, 30, 180, 20)
	local modeStatusLabel = createStatusLabel("", 14, Theme.Colors.Text, Theme.Fonts.Bold, 210, 30, 174, 20)
	local hintStatusLabel = createStatusLabel("", 11, Theme.Colors.TextMuted, Theme.Fonts.Medium, 16, 58, 368, 18)

	local function updateStatusBar()
		statusBar.Visible = isInGame
		playerStatusLabel.Text = string.format("Игроков: %d", #Players:GetPlayers())
		modeStatusLabel.Text = isInGame and "Режим: ПЕСОЧНИЦА" or "Режим: МЕНЮ"
		hintStatusLabel.Text = isInGame
			and "WASD // SHIFT — бег // C/V — время // TAB — курсор"
			or "Выберите режим // Esc — закрыть окно"
	end
	updateStatusBar()

	-- Предупреждение создаётся последним, поэтому отображается поверх меню.
	local welcomeWindow = WelcomeWindow.create(screenGui)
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
			Theme.hide(welcomeWindow)
			if dependencies.weapons then
				dependencies.weapons.setEnabled(true)
			end
			closeWindow(mainMenu)
			closeWindow(multiplayerWindow)
			closeWindow(settingsWindow)
		end,
	})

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
		closeWindow(settingsWindow)
		closeWindow(multiplayerWindow)
		openWindow(mainMenu)
		task.delay(0.35, function()
			if mainMenu.Visible then
				menuShowcase.play()
			end
		end)
	end

	-- ===== Поведение кнопок =====
	sandboxButton.Activated:Connect(function()
		mapSelector.open()
	end)
	settingsButton.Activated:Connect(function()
		if settingsWindow.Visible then
			closeWindow(settingsWindow)
			if movement then
				movement.setCursorFree(not isInGame)
			end
		else
			openWindow(settingsWindow)
			if movement then
				movement.setCursorFree(true)
			end
		end
	end)

	Players.PlayerAdded:Connect(function()
		updateStatusBar()
		if multiplayerWindow.Visible then
			refreshPlayerList()
		end
	end)
	Players.PlayerRemoving:Connect(function()
		-- Список и счётчик обновляем после ухода игрока, а не в момент события.
		task.defer(function()
			updateStatusBar()
			if multiplayerWindow.Visible then
				refreshPlayerList()
			end
		end)
	end)

	-- Esc закрывает открытое окно или возвращает из игры в главное меню.
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		-- M (Ь) и J (О) работают на физической раскладке клавиатуры.
		if input.KeyCode == Enum.KeyCode.M then
			if settingsWindow.Visible then
				closeWindow(settingsWindow)
				if movement then
					movement.setCursorFree(not isInGame)
				end
			else
				openWindow(settingsWindow)
				if movement then
					movement.setCursorFree(true)
				end
			end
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
		elseif multiplayerWindow.Visible then
			closeWindow(multiplayerWindow)
		elseif settingsWindow.Visible then
			closeWindow(settingsWindow)
			if movement then
				movement.setCursorFree(not isInGame)
			end
		elseif isInGame then
			returnToMainMenu()
		end
	end)

	-- Стартовое состояние: главное меню, атмосфера и окно предупреждения.
	openWindow(mainMenu)
	Theme.show(welcomeWindow)
	task.delay(0.8, function()
		if mainMenu.Visible then
			menuShowcase.play()
		end
	end)

	return {
		openMainMenu = function()
			openWindow(mainMenu)
		end,
		openSettings = function()
			openWindow(settingsWindow)
			if movement then
				movement.setCursorFree(true)
			end
		end,
		returnToMainMenu = returnToMainMenu,
	}
end


return UiManager

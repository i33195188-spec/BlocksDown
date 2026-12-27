-- Менеджер интерфейсов "BLOCKS DOWN": главное меню, окно мультиплеера
-- и большое окно настроек с описанием каждого пункта.

local Players = game:GetService("Players")
local SocialService = game:GetService("SocialService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.Theme)
local Components = require(script.Parent.Components)

local UiManager = {}


function UiManager.create(dependencies)
	local player = dependencies.player
	local camera = dependencies.camera
	local settings = dependencies.settings

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "BlocksDownInterface"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = player:WaitForChild("PlayerGui")

	local isInGame = false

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
	mainMenu.Size = UDim2.fromOffset(400, 460)
	mainMenu.Position = UDim2.new(0, 48, 0.5, -230)
	mainMenu.Visible = false
	mainMenu.Parent = screenGui

	local titleRow = Instance.new("Frame")
	titleRow.BackgroundTransparency = 1
	titleRow.Size = UDim2.fromOffset(360, 64)
	titleRow.Parent = mainMenu

	local titleLayout = Instance.new("UIListLayout")
	titleLayout.FillDirection = Enum.FillDirection.Horizontal
	titleLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	titleLayout.Padding = UDim.new(0, 12)
	titleLayout.Parent = titleRow

	-- Заголовок: "BLOCKS" белым, "DOWN" акцентным жёлтым.
	local blocksTitle = Theme.createLabel("BLOCKS", 46, Theme.Colors.Text, Theme.Fonts.Bold)
	blocksTitle.Parent = titleRow
	local downTitle = Theme.createLabel("DOWN", 46, Theme.Colors.Accent, Theme.Fonts.Bold)
	downTitle.Parent = titleRow

	local menuButtons = Instance.new("Frame")
	menuButtons.BackgroundTransparency = 1
	menuButtons.Position = UDim2.fromOffset(0, 92)
	menuButtons.Size = UDim2.fromOffset(280, 220)
	menuButtons.Parent = mainMenu

	local menuLayout = Instance.new("UIListLayout")
	menuLayout.FillDirection = Enum.FillDirection.Vertical
	menuLayout.Padding = UDim.new(0, 12)
	menuLayout.Parent = menuButtons

	local sandboxButton = Theme.createButton("ПЕСОЧНИЦА", UDim2.fromOffset(280, 54), 18)
	sandboxButton.Parent = menuButtons
	local multiplayerButton = Theme.createButton("МУЛЬТИПЛЕЕР", UDim2.fromOffset(280, 54), 18)
	multiplayerButton.Parent = menuButtons
	local settingsButton = Theme.createButton("НАСТРОЙКИ", UDim2.fromOffset(280, 54), 18)
	settingsButton.Parent = menuButtons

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

	-- Высота холста списков считается по UIListLayout (без AutomaticCanvasSize).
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
	playerList.Parent = multiplayerWindow

	local playerListLayout = Instance.new("UIListLayout")
	playerListLayout.Padding = UDim.new(0, 8)
	playerListLayout.Parent = playerList
	bindCanvasSize(playerList, playerListLayout)

	-- Строка игрока: круглая аватарка и ник.
	local function createPlayerRow(targetPlayer)
		local row = Instance.new("Frame")
		row.BackgroundColor3 = Theme.Colors.GraphiteLight
		row.BackgroundTransparency = 0.3
		row.BorderSizePixel = 0
		row.Size = UDim2.fromOffset(376, 56)
		Theme.addCorner(row, Theme.CornerRadius)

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
		end
	)
	settingsWindow.Name = "SettingsWindow"
	settingsWindow.Visible = false
	settingsWindow.Parent = screenGui

	local settingsList = Instance.new("ScrollingFrame")
	settingsList.BackgroundTransparency = 1
	settingsList.Position = UDim2.fromOffset(24, 72)
	settingsList.Size = UDim2.fromOffset(712, 544)
	settingsList.Parent = settingsWindow

	local settingsLayout = Instance.new("UIListLayout")
	settingsLayout.Padding = UDim.new(0, 12)
	settingsLayout.Parent = settingsList
	bindCanvasSize(settingsList, settingsLayout)

	-- Строка настройки: название, понятное описание и элемент управления справа.
	local function createSettingRow(title, description, control)
		local row = Instance.new("Frame")
		row.BackgroundTransparency = 1
		row.Size = UDim2.fromOffset(700, 100)

		local titleLabel = Theme.createLabel(title, 20, Theme.Colors.Text, Theme.Fonts.Bold)
		titleLabel.Parent = row

		local descriptionLabel = Theme.createWrappedLabel(description, 14, Theme.Colors.TextMuted, 400, 64)
		descriptionLabel.Position = UDim2.fromOffset(0, 32)
		descriptionLabel.Parent = row

		control.Position = UDim2.fromOffset(430, 32)
		control.Parent = row
		return row
	end

	-- 1. Чувствительность мыши.
	local sensitivitySlider = Components.createSlider(0.1, 2, settings.MouseSensitivity, function(value)
		settings.MouseSensitivity = value
		UserInputService.MouseDeltaSensitivity = value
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

	-- ===== Поведение кнопок =====
	sandboxButton.Activated:Connect(function()
		isInGame = true
		closeWindow(mainMenu)
		closeWindow(multiplayerWindow)
		closeWindow(settingsWindow)
		camera.enterFirstPerson()
	end)
	multiplayerButton.Activated:Connect(function()
		if multiplayerWindow.Visible then
			closeWindow(multiplayerWindow)
		else
			refreshPlayerList()
			openWindow(multiplayerWindow)
		end
	end)
	settingsButton.Activated:Connect(function()
		if settingsWindow.Visible then
			closeWindow(settingsWindow)
		else
			openWindow(settingsWindow)
		end
	end)

	Players.PlayerAdded:Connect(function()
		if multiplayerWindow.Visible then
			refreshPlayerList()
		end
	end)
	Players.PlayerRemoving:Connect(function()
		-- Список обновляем после ухода игрока, а не в момент события.
		task.defer(function()
			if multiplayerWindow.Visible then
				refreshPlayerList()
			end
		end)
	end)

	-- Esc закрывает открытое окно или возвращает из игры в главное меню.
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or input.KeyCode ~= Enum.KeyCode.Escape then
			return
		end
		if multiplayerWindow.Visible then
			closeWindow(multiplayerWindow)
		elseif settingsWindow.Visible then
			closeWindow(settingsWindow)
		elseif isInGame then
			isInGame = false
			camera.enterOrbit()
			openWindow(mainMenu)
		end
	end)

	-- Стартовое состояние: главное меню и плавное появление.
	openWindow(mainMenu)

	return {
		openMainMenu = function()
			openWindow(mainMenu)
		end,
	}
end


return UiManager

-- Игровой HUD: кнопки окон, подсказки клавиш и шкала топлива джетпака.

local Theme = require(script.Parent.Theme)
local AchievementsWindow = require(script.Parent.AchievementsWindow)

local GameHud = {}


function GameHud.create(player)
	local playerGui = player:WaitForChild("PlayerGui")
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "BlocksDownGameHud"
	screenGui.ResetOnSpawn = false
	pcall(function()
		screenGui.IgnoreGuiInset = true
	end)
	screenGui.DisplayOrder = 80
	screenGui.Parent = playerGui

	local handlers = {}
	local inGame = false

	local achievementsWindow = AchievementsWindow.create(screenGui, function()
		if handlers.onCursor then
			handlers.onCursor(false)
		end
	end)

	local topRight = Instance.new("Frame")
	topRight.Name = "TopRightButtons"
	topRight.BackgroundTransparency = 1
	topRight.Position = UDim2.new(1, -326, 0, 24)
	topRight.Size = UDim2.fromOffset(302, 48)
	topRight.Parent = screenGui
	local topLayout = Instance.new("UIListLayout")
	topLayout.FillDirection = Enum.FillDirection.Horizontal
	topLayout.Padding = UDim.new(0, 10)
	topLayout.Parent = topRight

	local settingsButton = Theme.createButton("НАСТРОЙКИ", UDim2.fromOffset(146, 42), 13)
	settingsButton.Parent = topRight
	local achievementsButton = Theme.createButton("ДОСТИЖЕНИЯ", UDim2.fromOffset(146, 42), 13)
	achievementsButton.Parent = topRight

	local hints = Instance.new("Frame")
	hints.Name = "ControlsHints"
	hints.BackgroundColor3 = Theme.Colors.Graphite
	hints.BackgroundTransparency = 0.22
	hints.BorderSizePixel = 0
	hints.Position = UDim2.new(1, -354, 1, -282)
	hints.Size = UDim2.fromOffset(330, 254)
	Theme.addCorner(hints, 10)
	Theme.addStroke(hints, Theme.Colors.GraphiteLight, 0.55, 1)
	hints.Parent = screenGui

	local hintsTitle = Theme.createLabel("УПРАВЛЕНИЕ // БЫСТРЫЙ ДОСТУП", 11, Theme.Colors.Accent, Theme.Fonts.Bold)
	hintsTitle.AutomaticSize = Enum.AutomaticSize.None
	hintsTitle.Position = UDim2.fromOffset(14, 10)
	hintsTitle.Size = UDim2.fromOffset(300, 20)
	hintsTitle.Parent = hints

	local hintRows = {
		{ "1–4", "Оружие" },
		{ "ЛКМ / ПКМ (F)", "Действие / взрыв C4" },
		{ "SHIFT", "Бег" },
		{ "CTRL", "Присесть" },
		{ "SPACE (удерж.)", "Джетпак" },
		{ "C", "Замедление времени (0.25x)" },
		{ "V", "Остановка времени" },
		{ "TAB", "Курсор мыши" },
	}
	for index, row in ipairs(hintRows) do
		local keyLabel = Theme.createLabel(row[1], 11, Theme.Colors.Accent, Theme.Fonts.Bold)
		keyLabel.AutomaticSize = Enum.AutomaticSize.None
		keyLabel.Position = UDim2.fromOffset(14, 38 + (index - 1) * 26)
		keyLabel.Size = UDim2.fromOffset(132, 22)
		keyLabel.Parent = hints
		local actionLabel = Theme.createLabel(row[2], 10, Theme.Colors.TextMuted, Theme.Fonts.Medium)
		actionLabel.AutomaticSize = Enum.AutomaticSize.None
		actionLabel.Position = UDim2.fromOffset(150, 38 + (index - 1) * 26)
		actionLabel.Size = UDim2.fromOffset(166, 24)
		actionLabel.TextWrapped = true
		actionLabel.Parent = hints
	end

	local fuelFrame = Instance.new("Frame")
	fuelFrame.Name = "JetpackFuel"
	fuelFrame.BackgroundColor3 = Theme.Colors.Graphite
	fuelFrame.BackgroundTransparency = 0.22
	fuelFrame.BorderSizePixel = 0
	fuelFrame.Position = UDim2.new(0.5, -160, 1, -194)
	fuelFrame.Size = UDim2.fromOffset(320, 54)
	Theme.addCorner(fuelFrame, 9)
	Theme.addStroke(fuelFrame, Theme.Colors.GraphiteLight, 0.55, 1)
	fuelFrame.Parent = screenGui

	local fuelLabel = Theme.createLabel("ТОПЛИВО ДЖЕТПАКА: 100%", 12, Theme.Colors.Accent, Theme.Fonts.Bold)
	fuelLabel.AutomaticSize = Enum.AutomaticSize.None
	fuelLabel.Position = UDim2.fromOffset(12, 7)
	fuelLabel.Size = UDim2.fromOffset(296, 20)
	fuelLabel.Parent = fuelFrame
	local fuelTrack = Instance.new("Frame")
	fuelTrack.BackgroundColor3 = Theme.Colors.GraphiteLight
	fuelTrack.BorderSizePixel = 0
	fuelTrack.Position = UDim2.fromOffset(12, 34)
	fuelTrack.Size = UDim2.fromOffset(296, 8)
	Theme.addCorner(fuelTrack, 4)
	fuelTrack.Parent = fuelFrame
	local fuelFill = Instance.new("Frame")
	fuelFill.BackgroundColor3 = Theme.Colors.Accent
	fuelFill.BorderSizePixel = 0
	fuelFill.Size = UDim2.fromOffset(296, 8)
	Theme.addCorner(fuelFill, 4)
	fuelFill.Parent = fuelTrack

	local api = {}
	function api.setHandlers(newHandlers)
		for key, value in pairs(newHandlers or {}) do
			handlers[key] = value
		end
	end
	function api.setInGame(value)
		inGame = value == true
		topRight.Visible = inGame
		hints.Visible = inGame
		fuelFrame.Visible = inGame
		if not inGame then
			achievementsWindow.close()
		end
	end
	function api.setFuel(value)
		value = math.clamp(tonumber(value) or 0, 0, 100)
		fuelFill.Size = UDim2.fromOffset(296 * (value / 100), 8)
		fuelFill.BackgroundColor3 = value <= 25 and Color3.fromRGB(235, 85, 55) or Theme.Colors.Accent
		fuelLabel.Text = string.format("ТОПЛИВО ДЖЕТПАКА: %.0f%%", value)
		fuelLabel.TextColor3 = value <= 25 and Color3.fromRGB(235, 85, 55) or Theme.Colors.Accent
	end
	function api.handleEscape()
		return achievementsWindow.handleEscape()
	end
	function api.isBlockingWindowOpen()
		return achievementsWindow.isOpen()
	end
	function api.closeWindows()
		achievementsWindow.close()
	end

	settingsButton.Activated:Connect(function()
		if handlers.onCursor then
			handlers.onCursor(true)
		end
		if handlers.onSettings then
			handlers.onSettings()
		end
	end)
	achievementsButton.Activated:Connect(function()
		if handlers.onCursor then
			handlers.onCursor(true)
		end
		achievementsWindow.toggle()
	end)

	api.setInGame(false)
	api.setFuel(100)
	return api
end


return GameHud

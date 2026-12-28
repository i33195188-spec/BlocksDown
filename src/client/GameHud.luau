-- Игровой HUD: компактные подсказки, кнопки окон и шкала топлива джетпака.

local Theme = require(script.Parent.Theme)
local AchievementsWindow = require(script.Parent.AchievementsWindow)
local Crosshair = require(script.Parent.Crosshair)

local GameHud = {}


function GameHud.create(player)
	local playerGui = player:WaitForChild("PlayerGui")
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "BlocksDownGameHud"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 10
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local crosshair = Crosshair.create(playerGui)
	local handlers = {}
	local inGame = false

	local achievementsWindow = AchievementsWindow.create(screenGui, function()
		if handlers.onCursor then
			handlers.onCursor(not inGame)
		end
	end)

	local topRight = Instance.new("Frame")
	topRight.Name = "TopRightButtons"
	topRight.ZIndex = 10
	topRight.BackgroundTransparency = 1
	topRight.Position = UDim2.new(1, -306, 0, 20)
	topRight.Size = UDim2.fromOffset(286, 42)
	topRight.Parent = screenGui
	local topLayout = Instance.new("UIListLayout")
	topLayout.FillDirection = Enum.FillDirection.Horizontal
	topLayout.Padding = UDim.new(0, 10)
	topLayout.Parent = topRight

	local settingsButton = Theme.createButton("НАСТРОЙКИ", UDim2.fromOffset(138, 38), 12)
	settingsButton.Parent = topRight
	local achievementsButton = Theme.createButton("ДОСТИЖЕНИЯ", UDim2.fromOffset(138, 38), 12)
	achievementsButton.Parent = topRight

	-- Две узкие колонки занимают примерно вдвое меньше места, чем старая панель.
	local hints = Instance.new("Frame")
	hints.Name = "ControlsHints"
	hints.ZIndex = 10
	hints.BackgroundColor3 = Theme.Colors.Graphite
	hints.BackgroundTransparency = 0.18
	hints.BorderSizePixel = 0
	hints.Position = UDim2.new(1, -194, 1, -122)
	hints.Size = UDim2.fromOffset(174, 102)
	Theme.addCorner(hints, 8)
	Theme.addSoftShadow(hints)
	Theme.addPanelGradient(hints, Color3.fromRGB(30, 36, 44), Theme.Colors.Graphite, 90)
	Theme.addStroke(hints, Theme.Colors.Accent, 0.35, 2)
	hints.Parent = screenGui

	local hintsAccent = Instance.new("Frame")
	hintsAccent.BackgroundColor3 = Theme.Colors.Accent
	hintsAccent.ZIndex = 11
	hintsAccent.BorderSizePixel = 0
	hintsAccent.Position = UDim2.fromOffset(10, 0)
	hintsAccent.Size = UDim2.fromOffset(154, 2)
	local hintsGradient = Instance.new("UIGradient")
	hintsGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 165, 0)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 215, 70)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 95, 0)),
	})
	hintsGradient.Parent = hintsAccent
	hintsAccent.Parent = hints

	local hintsTitle = Theme.createLabel("УПРАВЛЕНИЕ", 8, Theme.Colors.Accent, Theme.Fonts.Bold)
	hintsTitle.AutomaticSize = Enum.AutomaticSize.None
	hintsTitle.Position = UDim2.fromOffset(10, 6)
	hintsTitle.Size = UDim2.fromOffset(154, 12)
	hintsTitle.Parent = hints

	local hintRows = {
		{ { "1–4", "Оружие" }, { "SPACE", "Джетпак" } },
		{ { "ЛКМ", "Действие" }, { "C", "Время 0.25x" } },
		{ { "ПКМ/F", "C4" }, { "V", "Стоп времени" } },
		{ { "SHIFT", "Бег" }, { "TAB", "Курсор" } },
		{ { "CTRL", "Присесть" }, { "M/J", "Окна" } },
	}
	for rowIndex, row in ipairs(hintRows) do
		for columnIndex, hint in ipairs(row) do
			local x = 10 + (columnIndex - 1) * 82
			local y = 22 + (rowIndex - 1) * 14
			local keyLabel = Theme.createLabel(hint[1], 7, Theme.Colors.Accent, Theme.Fonts.Bold)
			keyLabel.AutomaticSize = Enum.AutomaticSize.None
			keyLabel.Position = UDim2.fromOffset(x, y)
			keyLabel.Size = UDim2.fromOffset(34, 12)
			keyLabel.Parent = hints
			local actionLabel = Theme.createLabel(hint[2], 7, Theme.Colors.TextMuted, Theme.Fonts.Medium)
			actionLabel.AutomaticSize = Enum.AutomaticSize.None
			actionLabel.Position = UDim2.fromOffset(x + 36, y)
			actionLabel.Size = UDim2.fromOffset(42, 12)
			actionLabel.Parent = hints
		end
	end

	local fuelFrame = Instance.new("Frame")
	fuelFrame.Name = "JetpackFuel"
	fuelFrame.ZIndex = 10
	fuelFrame.BackgroundColor3 = Theme.Colors.Graphite
	fuelFrame.BackgroundTransparency = 0.18
	fuelFrame.BorderSizePixel = 0
	fuelFrame.Position = UDim2.new(0.5, -140, 1, -166)
	fuelFrame.Size = UDim2.fromOffset(280, 46)
	Theme.addCorner(fuelFrame, 9)
	Theme.addSoftShadow(fuelFrame)
	Theme.addPanelGradient(fuelFrame, Color3.fromRGB(30, 36, 44), Theme.Colors.Graphite, 90)
	Theme.addStroke(fuelFrame, Theme.Colors.Accent, 0.35, 2)
	fuelFrame.Parent = screenGui

	local fuelLabel = Theme.createLabel("ТОПЛИВО ДЖЕТПАКА: 100%", 11, Theme.Colors.Accent, Theme.Fonts.Bold)
	fuelLabel.AutomaticSize = Enum.AutomaticSize.None
	fuelLabel.Position = UDim2.fromOffset(12, 6)
	fuelLabel.Size = UDim2.fromOffset(256, 18)
	fuelLabel.Parent = fuelFrame
	local fuelTrack = Instance.new("Frame")
	fuelTrack.BackgroundColor3 = Theme.Colors.GraphiteLight
	fuelTrack.BorderSizePixel = 0
	fuelTrack.Position = UDim2.fromOffset(12, 30)
	fuelTrack.Size = UDim2.fromOffset(256, 8)
	Theme.addCorner(fuelTrack, 4)
	fuelTrack.Parent = fuelFrame
	local fuelFill = Instance.new("Frame")
	fuelFill.BackgroundColor3 = Theme.Colors.Accent
	fuelFill.BorderSizePixel = 0
	fuelFill.Size = UDim2.fromOffset(256, 8)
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
		crosshair.setVisible(inGame)
		if not inGame then
			achievementsWindow.close()
		end
	end
	function api.setFuel(value)
		value = math.clamp(tonumber(value) or 0, 0, 100)
		fuelFill.Size = UDim2.fromOffset(256 * (value / 100), 8)
		fuelFill.BackgroundColor3 = value <= 25 and Color3.fromRGB(235, 85, 55) or Theme.Colors.Accent
		fuelLabel.Text = string.format("ТОПЛИВО ДЖЕТПАКА: %.0f%%", value)
		fuelLabel.TextColor3 = value <= 25 and Color3.fromRGB(235, 85, 55) or Theme.Colors.Accent
	end
	function api.setCrosshairTargeting(active)
		crosshair.setTargeting(active)
	end
	function api.pulseCrosshair()
		crosshair.pulse()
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
	function api.toggleAchievements()
		if achievementsWindow.isOpen() then
			achievementsWindow.close()
		else
			if handlers.onCursor then
				handlers.onCursor(true)
			end
			achievementsWindow.open()
		end
	end

	settingsButton.Activated:Connect(function()
		if handlers.onCursor then
			handlers.onCursor(true)
		end
		if handlers.onSettings then
			handlers.onSettings()
		end
	end)
	achievementsButton.Activated:Connect(api.toggleAchievements)

	api.setInGame(false)
	api.setFuel(100)
	return api
end


return GameHud

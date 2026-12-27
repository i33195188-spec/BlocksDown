-- Окно со всеми 100 достижениями и уведомлениями об открытии.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local AchievementsData = require(ReplicatedStorage.Shared.AchievementsData)
local Theme = require(script.Parent.Theme)

local AchievementsWindow = {}

local achievementsById = {}
for _, achievement in ipairs(AchievementsData.Achievements) do
	achievementsById[achievement.Id] = achievement
end


function AchievementsWindow.create(parent, onClose)
	local window = nil
	window = Theme.createWindow(
		"ДОСТИЖЕНИЯ",
		UDim2.fromOffset(780, 650),
		UDim2.new(0.5, -390, 0.5, -325),
		function()
			if window then
				Theme.hide(window)
			end
			if onClose then
				onClose()
			end
		end
	)
	window.Name = "AchievementsWindow"
	window.Visible = false
	window.Parent = parent

	local counterLabel = Theme.createLabel("Открыто: 0 / 100", 18, Theme.Colors.Accent, Theme.Fonts.Bold)
	counterLabel.AutomaticSize = Enum.AutomaticSize.None
	counterLabel.Position = UDim2.fromOffset(24, 76)
	counterLabel.Size = UDim2.fromOffset(330, 28)
	counterLabel.Parent = window

	local scroll = Instance.new("ScrollingFrame")
	scroll.BackgroundTransparency = 1
	scroll.Position = UDim2.fromOffset(24, 116)
	scroll.Size = UDim2.fromOffset(732, 510)
	scroll.ScrollBarThickness = 5
	scroll.Parent = window
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 10)
	layout.Parent = scroll
	local padding = Instance.new("UIPadding")
	padding.PaddingRight = UDim.new(0, 6)
	padding.Parent = scroll
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		scroll.CanvasSize = UDim2.fromOffset(0, layout.AbsoluteContentSize.Y)
	end)

	local remotes = nil
	local connected = false
	local unlocked = {}
	local notified = {}
	local unlockedCount = 0
	local requestId = 0
	local notificationQueue = {}
	local notificationBusy = false

	local function ensureRemotes()
		if remotes then
			return remotes
		end
		local folder = ReplicatedStorage:FindFirstChild("BlocksDownRemotes")
		if not folder then
			return nil
		end
		local list = folder:FindFirstChild("AchievementList")
		local unlockedEvent = folder:FindFirstChild("AchievementUnlocked")
		local progressEvent = folder:FindFirstChild("AchievementProgress")
		if not list or not unlockedEvent or not progressEvent then
			return nil
		end
		remotes = { List = list, Unlocked = unlockedEvent, Progress = progressEvent }
		return remotes
	end

	local function updateProgress(progress)
		if typeof(progress) ~= "table" then
			return
		end
		unlocked = {}
		for _, id in ipairs(progress.Unlocked or {}) do
			unlocked[id] = true
		end
		unlockedCount = tonumber(progress.UnlockedCount) or 0
		counterLabel.Text = string.format("Открыто: %d / %d", unlockedCount, AchievementsData.Total)
	end

	local function createCard(achievement, index)
		local isUnlocked = unlocked[achievement.Id] == true
		local card = Instance.new("Frame")
		card.Name = "Achievement_" .. achievement.Id
		card.BackgroundColor3 = isUnlocked and Color3.fromRGB(60, 50, 20) or Theme.Colors.GraphiteLight
		card.BackgroundTransparency = isUnlocked and 0.25 or 0.45
		card.BorderSizePixel = 0
		card.Size = UDim2.fromOffset(710, 108)
		Theme.addCorner(card, 8)
		Theme.addStroke(card, isUnlocked and Theme.Colors.Accent or Theme.Colors.GraphiteLight, isUnlocked and 0.25 or 0.7, 1)

		local title = Theme.createLabel(achievement.Title, 17, isUnlocked and Theme.Colors.Accent or Theme.Colors.Text, Theme.Fonts.Bold)
		title.AutomaticSize = Enum.AutomaticSize.None
		title.Position = UDim2.fromOffset(14, 8)
		title.Size = UDim2.fromOffset(500, 25)
		title.Parent = card

		local category = Theme.createLabel(achievement.Category, 11, Theme.Colors.TextMuted, Theme.Fonts.Medium)
		category.AutomaticSize = Enum.AutomaticSize.None
		category.Position = UDim2.fromOffset(530, 10)
		category.Size = UDim2.fromOffset(160, 20)
		category.TextXAlignment = Enum.TextXAlignment.Right
		category.Parent = card

		local description = Theme.createWrappedLabel(achievement.Description, 13, Theme.Colors.TextMuted, 680, 30)
		description.Position = UDim2.fromOffset(14, 38)
		description.Parent = card

		local condition = Theme.createWrappedLabel(achievement.Condition, 12, isUnlocked and Theme.Colors.Accent or Theme.Colors.TextMuted, 560, 28)
		condition.Position = UDim2.fromOffset(14, 72)
		condition.Parent = card

		local stateLabel = Theme.createLabel(isUnlocked and "ОТКРЫТО" or "ЗАКРЫТО", 11, isUnlocked and Theme.Colors.Accent or Theme.Colors.TextMuted, Theme.Fonts.Bold)
		stateLabel.AutomaticSize = Enum.AutomaticSize.None
		stateLabel.Position = UDim2.fromOffset(590, 74)
		stateLabel.Size = UDim2.fromOffset(100, 20)
		stateLabel.TextXAlignment = Enum.TextXAlignment.Right
		stateLabel.Parent = card
		card.LayoutOrder = index
		return card
	end

	local function render()
		for _, child in ipairs(scroll:GetChildren()) do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		for index, achievement in ipairs(AchievementsData.Achievements) do
			createCard(achievement, index).Parent = scroll
		end
		counterLabel.Text = string.format("Открыто: %d / %d", unlockedCount, AchievementsData.Total)
		scroll.CanvasSize = UDim2.fromOffset(0, layout.AbsoluteContentSize.Y)
	end

	local function refresh()
		local events = ensureRemotes()
		if not events then
			return
		end
		requestId += 1
		local currentRequest = requestId
		task.spawn(function()
			local success, progress = pcall(function()
				return events.List:InvokeServer()
			end)
			if success and currentRequest == requestId then
				updateProgress(progress)
				render()
			end
		end)
	end

	local function processNotificationQueue()
		if notificationBusy or #notificationQueue == 0 then
			return
		end
		notificationBusy = true
		local achievement = table.remove(notificationQueue, 1)
		local notification = Instance.new("Frame")
		notification.BackgroundColor3 = Color3.fromRGB(70, 55, 20)
		notification.BackgroundTransparency = 0.08
		notification.BorderSizePixel = 0
		notification.Size = UDim2.fromOffset(500, 82)
		notification.Position = UDim2.new(0.5, -250, -1.2, 0)
		Theme.addCorner(notification, 10)
		Theme.addStroke(notification, Theme.Colors.Accent, 0.1, 2)
		notification.Parent = parent

		local title = Theme.createLabel("ДОСТИЖЕНИЕ ОТКРЫТО", 12, Theme.Colors.Accent, Theme.Fonts.Bold)
		title.AutomaticSize = Enum.AutomaticSize.None
		title.Position = UDim2.fromOffset(16, 8)
		title.Size = UDim2.fromOffset(460, 20)
		title.Parent = notification
		local nameLabel = Theme.createLabel(achievement.Title or achievement.Id, 19, Theme.Colors.Text, Theme.Fonts.Bold)
		nameLabel.AutomaticSize = Enum.AutomaticSize.None
		nameLabel.Position = UDim2.fromOffset(16, 32)
		nameLabel.Size = UDim2.fromOffset(460, 26)
		nameLabel.Parent = notification
		local description = Theme.createLabel(achievement.Description or "", 11, Theme.Colors.TextMuted, Theme.Fonts.Medium)
		description.AutomaticSize = Enum.AutomaticSize.None
		description.Position = UDim2.fromOffset(16, 58)
		description.Size = UDim2.fromOffset(460, 18)
		description.Parent = notification

		Theme.playUiSound("Click", 0.28)
		TweenService:Create(notification, TweenInfo.new(0.35, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
			Position = UDim2.new(0.5, -250, 0, 24),
		}):Play()
		task.wait(3)
		TweenService:Create(notification, TweenInfo.new(0.3), {
			Position = UDim2.new(0.5, -250, -1.2, 0),
			BackgroundTransparency = 1,
		}):Play()
		task.wait(0.32)
		notification:Destroy()
		notificationBusy = false
		processNotificationQueue()
	end

	local function queueNotification(achievement)
		if typeof(achievement) ~= "table" or not achievement.Id or notified[achievement.Id] then
			return
		end
		notified[achievement.Id] = true
		table.insert(notificationQueue, achievement)
		processNotificationQueue()
	end

	local function connectEvents()
		if connected or not remotes then
			return
		end
		connected = true
		remotes.Unlocked.OnClientEvent:Connect(function(achievement)
			if typeof(achievement) == "table" and achievement.Id then
				if not unlocked[achievement.Id] then
					unlocked[achievement.Id] = true
					unlockedCount += 1
				end
				counterLabel.Text = string.format("Открыто: %d / %d", unlockedCount, AchievementsData.Total)
				render()
				queueNotification(achievement)
			end
		end)
		remotes.Progress.OnClientEvent:Connect(function(progress)
			if typeof(progress) ~= "table" then
				return
			end
			local previousUnlocked = unlocked
			updateProgress(progress)
			render()
			for _, id in ipairs(progress.Unlocked or {}) do
				if not previousUnlocked[id] then
					queueNotification(achievementsById[id])
				end
			end
		end)
	end

	local function connectWhenReady()
		task.spawn(function()
			for _ = 1, 20 do
				if ensureRemotes() then
					connectEvents()
					refresh()
					return
				end
				task.wait(0.5)
			end
		end)
	end

	local api = {}
	function api.open()
		Theme.show(window)
		if ensureRemotes() then
			connectEvents()
			refresh()
		else
			connectWhenReady()
		end
	end
	function api.close()
		Theme.hide(window)
		if onClose then
			onClose()
		end
	end
	function api.toggle()
		if window.Visible then
			api.close()
		else
			api.open()
		end
	end
	function api.isOpen()
		return window.Visible
	end
	function api.handleEscape()
		if window.Visible then
			api.close()
			return true
		end
		return false
	end
	function api.refresh()
		if ensureRemotes() then
			connectEvents()
			refresh()
		else
			connectWhenReady()
		end
	end

	render()
	return api
end


return AchievementsWindow

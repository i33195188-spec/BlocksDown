-- Окно со всеми 100 достижениями и уведомлениями об открытии.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local AchievementsData = require(ReplicatedStorage.Shared.AchievementsData)
local Theme = require(script.Parent.Theme)

local AchievementsWindow = {}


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
	local toastSlots = {}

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

	local toastQueue = {}
	local processToastQueue = nil

	local function acquireToastSlot()
		for slot = 1, 2 do
			if not toastSlots[slot] then
				toastSlots[slot] = true
				return slot
			end
		end
		return nil
	end


	local function showNotification(achievement)
		local slot = acquireToastSlot()
		if not slot then
			table.insert(toastQueue, achievement)
			return
		end

		local notification = Instance.new("Frame")
		notification.BackgroundColor3 = Color3.fromRGB(70, 55, 20)
		notification.BackgroundTransparency = 0.08
		notification.BorderSizePixel = 0
		notification.Size = UDim2.fromOffset(260, 54)
		notification.Position = UDim2.new(1, 20, 0, 72 + (slot - 1) * 62)
		notification.Active = false
		notification.ZIndex = 30
		Theme.addCorner(notification, 8)
		Theme.addStroke(notification, Theme.Colors.Accent, 0.1, 1)
		notification.Parent = parent

		local title = Theme.createLabel("ДОСТИЖЕНИЕ ОТКРЫТО", 9, Theme.Colors.Accent, Theme.Fonts.Bold)
		title.AutomaticSize = Enum.AutomaticSize.None
		title.Position = UDim2.fromOffset(10, 4)
		title.Size = UDim2.fromOffset(240, 12)
		title.Parent = notification
		local nameLabel = Theme.createLabel(achievement.Title or achievement.Id, 13, Theme.Colors.Text, Theme.Fonts.Bold)
		nameLabel.AutomaticSize = Enum.AutomaticSize.None
		nameLabel.Position = UDim2.fromOffset(10, 18)
		nameLabel.Size = UDim2.fromOffset(240, 18)
		nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
		nameLabel.Parent = notification
		local description = Theme.createLabel(achievement.Description or "", 8, Theme.Colors.TextMuted, Theme.Fonts.Medium)
		description.AutomaticSize = Enum.AutomaticSize.None
		description.Position = UDim2.fromOffset(10, 38)
		description.Size = UDim2.fromOffset(240, 12)
		description.TextTruncate = Enum.TextTruncate.AtEnd
		description.Parent = notification
		for _, label in ipairs({ title, nameLabel, description }) do
			label.ZIndex = 31
		end

		local targetPosition = UDim2.new(1, -280, 0, 72 + (slot - 1) * 62)
		TweenService:Create(notification, TweenInfo.new(0.25, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
			Position = targetPosition,
		}):Play()
		Theme.playUiSound("Click", 0.28)
		task.delay(2.5, function()
			if not notification.Parent then
				toastSlots[slot] = nil
				if processToastQueue then processToastQueue() end
				return
			end
			TweenService:Create(notification, TweenInfo.new(0.2), {
				Position = UDim2.new(1, 20, 0, 72 + (slot - 1) * 62),
				BackgroundTransparency = 1,
			}):Play()
			task.delay(0.22, function()
				if notification.Parent then
					notification:Destroy()
				end
				toastSlots[slot] = nil
				if processToastQueue then processToastQueue() end
			end)
		end)
	end


	processToastQueue = function()
		if #toastQueue == 0 then
			return
		end
		showNotification(table.remove(toastQueue, 1))
	end


	local function queueNotification(achievement)
		if typeof(achievement) ~= "table" or not achievement.Id or notified[achievement.Id] then
			return
		end
		notified[achievement.Id] = true
		showNotification(achievement)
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
			updateProgress(progress)
			render()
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
	-- Подписка начинается сразу, окно достижений необязательно открывать.
	connectWhenReady()
	return api
end


return AchievementsWindow

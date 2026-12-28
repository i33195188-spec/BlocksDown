-- Окно предупреждения о новом воксельном движке.
-- Кнопка открывается после обратного отсчёта и возвращает управление вызывающему коду.

local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)

local WelcomeWindow = {}

local WAIT_COLOR = Color3.fromRGB(70, 75, 82)
local READY_COLOR = Color3.fromRGB(245, 175, 25)


function WelcomeWindow.create(parent, onClose)
	local window = Instance.new("Frame")
	window.Name = "WelcomeWarning"
	window.BackgroundColor3 = Theme.Colors.Graphite
	window.BackgroundTransparency = 0.12
	window.BorderSizePixel = 0
	window.Position = UDim2.new(0.5, -310, 0.5, -160)
	window.Size = UDim2.fromOffset(620, 320)
	window.ZIndex = 20
	window.Visible = false
	Theme.addCorner(window, 12)
	Theme.addStroke(window, Theme.Colors.Accent, 0.15, 2)
	window.Parent = parent

	local titleLabel = Theme.createLabel("ВНИМАНИЕ: НОВЫЙ ДВИЖОК BLOCKS DOWN", 22, Theme.Colors.Accent, Theme.Fonts.Bold)
	titleLabel.AutomaticSize = Enum.AutomaticSize.None
	titleLabel.Position = UDim2.fromOffset(30, 24)
	titleLabel.Size = UDim2.fromOffset(560, 64)
	titleLabel.TextWrapped = true
	titleLabel.TextXAlignment = Enum.TextXAlignment.Center
	titleLabel.TextYAlignment = Enum.TextYAlignment.Center
	titleLabel.Parent = window

	local divider = Theme.createGradientDivider(560)
	divider.Position = UDim2.fromOffset(30, 94)
	divider.Parent = window

	local textLabel = Theme.createWrappedLabel(
		"Игра работает на новом воксельном движке. Сейчас возможны баги и недоработки — с каждым обновлением ошибок будет меньше, а новых механик и приколюшек станет больше!",
		16,
		Theme.Colors.Text,
		560,
		112
	)
	textLabel.Position = UDim2.fromOffset(30, 110)
	textLabel.TextXAlignment = Enum.TextXAlignment.Center
	textLabel.Parent = window

	local closeButton = Theme.createButton("ПОНЯТНО (3)", UDim2.fromOffset(180, 48), 16)
	closeButton.Name = "WelcomeCloseButton"
	closeButton.Position = UDim2.fromOffset(220, 244)
	closeButton.BackgroundColor3 = WAIT_COLOR
	closeButton.BackgroundTransparency = 0.1
	closeButton.Active = false
	closeButton.Parent = window

	-- Градиент фабрики кнопки перекрывал бы серый и оранжевый цвет countdown.
	local buttonGradient = closeButton:FindFirstChildOfClass("UIGradient")
	if buttonGradient then
		buttonGradient:Destroy()
	end

	local countdownVersion = 0
	local closing = false

	local function countdownIsCurrent(version)
		return version == countdownVersion and window.Visible and window.Parent ~= nil
	end

	local function startCountdown()
		countdownVersion += 1
		local version = countdownVersion
		closing = false
		closeButton.Active = false
		closeButton.BackgroundColor3 = WAIT_COLOR
		closeButton.Text = "ПОНЯТНО (3)"

		task.spawn(function()
			task.wait(1)
			if not countdownIsCurrent(version) then return end
			closeButton.Text = "ПОНЯТНО (2)"

			task.wait(1)
			if not countdownIsCurrent(version) then return end
			closeButton.Text = "ПОНЯТНО (1)"

			task.wait(1)
			if not countdownIsCurrent(version) then return end
			closeButton.Text = "ПОНЯТНО"
			local colorTween = TweenService:Create(closeButton, TweenInfo.new(0.35, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
				BackgroundColor3 = READY_COLOR,
			})
			colorTween:Play()
			colorTween.Completed:Connect(function()
				if countdownIsCurrent(version) then
					closeButton.Active = true
				end
			end)
		end)
	end

	window:GetPropertyChangedSignal("Visible"):Connect(function()
		if window.Visible then
			startCountdown()
		else
			countdownVersion += 1
			closeButton.Active = false
		end
	end)

	closeButton.Activated:Connect(function()
		if closing or not closeButton.Active then
			return
		end
		closing = true
		countdownVersion += 1
		closeButton.Active = false
		Theme.hide(window)

		-- Callback вызывается только после завершения анимации закрытия.
		task.spawn(function()
			while window.Parent and window.Visible do
				task.wait(0.01)
			end
			if not window.Parent then
				return
			end
			if onClose then
				onClose()
			end
		end)
	end)

	return window
end


return WelcomeWindow

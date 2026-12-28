-- Окно предупреждения о новом воксельном движке.
-- Появляется поверх главного меню и плавно закрывается кнопкой «ПОНЯТНО».

local Theme = require(script.Parent.Theme)

local WelcomeWindow = {}


function WelcomeWindow.create(parent)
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

	local closeButton = Theme.createButton("ПОНЯТНО", UDim2.fromOffset(180, 48), 16)
	closeButton.Position = UDim2.fromOffset(220, 244)
	closeButton.Parent = window
	closeButton.Activated:Connect(function()
		Theme.hide(window)
	end)

	return window
end


return WelcomeWindow

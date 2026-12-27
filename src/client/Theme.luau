-- Визуальная тема интерфейса "BLOCKS DOWN".
-- Палитра, шрифты и фабрики элементов с плавными анимациями через TweenService.

local TweenService = game:GetService("TweenService")

local Theme = {}

-- Палитра: тёмно-графитовые полупрозрачные плашки и оранжево-жёлтый акцент.
Theme.Colors = {
	Graphite = Color3.fromRGB(22, 26, 30),
	GraphiteLight = Color3.fromRGB(40, 46, 52),
	Accent = Color3.fromRGB(245, 175, 25),
	Text = Color3.fromRGB(240, 240, 240),
	TextMuted = Color3.fromRGB(158, 166, 173),
}

-- Шрифты надписей.
Theme.Fonts = {
	Bold = Enum.Font.GothamBold,
	Medium = Enum.Font.GothamMedium,
}

Theme.CornerRadius = 8
Theme.WindowTransparency = 0.15

local appearTweenInfo = TweenInfo.new(0.25, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out)
local buttonTweenInfo = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- Целевая видимость окон (слабые ключи, чтобы не удерживать удалённые элементы).
local targetVisibility = setmetatable({}, { __mode = "k" })


-- Скругление углов любого GUI-элемента.
function Theme.addCorner(instance, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end


-- Надпись автоматического размера (заголовки, названия пунктов).
function Theme.createLabel(text, textSize, color, font)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = font
	label.Text = text
	label.TextColor3 = color
	label.TextSize = textSize
	label.TextWrapped = false
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.AutomaticSize = Enum.AutomaticSize.XY

	-- Ограничение размера текста, чтобы надпись не обрезалась.
	local sizeConstraint = Instance.new("UITextSizeConstraint")
	sizeConstraint.MaxTextSize = textSize
	sizeConstraint.Parent = label
	return label
end


-- Надпись с переносом строки в фиксированной области (описания настроек).
function Theme.createWrappedLabel(text, textSize, color, width, height)
	local label = Theme.createLabel(text, textSize, color, Theme.Fonts.Medium)
	label.AutomaticSize = Enum.AutomaticSize.None
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.Size = UDim2.fromOffset(width, height)
	return label
end


-- Кнопка-плашка: при наведении плавно увеличивается и становится непрозрачной,
-- при клике слегка сжимается. Размеры задаются в пикселях (UDim2.fromOffset).
function Theme.createButton(text, size, textSize, onClick)
	local button = Instance.new("TextButton")
	button.BackgroundColor3 = Theme.Colors.Graphite
	button.BackgroundTransparency = Theme.WindowTransparency
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Font = Theme.Fonts.Bold
	button.Text = text
	button.TextColor3 = Theme.Colors.Text
	button.TextSize = textSize
	button.Size = size
	Theme.addCorner(button, Theme.CornerRadius)

	local sizeConstraint = Instance.new("UITextSizeConstraint")
	sizeConstraint.MaxTextSize = textSize
	sizeConstraint.Parent = button

	local baseSize = size
	local isHovered = false
	local sizeTween = nil

	local function tweenSize(targetSize)
		if sizeTween then
			sizeTween:Cancel()
		end
		sizeTween = TweenService:Create(button, buttonTweenInfo, { Size = targetSize })
		sizeTween:Play()
	end

	local function growSize()
		return UDim2.fromOffset(baseSize.X.Offset + 6, baseSize.Y.Offset + 3)
	end

	button.MouseEnter:Connect(function()
		isHovered = true
		tweenSize(growSize())
		TweenService:Create(button, buttonTweenInfo, { BackgroundTransparency = 0 }):Play()
	end)
	button.MouseLeave:Connect(function()
		isHovered = false
		tweenSize(baseSize)
		TweenService:Create(button, buttonTweenInfo, { BackgroundTransparency = Theme.WindowTransparency }):Play()
	end)
	button.MouseButton1Down:Connect(function()
		tweenSize(UDim2.fromOffset(baseSize.X.Offset - 2, baseSize.Y.Offset - 2))
	end)
	button.MouseButton1Up:Connect(function()
		tweenSize(isHovered and growSize() or baseSize)
	end)
	if onClick then
		button.Activated:Connect(onClick)
	end
	return button
end


-- Оконная плашка с заголовком и кнопкой закрытия.
function Theme.createWindow(title, size, position, onClose)
	local window = Instance.new("Frame")
	window.BackgroundColor3 = Theme.Colors.Graphite
	window.BackgroundTransparency = Theme.WindowTransparency
	window.BorderSizePixel = 0
	window.Size = size
	window.Position = position
	Theme.addCorner(window, 12)

	local titleLabel = Theme.createLabel(title, 24, Theme.Colors.Text, Theme.Fonts.Bold)
	titleLabel.Position = UDim2.fromOffset(24, 20)
	titleLabel.Parent = window

	local closeButton = Instance.new("TextButton")
	closeButton.BackgroundTransparency = 1
	closeButton.AutoButtonColor = false
	closeButton.Font = Theme.Fonts.Bold
	closeButton.Text = "×"
	closeButton.TextColor3 = Theme.Colors.TextMuted
	closeButton.TextSize = 22
	closeButton.Size = UDim2.fromOffset(36, 36)
	closeButton.Position = UDim2.fromOffset(size.X.Offset - 52, 14)
	closeButton.Parent = window
	closeButton.MouseEnter:Connect(function()
		closeButton.TextColor3 = Theme.Colors.Accent
	end)
	closeButton.MouseLeave:Connect(function()
		closeButton.TextColor3 = Theme.Colors.TextMuted
	end)
	closeButton.Activated:Connect(function()
		if onClose then
			onClose()
		end
	end)
	return window
end


-- Собирает потомков, чью прозрачность нужно анимировать вместе с окном.
local function collectFadeInstances(gui)
	local result = {}
	for _, descendant in ipairs(gui:GetDescendants()) do
		if descendant:IsA("TextLabel") or descendant:IsA("TextButton") then
			if descendant.BackgroundTransparency < 1 then
				table.insert(result, { instance = descendant, property = "BackgroundTransparency" })
			end
			table.insert(result, { instance = descendant, property = "TextTransparency" })
		elseif descendant:IsA("ImageLabel") then
			if descendant.ImageTransparency < 1 then
				table.insert(result, { instance = descendant, property = "ImageTransparency" })
			end
		elseif descendant:IsA("Frame") or descendant:IsA("ScrollingFrame") then
			if descendant.BackgroundTransparency < 1 then
				table.insert(result, { instance = descendant, property = "BackgroundTransparency" })
			end
		end
	end
	return result
end


-- Плавное появление: выезд со сдвигом в бок, лёгкое увеличение и проявление.
function Theme.animateAppear(gui)
	targetVisibility[gui] = true
	local basePosition = gui.Position
	local baseSize = gui.Size
	local baseBackgroundTransparency = gui.BackgroundTransparency

	local fadeInstances = collectFadeInstances(gui)
	local startValues = {}
	for _, entry in ipairs(fadeInstances) do
		startValues[entry] = entry.instance[entry.property]
		entry.instance[entry.property] = 1
	end

	gui.Position = UDim2.new(basePosition.X.Scale, basePosition.X.Offset - 48, basePosition.Y.Scale, basePosition.Y.Offset)
	gui.Size = UDim2.new(baseSize.X.Scale, baseSize.X.Offset * 0.96, baseSize.Y.Scale, baseSize.Y.Offset * 0.96)
	gui.BackgroundTransparency = 1

	TweenService:Create(gui, appearTweenInfo, {
		Position = basePosition,
		Size = baseSize,
		BackgroundTransparency = baseBackgroundTransparency,
	}):Play()
	for _, entry in ipairs(fadeInstances) do
		TweenService:Create(entry.instance, appearTweenInfo, { [entry.property] = startValues[entry] }):Play()
	end
end


-- Плавное скрытие: возврат сдвига и уменьшение, после завершения окно скрывается.
function Theme.animateDisappear(gui)
	targetVisibility[gui] = false
	local basePosition = gui.Position
	local baseSize = gui.Size
	local baseBackgroundTransparency = gui.BackgroundTransparency

	local fadeInstances = collectFadeInstances(gui)
	local targetValues = {}
	for _, entry in ipairs(fadeInstances) do
		targetValues[entry] = entry.instance[entry.property]
	end

	local tween = TweenService:Create(gui, appearTweenInfo, {
		Position = UDim2.new(basePosition.X.Scale, basePosition.X.Offset - 48, basePosition.Y.Scale, basePosition.Y.Offset),
		Size = UDim2.new(baseSize.X.Scale, baseSize.X.Offset * 0.96, baseSize.Y.Scale, baseSize.Y.Offset * 0.96),
		BackgroundTransparency = 1,
	})
	tween:Play()
	for _, entry in ipairs(fadeInstances) do
		TweenService:Create(entry.instance, appearTweenInfo, { [entry.property] = 1 }):Play()
	end
	tween.Completed:Connect(function()
		-- Если окно успели открыть заново, не трогаем его состояние.
		if targetVisibility[gui] == false then
			gui.Visible = false
			gui.Position = basePosition
			gui.Size = baseSize
			gui.BackgroundTransparency = baseBackgroundTransparency
			for _, entry in ipairs(fadeInstances) do
				entry.instance[entry.property] = targetValues[entry]
			end
		end
	end)
end


-- Плавно показывает окно (повторный вызов игнорируется).
function Theme.show(gui)
	if targetVisibility[gui] then
		return
	end
	gui.Visible = true
	Theme.animateAppear(gui)
end


-- Плавно скрывает окно.
function Theme.hide(gui)
	if targetVisibility[gui] == false or not gui.Visible then
		return
	end
	Theme.animateDisappear(gui)
end


return Theme

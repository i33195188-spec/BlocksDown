-- Визуальная тема интерфейса "BLOCKS DOWN".
-- Палитра, шрифты, звуковые эффекты и фабрики элементов с анимациями через TweenService.

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Theme = {}

-- Палитра: тёмно-графитовые полупрозрачные плашки и оранжево-жёлтый акцент.
Theme.Colors = {
	Graphite = Color3.fromRGB(18, 22, 28),
	GraphiteLight = Color3.fromRGB(38, 44, 52),
	Accent = Color3.fromRGB(255, 165, 0),
	AccentLight = Color3.fromRGB(255, 215, 70),
	AccentDeep = Color3.fromRGB(255, 95, 0),
	Text = Color3.fromRGB(240, 240, 240),
	TextMuted = Color3.fromRGB(180, 188, 195),
	NeonBlue = Color3.fromRGB(80, 190, 255),
	Gold = Color3.fromRGB(255, 215, 70),
	Danger = Color3.fromRGB(235, 85, 55),
}

-- Шрифты надписей, включая массивный чёрный начерк для заголовков.
Theme.Fonts = {
	Black = Enum.Font.GothamBlack,
	Bold = Enum.Font.GothamBold,
	Medium = Enum.Font.GothamMedium,
}

Theme.CornerRadius = 8
Theme.WindowTransparency = 0.15

-- ID звуков интерфейса вынесены в тему, чтобы легко заменить их своими ассетами.
-- ID из официальных туториалов Roblox по Sound/Tool audio.
Theme.SoundIds = {
	Hover = "rbxassetid://282906960",
	Click = "rbxassetid://6895079853",
	Impact = "rbxassetid://5801257793",
	Error = "rbxassetid://9120386436",
}

local appearTweenInfo = TweenInfo.new(0.25, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out)
local buttonTweenInfo = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- Целевая видимость окон (слабые ключи, чтобы не удерживать удалённые элементы).
local targetVisibility = setmetatable({}, { __mode = "k" })
local lockedAnimationIds = setmetatable({}, { __mode = "k" })
local uiSounds = {}
local pendingSounds = {}


local function applyZIndexTree(gui, baseZIndex)
	gui.ZIndex = baseZIndex
	for _, descendant in ipairs(gui:GetDescendants()) do
		if descendant:IsA("GuiObject") then
			if descendant:IsA("TextLabel") or descendant:IsA("TextButton") or descendant:IsA("ImageLabel") or descendant:IsA("ImageButton") then
				descendant.ZIndex = baseZIndex + 2
			else
				descendant.ZIndex = baseZIndex + 1
			end
		end
	end
end


-- Не вызываем Play до загрузки звука и не оставляем висящих обработчиков Loaded.
local function playSoundWhenLoaded(sound)
	if not sound then
		return
	end
	if sound.IsLoaded then
		pcall(function()
			sound:Play()
		end)
		return
	end
	if pendingSounds[sound] then
		return
	end
	pendingSounds[sound] = true
	local connection = nil
	connection = sound.Loaded:Connect(function()
		pendingSounds[sound] = nil
		if connection then
			connection:Disconnect()
		end
		if sound.Parent then
			pcall(function()
				sound:Play()
			end)
		end
	end)
	task.delay(3, function()
		pendingSounds[sound] = nil
		if connection then
			connection:Disconnect()
		end
	end)
end


-- Скругление углов любого GUI-элемента.
function Theme.addCorner(instance, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end


-- Тонкая рамка вокруг плашки или окна.
function Theme.addStroke(instance, color, transparency, thickness)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Transparency = transparency
	stroke.Thickness = thickness or 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = instance
	return stroke
end


function Theme.addPanelGradient(instance, firstColor, secondColor, rotation)
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, firstColor),
		ColorSequenceKeypoint.new(1, secondColor),
	})
	gradient.Rotation = rotation or 90
	gradient.Parent = instance
	return gradient
end


function Theme.addSoftShadow(instance)
	local shadow = Instance.new("UIStroke")
	shadow.Color = Color3.fromRGB(0, 0, 0)
	shadow.Transparency = 0.72
	shadow.Thickness = 4
	shadow.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	shadow.Parent = instance
	return shadow
end


-- Переиспользуемые звуки наведения и нажатия через SoundService.
function Theme.playUiSound(name, volume)
	local soundId = Theme.SoundIds[name]
	if not soundId then
		return
	end
	local sound = uiSounds[name]
	if not sound then
		sound = Instance.new("Sound")
		sound.Name = "Ui" .. name
		sound.Looped = false
		local success = pcall(function()
			sound.SoundId = soundId
			sound.Parent = SoundService
		end)
		if not success then
			sound:Destroy()
			return
		end
		uiSounds[name] = sound
	end
	sound.Volume = volume or (name == "Click" and 0.5 or (name == "Hover" and 0.12 or 0.22))
	sound.PlaybackSpeed = name == "Error" and 0.65 or (name == "Click" and 1.1 or (name == "Impact" and 0.85 or 1))
	pcall(function()
		sound:Stop()
		sound.TimePosition = 0
	end)
	playSoundWhenLoaded(sound)
end


-- Надпись автоматического размера (заголовки, названия пунктов).
function Theme.createLabel(text, textSize, color, font)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = font
	label.Text = text
	label.TextColor3 = color
	label.TextTransparency = 0
	label.TextSize = textSize
	label.TextWrapped = false
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.AutomaticSize = Enum.AutomaticSize.XY
	label.ZIndex = 11

	-- Ограничение размера текста, чтобы надпись не обрезалась.
	local sizeConstraint = Instance.new("UITextSizeConstraint")
	sizeConstraint.MaxTextSize = textSize
	sizeConstraint.Parent = label
	return label
end


-- Мягкая тёмная обводка даёт заголовку объёмную тень без дублирования надписей.
function Theme.addTitleShadow(label)
	label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	label.TextStrokeTransparency = 0.55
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


-- Маленькая техническая плашка над главным заголовком.
function Theme.createBadge(text)
	local badge = Instance.new("Frame")
	badge.BackgroundColor3 = Theme.Colors.Graphite
	badge.BackgroundTransparency = 0.25
	badge.BorderSizePixel = 0
	badge.Size = UDim2.fromOffset(380, 26)
	Theme.addCorner(badge, 4)
	Theme.addStroke(badge, Theme.Colors.Accent, 0.55, 1)

	local label = Theme.createLabel(text, 11, Theme.Colors.Accent, Theme.Fonts.Medium)
	label.AutomaticSize = Enum.AutomaticSize.None
	label.Size = UDim2.fromScale(1, 1)
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.Parent = badge
	return badge
end


-- Тонкая разделительная линия с оранжево-жёлтым градиентом.
function Theme.createGradientDivider(width)
	local divider = Instance.new("Frame")
	divider.BackgroundColor3 = Theme.Colors.Accent
	divider.BackgroundTransparency = 0
	divider.BorderSizePixel = 0
	divider.Size = UDim2.fromOffset(width, 2)
	divider.ZIndex = 0

	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 165, 0)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 215, 70)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 95, 0)),
	})
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 0.85),
	})
	gradient.Parent = divider
	return divider
end


-- Кнопка-плашка: при наведении плавно увеличивается и становится непрозрачной,
-- при клике слегка сжимается. Размеры задаются в пикселях (UDim2.fromOffset).
function Theme.createButton(text, size, textSize, onClick)
	local button = Instance.new("TextButton")
	button.BackgroundColor3 = Color3.fromRGB(30, 35, 42)
	button.BackgroundTransparency = 0.1
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Font = Theme.Fonts.Bold
	button.Text = text
	button.TextColor3 = Theme.Colors.Text
	button.TextTransparency = 0
	button.TextSize = textSize
	button.Size = size
	button.ZIndex = 12
	Theme.addCorner(button, Theme.CornerRadius)
	local stroke = Theme.addStroke(button, Theme.Colors.GraphiteLight, 0.7, 1)
	Theme.addSoftShadow(button)
	Theme.addPanelGradient(button, Color3.fromRGB(30, 35, 42), Color3.fromRGB(48, 55, 65), 90)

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
		TweenService:Create(stroke, buttonTweenInfo, { Color = Theme.Colors.Accent, Transparency = 0.2 }):Play()
		Theme.playUiSound("Hover")
	end)
	button.MouseLeave:Connect(function()
		isHovered = false
		tweenSize(baseSize)
		TweenService:Create(button, buttonTweenInfo, { BackgroundTransparency = 0.1 }):Play()
		TweenService:Create(stroke, buttonTweenInfo, { Color = Theme.Colors.GraphiteLight, Transparency = 0.7 }):Play()
	end)
	button.MouseButton1Down:Connect(function()
		tweenSize(UDim2.fromOffset(baseSize.X.Offset - 2, baseSize.Y.Offset - 2))
		Theme.playUiSound("Click")
	end)
	button.MouseButton1Up:Connect(function()
		tweenSize(isHovered and growSize() or baseSize)
	end)
	if onClick then
		button.Activated:Connect(onClick)
	end
	return button
end


-- Красная подсветка и shake заблокированной кнопки с возвратом через 0,5 секунды.
local function shakeLockedButton(button, stroke)
	local animationId = (lockedAnimationIds[button] or 0) + 1
	lockedAnimationIds[button] = animationId
	local lockedRed = Color3.fromRGB(235, 55, 55)

	button.BackgroundColor3 = lockedRed
	button.BackgroundTransparency = 0.05
	stroke.Color = lockedRed
	stroke.Transparency = 0.1

	task.delay(0.5, function()
		if lockedAnimationIds[button] ~= animationId or not button.Parent then
			return
		end
		TweenService:Create(button, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundColor3 = Color3.fromRGB(30, 35, 42),
			BackgroundTransparency = 0.1,
		}):Play()
		TweenService:Create(stroke, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Color = Theme.Colors.GraphiteLight,
			Transparency = 0.7,
		}):Play()
	end)

	task.spawn(function()
		for _, angle in ipairs({ -4, 4, -3, 3, -2, 0 }) do
			if lockedAnimationIds[button] ~= animationId or not button.Parent then
				return
			end
			TweenService:Create(button, TweenInfo.new(0.07), { Rotation = angle }):Play()
			task.wait(0.07)
		end
	end)
end


-- Сложная кнопка главного меню: подложка, индикатор, заголовок,
-- описание, тактическая стрелка и звуки взаимодействия.
function Theme.createMenuButton(title, description, size, onClick, locked)
	local button = Instance.new("TextButton")
	button.BackgroundColor3 = Color3.fromRGB(30, 35, 42)
	button.BackgroundTransparency = 0.1
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Text = ""
	button.TextTransparency = 0
	button.Size = size
	button.ZIndex = 12
	Theme.addCorner(button, 10)
	local stroke = Theme.addStroke(button, Theme.Colors.GraphiteLight, 0.7, 1)
	Theme.addSoftShadow(button)
	Theme.addPanelGradient(button, Color3.fromRGB(30, 35, 42), Color3.fromRGB(48, 55, 65), 90)

	local indicator = Instance.new("Frame")
	indicator.BackgroundColor3 = Theme.Colors.GraphiteLight
	indicator.BackgroundTransparency = 0.35
	indicator.BorderSizePixel = 0
	indicator.Position = UDim2.fromOffset(0, 8)
	indicator.Size = UDim2.new(0, 4, 1, -16)
	indicator.ZIndex = 13
	Theme.addCorner(indicator, 2)
	indicator.Parent = button

	local titleLabel = Theme.createLabel(title, 18, Theme.Colors.Text, Theme.Fonts.Black)
	Theme.addTitleShadow(titleLabel)
	titleLabel.Position = UDim2.fromOffset(20, 10)
	titleLabel.ZIndex = 13
	titleLabel.Parent = button

	local descriptionLabel = Theme.createWrappedLabel(description, 12, Theme.Colors.TextMuted, 230, 20)
	descriptionLabel.Position = UDim2.fromOffset(20, 40)
	descriptionLabel.TextWrapped = false
	descriptionLabel.ZIndex = 13
	descriptionLabel.TextYAlignment = Enum.TextYAlignment.Center
	descriptionLabel.Parent = button

	local arrowX = size.X.Offset - 42
	local arrowY = (size.Y.Offset - 24) / 2
	local arrow = Theme.createLabel(">", 20, Theme.Colors.TextMuted, Theme.Fonts.Bold)
	arrow.AutomaticSize = Enum.AutomaticSize.None
	arrow.Size = UDim2.fromOffset(24, 24)
	arrow.Position = UDim2.fromOffset(arrowX, arrowY)
	arrow.ZIndex = 13
	arrow.TextXAlignment = Enum.TextXAlignment.Center
	arrow.Parent = button

	if locked then
		-- Кнопка остаётся Active, чтобы при клике показать ошибку и вибрацию.
		button.BackgroundTransparency = 0.1
		titleLabel.Text = "🔒 " .. title
		titleLabel.TextColor3 = Theme.Colors.TextMuted
		descriptionLabel.Text = "ЗАКРЫТО ДО СЛЕДУЮЩЕГО ОБНОВЛЕНИЯ"
		descriptionLabel.TextColor3 = Theme.Colors.Accent
		descriptionLabel.TextSize = 10
		arrow.Text = ""
	end

	local baseSize = size
	local isHovered = false
	local isPressed = false
	local sizeTween = nil
	local indicatorTween = nil
	local arrowTween = nil

	local function replaceTween(currentTween, instance, properties)
		if currentTween then
			currentTween:Cancel()
		end
		local tween = TweenService:Create(instance, buttonTweenInfo, properties)
		tween:Play()
		return tween
	end

	local function updateButton()
		local targetSize = baseSize
		if isPressed then
			targetSize = UDim2.fromOffset(baseSize.X.Offset - 2, baseSize.Y.Offset - 2)
		elseif isHovered then
			targetSize = UDim2.fromOffset(baseSize.X.Offset + 4, baseSize.Y.Offset + 2)
		end
		sizeTween = replaceTween(sizeTween, button, {
			Size = targetSize,
			BackgroundTransparency = isHovered and 0 or 0.1,
		})
	end

	local function updateIndicator()
		indicatorTween = replaceTween(indicatorTween, indicator, {
			Size = isHovered and UDim2.new(0, 7, 1, -16) or UDim2.new(0, 4, 1, -16),
			BackgroundColor3 = isHovered and Theme.Colors.Accent or Theme.Colors.GraphiteLight,
			BackgroundTransparency = isHovered and 0 or 0.35,
		})
		stroke.Color = isHovered and Theme.Colors.Accent or Theme.Colors.GraphiteLight
		stroke.Transparency = isHovered and 0.25 or 0.7
	end

	local function updateArrow()
		arrowTween = replaceTween(arrowTween, arrow, {
			Position = UDim2.fromOffset(isHovered and arrowX + 7 or arrowX, arrowY),
			TextColor3 = isHovered and Theme.Colors.Accent or Theme.Colors.TextMuted,
		})
	end

	button.MouseEnter:Connect(function()
		if locked then
			return
		end
		isHovered = true
		updateButton()
		updateIndicator()
		updateArrow()
		Theme.playUiSound("Hover")
	end)
	button.MouseLeave:Connect(function()
		if locked then
			return
		end
		isHovered = false
		isPressed = false
		updateButton()
		updateIndicator()
		updateArrow()
	end)
	button.MouseButton1Down:Connect(function()
		if locked then
			return
		end
		isPressed = true
		updateButton()
		Theme.playUiSound("Click")
	end)
	button.MouseButton1Up:Connect(function()
		if locked then
			return
		end
		isPressed = false
		updateButton()
	end)
	if locked then
		button.Activated:Connect(function()
			Theme.playUiSound("Error")
			shakeLockedButton(button, stroke)
		end)
	elseif onClick then
		button.Activated:Connect(onClick)
	end
	return button
end


-- Декоративные уголки-скобки по краям оконной рамки.
local function addCornerBrackets(window, size)
	local bracketColor = Theme.Colors.Accent
	local function bracket(position, bracketSize)
		local part = Instance.new("Frame")
		part.BackgroundColor3 = bracketColor
		part.BackgroundTransparency = 0.35
		part.BorderSizePixel = 0
		part.Position = position
		part.Size = bracketSize
		part.Active = false
		part.Parent = window
	end
	local right = size.X.Offset
	local bottom = size.Y.Offset
	bracket(UDim2.fromOffset(8, 8), UDim2.fromOffset(18, 2))
	bracket(UDim2.fromOffset(8, 8), UDim2.fromOffset(2, 18))
	bracket(UDim2.fromOffset(right - 26, 8), UDim2.fromOffset(18, 2))
	bracket(UDim2.fromOffset(right - 10, 8), UDim2.fromOffset(2, 18))
	bracket(UDim2.fromOffset(8, bottom - 10), UDim2.fromOffset(18, 2))
	bracket(UDim2.fromOffset(8, bottom - 26), UDim2.fromOffset(2, 18))
	bracket(UDim2.fromOffset(right - 26, bottom - 10), UDim2.fromOffset(18, 2))
	bracket(UDim2.fromOffset(right - 10, bottom - 26), UDim2.fromOffset(2, 18))
end


-- Оконная плашка с шапкой, градиентной линией и декоративными уголками.
function Theme.createWindow(title, size, position, onClose)
	local window = Instance.new("Frame")
	window.BackgroundColor3 = Theme.Colors.Graphite
	window.BackgroundTransparency = Theme.WindowTransparency
	window.BorderSizePixel = 0
	window.Size = size
	window.ZIndex = 20
	window.Position = position
	Theme.addCorner(window, 12)
	Theme.addSoftShadow(window)
	Theme.addPanelGradient(window, Color3.fromRGB(30, 36, 44), Theme.Colors.Graphite, 90)
	Theme.addStroke(window, Theme.Colors.Accent, 0.35, 2)
	addCornerBrackets(window, size)

	local titleLabel = Theme.createLabel(title, 24, Theme.Colors.Text, Theme.Fonts.Bold)
	titleLabel.Position = UDim2.fromOffset(24, 16)
	titleLabel.Parent = window

	local subtitleLabel = Theme.createLabel("BLOCKS DOWN // SYSTEM", 10, Theme.Colors.TextMuted, Theme.Fonts.Medium)
	subtitleLabel.Position = UDim2.fromOffset(24, 46)
	subtitleLabel.Parent = window

	local divider = Theme.createGradientDivider(size.X.Offset - 48)
	divider.Position = UDim2.fromOffset(24, 64)
	divider.Parent = window

	local closeButton = Instance.new("TextButton")
	closeButton.BackgroundColor3 = Color3.fromRGB(30, 35, 42)
	closeButton.BackgroundTransparency = 0.1
	closeButton.AutoButtonColor = false
	closeButton.Font = Theme.Fonts.Bold
	closeButton.Text = "×"
	closeButton.TextColor3 = Theme.Colors.TextMuted
	closeButton.TextTransparency = 0
	closeButton.TextSize = 22
	closeButton.Size = UDim2.fromOffset(36, 36)
	closeButton.Position = UDim2.fromOffset(size.X.Offset - 52, 14)
	closeButton.Parent = window
	closeButton.MouseEnter:Connect(function()
		closeButton.TextColor3 = Theme.Colors.Accent
		Theme.playUiSound("Hover")
	end)
	closeButton.MouseLeave:Connect(function()
		closeButton.TextColor3 = Theme.Colors.TextMuted
	end)
	closeButton.Activated:Connect(function()
		Theme.playUiSound("Click")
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
		elseif descendant:IsA("UIStroke") then
			table.insert(result, { instance = descendant, property = "Transparency" })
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
	if gui.Name ~= "MainMenu" then
		applyZIndexTree(gui, gui.ZIndex)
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

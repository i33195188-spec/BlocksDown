-- Переиспользуемые элементы управления интерфейса:
-- ползунок, переключатель и сегментированный выбор.

local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.Theme)

local Components = {}

local TRACK_WIDTH = 200
local TRACK_HEIGHT = 6
local HANDLE_SIZE = 18


-- Ползунок со значением от minValue до maxValue.
-- container.Active включен, ручка активному вводу не мешает: нажатие в любом
-- месте полосы перемещает значение и начинает перетаскивание.
function Components.createSlider(minValue, maxValue, startValue, onValueChanged)
	local container = Instance.new("Frame")
	container.BackgroundTransparency = 1
	container.Active = true
	container.Size = UDim2.fromOffset(TRACK_WIDTH, 28)

	local track = Instance.new("Frame")
	track.BackgroundColor3 = Theme.Colors.GraphiteLight
	track.BorderSizePixel = 0
	track.Position = UDim2.fromOffset(0, 11)
	track.Size = UDim2.fromOffset(TRACK_WIDTH, TRACK_HEIGHT)
	Theme.addCorner(track, TRACK_HEIGHT / 2)
	track.Parent = container

	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = Theme.Colors.Accent
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromOffset(0, TRACK_HEIGHT)
	Theme.addCorner(fill, TRACK_HEIGHT / 2)
	fill.Parent = track

	local handle = Instance.new("TextButton")
	handle.BackgroundColor3 = Theme.Colors.Accent
	handle.BorderSizePixel = 0
	handle.AutoButtonColor = false
	handle.Active = false
	handle.Text = ""
	handle.Size = UDim2.fromOffset(HANDLE_SIZE, HANDLE_SIZE)
	Theme.addCorner(handle, HANDLE_SIZE / 2)
	handle.Parent = container

	local value = startValue

	local function setValue(newValue)
		value = math.clamp(newValue, minValue, maxValue)
		local ratio = (value - minValue) / (maxValue - minValue)
		fill.Size = UDim2.fromOffset(TRACK_WIDTH * ratio, TRACK_HEIGHT)
		handle.Position = UDim2.fromOffset(TRACK_WIDTH * ratio - HANDLE_SIZE / 2, 14 - HANDLE_SIZE / 2)
	end
	setValue(startValue)

	local function updateFromInput(inputX)
		local ratio = math.clamp((inputX - container.AbsolutePosition.X) / TRACK_WIDTH, 0, 1)
		setValue(minValue + ratio * (maxValue - minValue))
		if onValueChanged then
			onValueChanged(value)
		end
	end

	local isDragging = false
	container.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			isDragging = true
			updateFromInput(input.Position.X)
		end
	end)

	local inputEndedConnection = nil
	local inputChangedConnection = UserInputService.InputChanged:Connect(function(input)
		if not container.Parent then
			-- Элемент удалён — отписываемся от глобального ввода.
			inputChangedConnection:Disconnect()
			if inputEndedConnection then
				inputEndedConnection:Disconnect()
			end
			return
		end
		if not isDragging then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			updateFromInput(input.Position.X)
		end
	end)
	inputEndedConnection = UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			isDragging = false
		end
	end)

	return container
end


-- Переключатель «ВКЛ / ВЫКЛ» с акцентной заливкой во включённом состоянии.
function Components.createToggle(startValue, onValueChanged)
	local button = Theme.createButton("", UDim2.fromOffset(96, 36), 14)
	local value = startValue

	local function render()
		button.Text = value and "ВКЛ" or "ВЫКЛ"
		button.BackgroundColor3 = value and Theme.Colors.Accent or Theme.Colors.GraphiteLight
		button.TextColor3 = value and Theme.Colors.Graphite or Theme.Colors.Text
	end
	render()

	button.Activated:Connect(function()
		value = not value
		render()
		if onValueChanged then
			onValueChanged(value)
		end
	end)
	return button
end


-- Segmented-контроль: ряд кнопок, одна из которых выбрана (акцентный цвет).
function Components.createSegmented(options, startIndex, onSelect)
	local container = Instance.new("Frame")
	container.BackgroundTransparency = 1
	container.Size = UDim2.fromOffset(#options * 78 + (#options - 1) * 8, 36)

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 8)
	layout.Parent = container

	local selectedIndex = startIndex
	local buttons = {}
	local render = nil

	for index, optionName in ipairs(options) do
		local button = Theme.createButton(optionName, UDim2.fromOffset(78, 36), 13)
		button.Parent = container
		buttons[index] = button
		button.Activated:Connect(function()
			selectedIndex = index
			render()
			if onSelect then
				onSelect(index)
			end
		end)
	end

	render = function()
		for index, button in ipairs(buttons) do
			local isSelected = index == selectedIndex
			button.BackgroundColor3 = isSelected and Theme.Colors.Accent or Theme.Colors.GraphiteLight
			button.TextColor3 = isSelected and Theme.Colors.Graphite or Theme.Colors.Text
		end
	end
	render()
	return container
end


return Components

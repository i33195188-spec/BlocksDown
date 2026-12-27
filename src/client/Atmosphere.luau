-- Кинематографичный фон интерфейса: затемнение, виньетка, тактическая сетка
-- и тонкие сканлайны. Все элементы не перехватывают ввод мыши.

local Theme = require(script.Parent.Theme)

local Atmosphere = {}


local function addTransparencyGradient(frame, rotation, startTransparency, endTransparency)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = rotation
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, startTransparency),
		NumberSequenceKeypoint.new(1, endTransparency),
	})
	gradient.Parent = frame
end


local function createEdge(parent, position, size, rotation, startTransparency, endTransparency)
	local edge = Instance.new("Frame")
	edge.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	edge.BackgroundTransparency = 0
	edge.BorderSizePixel = 0
	edge.Position = position
	edge.Size = size
	edge.Active = false
	edge.Parent = parent
	addTransparencyGradient(edge, rotation, startTransparency, endTransparency)
end


-- Создаёт полноэкранный атмосферный слой и возвращает его контейнер.
function Atmosphere.create(parent)
	local root = Instance.new("Frame")
	root.Name = "Atmosphere"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.ClipsPixels = true
	root.Active = false
	root.Parent = parent

	-- Лёгкое общее затемнение не скрывает карту, а выделяет интерфейс.
	local darkening = Instance.new("Frame")
	darkening.BackgroundColor3 = Color3.fromRGB(4, 7, 9)
	darkening.BackgroundTransparency = 0.88
	darkening.BorderSizePixel = 0
	darkening.Size = UDim2.fromScale(1, 1)
	darkening.Active = false
	darkening.Parent = root

	-- Тактическая сетка в масштабных координатах адаптируется к размеру экрана.
	local grid = Instance.new("Frame")
	grid.BackgroundTransparency = 1
	grid.Size = UDim2.fromScale(1, 1)
	grid.Active = false
	grid.Parent = root

	for index = 0, 24 do
		local verticalLine = Instance.new("Frame")
		verticalLine.BackgroundColor3 = index % 4 == 0 and Theme.Colors.Accent or Color3.fromRGB(105, 125, 135)
		verticalLine.BackgroundTransparency = index % 4 == 0 and 0.86 or 0.91
		verticalLine.BorderSizePixel = 0
		verticalLine.Position = UDim2.new(index / 24, 0, 0, 0)
		verticalLine.Size = UDim2.new(0, 1, 1, 0)
		verticalLine.Active = false
		verticalLine.Parent = grid
	end
	for index = 0, 14 do
		local horizontalLine = Instance.new("Frame")
		horizontalLine.BackgroundColor3 = index % 4 == 0 and Theme.Colors.Accent or Color3.fromRGB(105, 125, 135)
		horizontalLine.BackgroundTransparency = index % 4 == 0 and 0.86 or 0.91
		horizontalLine.BorderSizePixel = 0
		horizontalLine.Position = UDim2.new(0, 0, index / 14, 0)
		horizontalLine.Size = UDim2.new(1, 0, 0, 1)
		horizontalLine.Active = false
		horizontalLine.Parent = grid
	end

	-- Редкие горизонтальные сканлайны добавляют ощущение монитора.
	for index = 0, 71 do
		local scanline = Instance.new("Frame")
		scanline.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		scanline.BackgroundTransparency = 0.86
		scanline.BorderSizePixel = 0
		scanline.Position = UDim2.new(0, 0, index / 72, 0)
		scanline.Size = UDim2.new(1, 0, 0, 1)
		scanline.Active = false
		scanline.Parent = root
	end

	-- Четыре градиентные кромки заменяют тяжёлую текстуру виньетки.
	createEdge(root, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 180), 90, 0, 1)
	createEdge(root, UDim2.new(0, 0, 1, -180), UDim2.new(1, 0, 0, 180), 270, 0, 1)
	createEdge(root, UDim2.fromOffset(0, 0), UDim2.new(0, 180, 1, 0), 0, 0, 1)
	createEdge(root, UDim2.new(1, -180, 0, 0), UDim2.new(0, 180, 1, 0), 180, 0, 1)

	return root
end


return Atmosphere

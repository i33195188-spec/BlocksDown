-- Окно выбора карты с превью и запуском выбранной локации.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(script.Parent.Theme)

local MapSelector = {}


local function normalizeThumbnail(thumbnail)
	if type(thumbnail) ~= "string" or thumbnail == "" then
		return nil
	end
	if string.find(thumbnail, "^rbxasset") then
		return thumbnail
	end
	return "rbxassetid://" .. thumbnail
end


local function framePreviewModel(model, camera)
	local parts = {}
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
		end
	end
	if #parts == 0 then
		return
	end
	if not model.PrimaryPart then
		model.PrimaryPart = parts[1]
	end

	local minimum = Vector3.new(math.huge, math.huge, math.huge)
	local maximum = Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, part in ipairs(parts) do
		local half = part.Size * 0.5
		minimum = Vector3.new(
			math.min(minimum.X, part.Position.X - half.X),
			math.min(minimum.Y, part.Position.Y - half.Y),
			math.min(minimum.Z, part.Position.Z - half.Z)
		)
		maximum = Vector3.new(
			math.max(maximum.X, part.Position.X + half.X),
			math.max(maximum.Y, part.Position.Y + half.Y),
			math.max(maximum.Z, part.Position.Z + half.Z)
		)
	end
	local center = (minimum + maximum) / 2
	local size = maximum - minimum
	model:MoveTo(model:GetPrimaryPartPosition() - center)
	-- Изометрический вид сверху сбоку: вся модель центрирована в начале координат.
	local previewCenter = Vector3.zero
	local viewRadius = size.Magnitude * 0.5
	local distance = math.max(viewRadius * 2.2, 12)
	local viewDirection = Vector3.new(0.7, 0.8, 0.7).Unit
	camera.CFrame = CFrame.lookAt(previewCenter + viewDirection * distance, previewCenter)
	camera.FieldOfView = 60
	camera.FarClipDistance = math.max(1000, distance * 3)
end


function MapSelector.create(dependencies)
	local parent = dependencies.parent
	local onPlay = dependencies.onPlay
	local remotes = { List = nil, Select = nil, Selected = nil, Error = nil, Menu = nil, Connected = false }
	local pendingMapName = nil
	local pendingReset = nil
	local pendingId = 0

	local window = nil
	local requestClose = nil
	window = Theme.createWindow(
		"ВЫБОР КАРТЫ",
		UDim2.fromOffset(900, 540),
		UDim2.new(0.5, -450, 0.5, -270),
		function()
			if requestClose then
				requestClose()
			end
		end
	)
	window.Name = "MapSelector"
	window.Visible = false
	window.Parent = parent

	local cardsScroll = Instance.new("ScrollingFrame")
	cardsScroll.BackgroundTransparency = 1
	cardsScroll.Position = UDim2.fromOffset(24, 84)
	cardsScroll.Size = UDim2.fromOffset(852, 400)
	cardsScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	cardsScroll.ScrollBarThickness = 4
	cardsScroll.ScrollingDirection = Enum.ScrollingDirection.X
	cardsScroll.Parent = window

	local cardsLayout = Instance.new("UIListLayout")
	cardsLayout.FillDirection = Enum.FillDirection.Horizontal
	cardsLayout.Padding = UDim.new(0, 16)
	cardsLayout.Parent = cardsScroll

	local cardsPadding = Instance.new("UIPadding")
	cardsPadding.PaddingLeft = UDim.new(0, 8)
	cardsPadding.PaddingRight = UDim.new(0, 8)
	cardsPadding.PaddingTop = UDim.new(0, 8)
	cardsPadding.PaddingBottom = UDim.new(0, 8)
	cardsPadding.Parent = cardsScroll

	local statusLabel = Theme.createLabel("", 12, Theme.Colors.Accent, Theme.Fonts.Medium)
	statusLabel.AutomaticSize = Enum.AutomaticSize.None
	statusLabel.Position = UDim2.fromOffset(24, 496)
	statusLabel.Size = UDim2.fromOffset(852, 24)
	statusLabel.Parent = window

	local function bindHorizontalCanvas()
		cardsLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
			cardsScroll.CanvasSize = UDim2.fromOffset(cardsLayout.AbsoluteContentSize.X, 0)
		end)
		cardsScroll.CanvasSize = UDim2.fromOffset(cardsLayout.AbsoluteContentSize.X, 0)
	end
	bindHorizontalCanvas()

	local function handleMapSelected(mapName)
		if pendingMapName ~= mapName then
			return
		end
		local reset = pendingReset
		pendingMapName = nil
		pendingReset = nil
		pendingId += 1
		statusLabel.Text = ""
		if reset then
			reset()
		end
		Theme.hide(window)
		if onPlay then
			onPlay(mapName)
		end
	end


	local function handleMapError(message)
		pendingId += 1
		if remotes.Menu then
			remotes.Menu:FireServer()
		end
		if pendingReset then
			pendingReset()
		end
		pendingMapName = nil
		pendingReset = nil
		statusLabel.Text = tostring(message or "Не удалось выбрать карту")
		statusLabel.TextColor3 = Color3.fromRGB(235, 55, 55)
	end


	local function connectEvents()
		if remotes.Connected then
			return
		end
		remotes.Selected.OnClientEvent:Connect(handleMapSelected)
		remotes.Error.OnClientEvent:Connect(handleMapError)
		remotes.Connected = true
	end


	local function ensureRemotes()
		if remotes.List and remotes.Select and remotes.Selected and remotes.Error and remotes.Menu then
			connectEvents()
			return true
		end
		local folder = ReplicatedStorage:WaitForChild("BlocksDownRemotes", 2)
		if not folder then
			return false
		end
		remotes.List = remotes.List or folder:WaitForChild("MapList", 2)
		remotes.Select = remotes.Select or folder:WaitForChild("SelectMap", 2)
		remotes.Selected = remotes.Selected or folder:WaitForChild("MapSelected", 2)
		remotes.Error = remotes.Error or folder:WaitForChild("MapError", 2)
		remotes.Menu = remotes.Menu or folder:WaitForChild("MenuEntered", 2)
		if remotes.List and remotes.Select and remotes.Selected and remotes.Error and remotes.Menu then
			connectEvents()
			return true
		end
		return false
	end


	local function loadPreview(container, map)
		local thumbnail = normalizeThumbnail(map.ThumbnailId)
		if thumbnail then
			local image = Instance.new("ImageLabel")
			image.BackgroundTransparency = 1
			image.Size = UDim2.fromScale(1, 1)
			image.Image = thumbnail
			image.Parent = container
			return
		end

		local viewport = Instance.new("ViewportFrame")
		viewport.BackgroundTransparency = 1
		viewport.Size = UDim2.fromScale(1, 1)
		viewport.Parent = container
		local camera = Instance.new("Camera")
		camera.FieldOfView = 60
		camera.Parent = viewport
		viewport.CurrentCamera = camera
		pcall(function()
			viewport.LightColor = Color3.fromRGB(255, 255, 255)
			viewport.Ambient = Color3.fromRGB(80, 80, 80)
			viewport.LightDirection = Vector3.new(-1, -2, -1)
		end)

		task.spawn(function()
			local previews = ReplicatedStorage:FindFirstChild("MapPreviews")
			local source = previews and previews:WaitForChild(map.Name, 2)
			if not source then
				if container.Parent then
					local fallback = Theme.createLabel("ПРЕВЬЮ Недоступно", 12, Theme.Colors.TextMuted, Theme.Fonts.Medium)
					fallback.AutomaticSize = Enum.AutomaticSize.None
					fallback.Position = UDim2.fromOffset(0, 90)
					fallback.Size = UDim2.fromOffset(236, 30)
					fallback.TextXAlignment = Enum.TextXAlignment.Center
					fallback.Parent = container
				end
				return
			end
			if not viewport.Parent then
				return
			end
			local model = source:Clone()
			for _, descendant in ipairs(model:GetDescendants()) do
				if descendant:IsA("Script") or descendant:IsA("LocalScript") then
					descendant:Destroy()
				elseif descendant:IsA("BasePart") then
					descendant.Anchored = true
					descendant.CanCollide = false
					descendant.CanQuery = false
					descendant.CanTouch = false
				end
			end
			model.Parent = viewport
			framePreviewModel(model, camera)
		end)
	end


	local function createMapCard(map)
		local card = Instance.new("Frame")
		card.BackgroundColor3 = Theme.Colors.GraphiteLight
		card.BackgroundTransparency = 0.25
		card.BorderSizePixel = 0
		card.Size = UDim2.fromOffset(260, 310)
		Theme.addCorner(card, 10)
		Theme.addStroke(card, Theme.Colors.GraphiteLight, 0.6, 1)

		local preview = Instance.new("Frame")
		preview.BackgroundColor3 = Theme.Colors.Graphite
		preview.BackgroundTransparency = 0.1
		preview.BorderSizePixel = 0
		preview.Position = UDim2.fromOffset(12, 12)
		preview.Size = UDim2.fromOffset(236, 220)
		Theme.addCorner(preview, 8)
		pcall(function()
			preview.ClipsDescendants = true
		end)
		preview.Parent = card
		loadPreview(preview, map)

		local gradient = Instance.new("Frame")
		gradient.BackgroundColor3 = Theme.Colors.Graphite
		gradient.BackgroundTransparency = 0.1
		gradient.BorderSizePixel = 0
		gradient.Position = UDim2.fromOffset(0, 150)
		gradient.Size = UDim2.fromOffset(236, 70)
		gradient.Active = false
		gradient.Parent = preview
		local gradientEffect = Instance.new("UIGradient")
		gradientEffect.Rotation = 90
		gradientEffect.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, 0),
		})
		gradientEffect.Parent = gradient

		local nameLabel = Theme.createLabel(map.Name, 20, Theme.Colors.Text, Theme.Fonts.Bold)
		nameLabel.AutomaticSize = Enum.AutomaticSize.None
		nameLabel.Position = UDim2.fromOffset(24, 174)
		nameLabel.Size = UDim2.fromOffset(212, 30)
		nameLabel.TextXAlignment = Enum.TextXAlignment.Center
		nameLabel.Parent = card

		local starting = false
		local startButton = Theme.createButton("ЗАПУСТИТЬ", UDim2.fromOffset(236, 48), 14)
		startButton.Position = UDim2.fromOffset(12, 244)
		startButton.Parent = card
		startButton.Activated:Connect(function()
			if starting or not remotes.Select then
				return
			end
			starting = true
			pendingMapName = map.Name
			pendingId += 1
			local requestId = pendingId
			pendingReset = function()
				starting = false
			end
			statusLabel.Text = "Загрузка карты..."
			statusLabel.TextColor3 = Theme.Colors.Accent
			remotes.Select:FireServer(map.Name)
			task.delay(10, function()
				if pendingId == requestId and pendingMapName == map.Name then
					handleMapError("Сервер не ответил. Попробуйте еще раз.")
				end
			end)
		end)
		return card
	end


	local function renderMaps(maps, emptyText)
		for _, child in ipairs(cardsScroll:GetChildren()) do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		if #maps == 0 then
			local emptyLabel = Theme.createWrappedLabel(emptyText or "В ServerStorage.Map пока нет карт", 16, Theme.Colors.TextMuted, 800, 80)
			emptyLabel.Position = UDim2.fromOffset(20, 140)
			emptyLabel.TextXAlignment = Enum.TextXAlignment.Center
			emptyLabel.Parent = cardsScroll
			return
		end
		for _, map in ipairs(maps) do
			createMapCard(map).Parent = cardsScroll
		end
	end


	local function refreshMaps()
		task.spawn(function()
			local success, maps = pcall(function()
				return remotes.List:InvokeServer()
			end)
			if success and type(maps) == "table" then
				renderMaps(maps, "В ServerStorage.Map пока нет карт")
			end
		end)
	end


	local function open()
		statusLabel.Text = ""
		Theme.show(window)
		renderMaps({}, "Загрузка карт...")
		task.spawn(function()
			if ensureRemotes() then
				refreshMaps()
			else
				renderMaps({}, "Сервер еще не отвечает. Попробуйте позже.")
			end
		end)
	end


	requestClose = function()
		if pendingReset then
			pendingReset()
		end
		pendingMapName = nil
		pendingReset = nil
		pendingId += 1
		if remotes.Menu then
			remotes.Menu:FireServer()
		end
		Theme.hide(window)
	end

	return {
		open = open,
		close = requestClose,
		isOpen = function()
			return window.Visible
		end,
		notifyMenu = function()
			if remotes.Menu then
				remotes.Menu:FireServer()
			end
		end,
	}
end


return MapSelector

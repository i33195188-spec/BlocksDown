-- Эффектное появление заголовка: молот, искры, тряска и светящаяся трещина.

local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)

local HAMMER_DELAY = 0.4

local MenuShowcase = {}


local function createHammer(parent)
	local hammer = Instance.new("Frame")
	hammer.Name = "MenuHammer"
	hammer.BackgroundTransparency = 1
	hammer.Size = UDim2.fromOffset(180, 100)
	hammer.Position = UDim2.fromOffset(-230, 25)
	hammer.Rotation = -35
	hammer.Active = false
	hammer.ZIndex = 30
	hammer.Visible = false
	hammer.Parent = parent

	local handle = Instance.new("Frame")
	handle.BackgroundColor3 = Color3.fromRGB(125, 82, 45)
	handle.BorderSizePixel = 0
	handle.Position = UDim2.fromOffset(12, 48)
	handle.Size = UDim2.fromOffset(112, 18)
	handle.Rotation = -12
	handle.Active = false
	Theme.addCorner(handle, 6)
	local handleGradient = Instance.new("UIGradient")
	handleGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(190, 125, 65)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(75, 45, 25)),
	})
	handleGradient.Rotation = 90
	handleGradient.Parent = handle
	handle.Parent = hammer

	local head = Instance.new("Frame")
	head.BackgroundColor3 = Color3.fromRGB(100, 110, 120)
	head.BorderSizePixel = 0
	head.Position = UDim2.fromOffset(105, 8)
	head.Size = UDim2.fromOffset(68, 76)
	head.Active = false
	Theme.addCorner(head, 7)
	Theme.addStroke(head, Theme.Colors.Accent, 0.25, 2)
	local headGradient = Instance.new("UIGradient")
	headGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(190, 200, 210)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(85, 95, 105)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(35, 40, 45)),
	})
	headGradient.Rotation = 90
	headGradient.Parent = head
	head.Parent = hammer
	return hammer
end


local function createCrack(parent)
	local container = Instance.new("Frame")
	container.Name = "TitleCrack"
	container.BackgroundTransparency = 1
	container.Position = UDim2.fromOffset(0, 72)
	container.Size = UDim2.fromOffset(380, 28)
	container.Active = false
	container.ZIndex = 25
	container.Visible = false
	container.Parent = parent
	local segments = {}
	for index = 1, 8 do
		local segment = Instance.new("Frame")
		segment.BackgroundColor3 = index % 2 == 0 and Color3.fromRGB(255, 215, 70) or Theme.Colors.Accent
		segment.BackgroundTransparency = 1
		segment.BorderSizePixel = 0
		segment.Position = UDim2.fromOffset((index - 1) * 47, 10 + (index % 3 - 1) * 4)
		segment.Size = UDim2.fromOffset(52, 3)
		segment.Rotation = index % 2 == 0 and 18 or -18
		segment.Active = false
		segment.ZIndex = 26
		Theme.addCorner(segment, 2)
		local gradient = Instance.new("UIGradient")
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Theme.Colors.Accent),
			ColorSequenceKeypoint.new(0.5, Theme.Colors.AccentLight),
			ColorSequenceKeypoint.new(1, Theme.Colors.AccentDeep),
		})
		gradient.Parent = segment
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(255, 225, 110)
		stroke.Transparency = 0.15
		stroke.Thickness = 1
		stroke.Parent = segment
		segment.Parent = container
		table.insert(segments, segment)
	end
	return container, segments
end


local function spawnSparks(parent, impact)
	for index = 1, 16 do
		local spark = Instance.new("Frame")
		spark.BackgroundColor3 = index % 3 == 0 and Color3.fromRGB(255, 250, 210) or Theme.Colors.Accent
		spark.BorderSizePixel = 0
		spark.Position = impact
		spark.Size = UDim2.fromOffset(4 + index % 3, 4 + index % 2)
		spark.Active = false
		spark.ZIndex = 31
		spark.Parent = parent
		local angle = math.random() * math.pi * 2
		local distance = 35 + math.random() * 75
		local target = UDim2.fromOffset(
			impact.X.Offset + math.cos(angle) * distance,
			impact.Y.Offset + math.sin(angle) * distance + 35
		)
		TweenService:Create(spark, TweenInfo.new(0.45 + math.random() * 0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = target,
			BackgroundTransparency = 1,
			Rotation = math.random(-180, 180),
		}):Play()
		task.delay(0.8, function()
			if spark.Parent then
				spark:Destroy()
			end
		end)
	end
end


local function shakeWindow(window, basePosition)
	task.spawn(function()
		for _, offset in ipairs({ Vector2.new(-6, 3), Vector2.new(5, -2), Vector2.new(-3, 2), Vector2.new(2, -1) }) do
			if not window.Parent then
				return
			end
			TweenService:Create(window, TweenInfo.new(0.045), {
				Position = UDim2.new(basePosition.X.Scale, basePosition.X.Offset + offset.X, basePosition.Y.Scale, basePosition.Y.Offset + offset.Y),
			}):Play()
			task.wait(0.045)
		end
		if window.Parent then
			TweenService:Create(window, TweenInfo.new(0.08), { Position = basePosition }):Play()
		end
	end)
end


function MenuShowcase.create(parent, shakeTarget)
	local hammer = createHammer(parent)
	local crackContainer, crackSegments = createCrack(parent)
	local playing = false

	local function play()
		if playing or not parent.Parent then
			return
		end
		playing = true
		-- Сначала зритель видит целое название, затем молот влетает с размахом.
		task.wait(HAMMER_DELAY)
		if not parent.Parent or (shakeTarget and not shakeTarget.Visible) then
			playing = false
			return
		end
		local baseWindowPosition = shakeTarget and shakeTarget.Position or nil
		hammer.Visible = true
		hammer.Position = UDim2.fromOffset(-230, 25)
		hammer.Rotation = -35
		crackContainer.Visible = true
		for _, segment in ipairs(crackSegments) do
			segment.Size = UDim2.fromOffset(0, 3)
			segment.BackgroundTransparency = 1
		end
		Theme.playUiSound("Click", 0.18)
		TweenService:Create(hammer, TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.In), {
			Position = UDim2.fromOffset(70, 35),
			Rotation = 18,
		}):Play()
		task.wait(0.42)
		if not parent.Parent then
			playing = false
			return
		end
		Theme.playUiSound("Error", 0.32)
		spawnSparks(parent, UDim2.fromOffset(210, 82))
		if shakeTarget and baseWindowPosition then
			shakeWindow(shakeTarget, baseWindowPosition)
		end
		for index, segment in ipairs(crackSegments) do
			task.delay(index * 0.025, function()
				TweenService:Create(segment, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Size = UDim2.fromOffset(52, 3),
					BackgroundTransparency = 0.05,
				}):Play()
			end)
		end
		task.delay(0.25, function()
			TweenService:Create(hammer, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Position = UDim2.fromOffset(440, -30),
				Rotation = 55,
			}):Play()
		end)
		task.delay(1.8, function()
			for _, segment in ipairs(crackSegments) do
				TweenService:Create(segment, TweenInfo.new(0.45), { BackgroundTransparency = 1 }):Play()
			end
			task.delay(0.5, function()
				hammer.Visible = false
				crackContainer.Visible = false
				playing = false
			end)
		end)
	end

	return { play = play }
end


return MenuShowcase

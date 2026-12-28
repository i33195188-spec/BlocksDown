-- Анимация заголовка, 2D-молота, искр и clipped-трещины.

local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)

local MenuShowcase = {}
local TITLE_DELAY = 0.4


local function offsetPosition(position, x, y)
	return UDim2.new(position.X.Scale, position.X.Offset + x, position.Y.Scale, position.Y.Offset + y)
end


local function findTitleFrame(parent)
	for _, descendant in ipairs(parent:GetDescendants()) do
		if descendant.Name == "TitleFrame" then
			return descendant
		end
	end
	return nil
end


local function findTitleLabels(parent)
	local result = {}
	for _, descendant in ipairs(parent:GetDescendants()) do
		if descendant:IsA("TextLabel") and (descendant.Text == "BLOCKS" or descendant.Text == "DOWN") then
			table.insert(result, descendant)
		end
	end
	return result
end


local function createHammer(parent)
	local hammer = Instance.new("Frame")
	hammer.Name = "MenuHammer"
	hammer.AnchorPoint = Vector2.new(0.5, 1)
	hammer.BackgroundTransparency = 1
	hammer.BorderSizePixel = 0
	hammer.Size = UDim2.fromOffset(120, 150)
	hammer.ZIndex = 20
	hammer.Active = false
	hammer.Visible = false
	hammer.Parent = parent

	local handle = Instance.new("Frame")
	handle.Name = "Handle"
	handle.AnchorPoint = Vector2.new(0.5, 1)
	handle.BackgroundColor3 = Color3.fromRGB(125, 75, 35)
	handle.BackgroundTransparency = 0
	handle.BorderSizePixel = 0
	handle.Position = UDim2.new(0.5, 0, 1, 0)
	handle.Size = UDim2.fromOffset(18, 105)
	handle.ZIndex = 20
	Theme.addCorner(handle, 7)
	handle.Parent = hammer

	local head = Instance.new("Frame")
	head.Name = "Head"
	head.AnchorPoint = Vector2.new(0.5, 0)
	head.BackgroundColor3 = Color3.fromRGB(190, 200, 210)
	head.BackgroundTransparency = 0
	head.BorderSizePixel = 0
	head.Position = UDim2.new(0.5, 0, 0, 0)
	head.Size = UDim2.fromOffset(100, 48)
	head.ZIndex = 21
	Theme.addCorner(head, 8)
	Theme.addStroke(head, Color3.fromRGB(255, 215, 70), 0.25, 2)
	head.Parent = hammer

	return hammer
end


local function setHammerTransparency(hammer, value)
	for _, descendant in ipairs(hammer:GetDescendants()) do
		if descendant:IsA("Frame") then
			descendant.BackgroundTransparency = value
		end
	end
end


local function fadeHammer(hammer)
	for _, descendant in ipairs(hammer:GetDescendants()) do
		if descendant:IsA("Frame") then
			TweenService:Create(descendant, TweenInfo.new(0.25, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
				BackgroundTransparency = 1,
			}):Play()
		end
	end
end


local function createCrack(titleFrame)
	local crack = Instance.new("Frame")
	crack.Name = "TitleCrack"
	crack.BackgroundTransparency = 1
	crack.BorderSizePixel = 0
	crack.Position = UDim2.fromScale(0, 0)
	crack.Size = UDim2.fromScale(1, 1)
	crack.ZIndex = 20
	crack.ClipsDescendants = true
	crack.Active = false
	crack.Parent = titleFrame

	local strips = {}
	local definitions = {
		{ UDim2.fromOffset(192, -4), UDim2.fromOffset(5, 34), 28 },
		{ UDim2.fromOffset(207, 20), UDim2.fromOffset(5, 30), -35 },
		{ UDim2.fromOffset(184, 43), UDim2.fromOffset(5, 32), 40 },
		{ UDim2.fromOffset(232, 5), UDim2.fromOffset(4, 25), -20 },
		{ UDim2.fromOffset(160, 49), UDim2.fromOffset(4, 21), 65 },
	}
	for _, definition in ipairs(definitions) do
		local strip = Instance.new("Frame")
		strip.BackgroundColor3 = Theme.Colors.AccentLight
		strip.BackgroundTransparency = 1
		strip.BorderSizePixel = 0
		strip.Position = definition[1]
		strip.Size = definition[2]
		strip.Rotation = definition[3]
		strip.ZIndex = 22
		strip.Active = false

		local gradient = Instance.new("UIGradient")
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Theme.Colors.AccentDeep),
			ColorSequenceKeypoint.new(0.5, Theme.Colors.AccentLight),
			ColorSequenceKeypoint.new(1, Theme.Colors.Accent),
		})
		gradient.Parent = strip

		local glow = Instance.new("UIStroke")
		glow.Color = Theme.Colors.AccentLight
		glow.Transparency = 1
		glow.Thickness = 2
		glow.Parent = strip

		strip.Parent = crack
		table.insert(strips, { strip = strip, glow = glow })
	end
	return strips
end


local function resetCrack(strips)
	for _, entry in ipairs(strips) do
		entry.strip.BackgroundTransparency = 1
		entry.glow.Transparency = 1
	end
end


local function revealCrack(strips)
	for index, entry in ipairs(strips) do
		task.delay((index - 1) * 0.035, function()
			if not entry.strip.Parent then
				return
			end
			TweenService:Create(entry.strip, TweenInfo.new(0.35, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
				BackgroundTransparency = 0.05,
			}):Play()
			TweenService:Create(entry.glow, TweenInfo.new(0.35, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
				Transparency = 0.05,
			}):Play()
		end)
	end
end


local function spawnSparks(parent, centerX, centerY)
	for index = 1, 16 do
		local spark = Instance.new("Frame")
		spark.Name = "TitleSpark"
		spark.BackgroundColor3 = index % 2 == 0 and Theme.Colors.AccentLight or Theme.Colors.Accent
		spark.BackgroundTransparency = 0
		spark.BorderSizePixel = 0
		spark.Position = UDim2.fromOffset(centerX, centerY)
		spark.Size = UDim2.fromOffset(4 + math.random() * 5, 4 + math.random() * 5)
		spark.ZIndex = 30
		spark.Active = false
		spark.Parent = parent

		local angle = (index / 16) * math.pi * 2 + math.random() * 0.3
		local distance = 45 + math.random() * 75
		TweenService:Create(spark, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.fromOffset(centerX + math.cos(angle) * distance, centerY + math.sin(angle) * distance),
			BackgroundTransparency = 1,
			Rotation = math.random(-180, 180),
		}):Play()
		task.delay(0.5, function()
			if spark.Parent then
				spark:Destroy()
			end
		end)
	end
end


local function shakeTitle(titleFrame)
	local basePosition = titleFrame.Position
	task.spawn(function()
		for _, offset in ipairs({ 5, -5, 3, -2, 0 }) do
			if not titleFrame.Parent then
				return
			end
			TweenService:Create(titleFrame, TweenInfo.new(0.045), {
				Position = offsetPosition(basePosition, offset, 0),
			}):Play()
			task.wait(0.045)
		end
		if titleFrame.Parent then
			titleFrame.Position = basePosition
		end
	end)
end


function MenuShowcase.create(parent, _shakeTarget, titleFrame)
	titleFrame = titleFrame or findTitleFrame(parent)
	local titleLabels = findTitleLabels(parent)
	local hammer = createHammer(parent)
	local crackStrips = {}
	if titleFrame then
		crackStrips = createCrack(titleFrame)
	end
	local playing = false

	local function play(delay)
		if playing or not parent.Parent or not titleFrame then
			return
		end
		playing = true
		task.spawn(function()
			task.wait(delay or TITLE_DELAY)
			if not parent.Parent or not titleFrame.Parent then
				playing = false
				return
			end

			for _, label in ipairs(titleLabels) do
				label.TextTransparency = 1
				label.TextStrokeColor3 = Theme.Colors.AccentLight
				label.TextStrokeTransparency = 1
				TweenService:Create(label, TweenInfo.new(0.45, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
					TextTransparency = 0,
					TextStrokeTransparency = 0.45,
				}):Play()
			end

			resetCrack(crackStrips)
			local centerX = titleFrame.Position.X.Offset + titleFrame.Size.X.Offset * 0.5
			local centerY = titleFrame.Position.Y.Offset + titleFrame.Size.Y.Offset * 0.5
			local startPosition = UDim2.fromOffset(centerX + 260, centerY + 122)
			local strikePosition = UDim2.fromOffset(centerX - 32, centerY + 122)
			hammer.Position = startPosition
			hammer.Rotation = -15
			hammer.Visible = true
			setHammerTransparency(hammer, 0)

			TweenService:Create(hammer, TweenInfo.new(0.22, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
				Rotation = -55,
			}):Play()
			task.wait(0.22)
			if not hammer.Parent then
				playing = false
				return
			end

			TweenService:Create(hammer, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Position = strikePosition,
				Rotation = 15,
			}):Play()
			task.wait(0.16)
			if not hammer.Parent then
				playing = false
				return
			end

			shakeTitle(titleFrame)
			spawnSparks(parent, centerX, centerY)
			revealCrack(crackStrips)

			TweenService:Create(hammer, TweenInfo.new(0.22, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
				Position = offsetPosition(strikePosition, 35, -18),
				Rotation = -8,
			}):Play()
			task.wait(0.22)
			fadeHammer(hammer)
			task.wait(0.25)
			if hammer.Parent then
				hammer.Visible = false
			end
			playing = false
		end)
	end

	return { play = play }
end


return MenuShowcase

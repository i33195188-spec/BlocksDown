-- Анимация заголовка, искр и clipped-трещины.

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
		{ UDim2.fromOffset(192, 2), UDim2.fromOffset(3, 28), 28 },
		{ UDim2.fromOffset(207, 22), UDim2.fromOffset(3, 26), -35 },
		{ UDim2.fromOffset(184, 43), UDim2.fromOffset(3, 28), 40 },
		{ UDim2.fromOffset(232, 8), UDim2.fromOffset(2, 22), -20 },
		{ UDim2.fromOffset(160, 49), UDim2.fromOffset(2, 18), 65 },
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
		glow.Thickness = 1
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
	for index = 1, 15 do
		local spark = Instance.new("Frame")
		spark.Name = "TitleSpark"
		spark.BackgroundColor3 = Theme.Colors.Gold
		spark.BackgroundTransparency = 0
		spark.BorderSizePixel = 0
		spark.Position = UDim2.fromOffset(centerX, centerY)
		spark.Size = UDim2.fromOffset(3 + math.random() * 3, 3 + math.random() * 3)
		spark.ZIndex = 30
		spark.Active = false
		spark.Parent = parent

		local angle = (index / 15) * math.pi * 2 + math.random() * 0.2
		local distance = 35 + math.random() * 65
		TweenService:Create(spark, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.fromOffset(centerX + math.cos(angle) * distance, centerY + math.sin(angle) * distance),
			BackgroundTransparency = 1,
			Rotation = math.random(-180, 180),
		}):Play()
		task.delay(0.55, function()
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
	if titleFrame then
		titleFrame.ClipsDescendants = true
	end
	local titleLabels = findTitleLabels(parent)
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

			resetCrack(crackStrips)
			local basePosition = titleFrame.Position
			local startPosition = offsetPosition(basePosition, -titleFrame.Size.X.Offset - 100, 0)
			titleFrame.Position = startPosition
			titleFrame.Visible = true
			for _, label in ipairs(titleLabels) do
				label.TextTransparency = 0
				label.TextStrokeColor3 = Theme.Colors.AccentLight
				label.TextStrokeTransparency = 0.35
			end

			TweenService:Create(titleFrame, TweenInfo.new(0.55, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Position = basePosition,
			}):Play()
			task.wait(0.55)
			if not titleFrame.Parent then
				playing = false
				return
			end
			titleFrame.Position = basePosition

			Theme.playUiSound("Impact", 0.75)
			shakeTitle(titleFrame)
			local centerX = titleFrame.Position.X.Offset + titleFrame.Size.X.Offset * 0.5
			local centerY = titleFrame.Position.Y.Offset + titleFrame.Size.Y.Offset * 0.5
			spawnSparks(parent, centerX, centerY)
			revealCrack(crackStrips)

			task.wait(0.8)
			playing = false
		end)
	end

	return { play = play }
end


return MenuShowcase

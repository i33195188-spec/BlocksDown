-- Анимация заголовка и искр.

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
	local titleLabels = findTitleLabels(parent)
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

			task.wait(0.8)
			playing = false
		end)
	end

	return { play = play }
end


return MenuShowcase

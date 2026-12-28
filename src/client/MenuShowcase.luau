-- Чистое появление заголовка BLOCKS DOWN с мягким неоновым свечением.

local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)

local MenuShowcase = {}
local TITLE_DELAY = 0.3


function MenuShowcase.create(parent, _shakeTarget)
	local titleLabels = {}
	for _, descendant in ipairs(parent:GetDescendants()) do
		if descendant:IsA("TextLabel") and (descendant.Text == "BLOCKS" or descendant.Text == "DOWN") then
			table.insert(titleLabels, descendant)
		end
	end
	local playing = false

	local function play()
		if playing or not parent.Parent then
			return
		end
		playing = true
		task.wait(TITLE_DELAY)
		if not parent.Parent then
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
		task.delay(0.8, function()
			playing = false
		end)
	end

	return { play = play }
end


return MenuShowcase

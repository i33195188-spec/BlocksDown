-- Компактный второй хотбар погодных инструментов.
-- Находится справа от основного хотбара и не изменяет слоты 1–5.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)

local WeatherHotbar = {}


function WeatherHotbar.create(playerGui, onSelect)
	local weapons = require(ReplicatedStorage.Shared.Weapons)
	local mainWidth = #weapons * 72 + (#weapons - 1) * 8 + 16

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "BlocksDownWeatherHotbar"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 10
	screenGui.Parent = playerGui

	local root = Instance.new("Frame")
	root.Name = "WeatherHotbar"
	root.BackgroundColor3 = Color3.fromRGB(30, 35, 42)
	root.BackgroundTransparency = 0.1
	root.BorderSizePixel = 0
	root.Position = UDim2.new(0.5, mainWidth / 2 + 12, 1, -102)
	root.Size = UDim2.fromOffset(104, 88)
	Theme.addCorner(root, 10)
	Theme.addStroke(root, Theme.Colors.GraphiteLight, 0.55, 1)
	Theme.addPanelGradient(root, Color3.fromRGB(30, 35, 42), Theme.Colors.Graphite, 90)
	root.Parent = screenGui

	local header = Theme.createLabel("ПОГОДА", 10, Theme.Colors.Accent, Theme.Fonts.Bold)
	header.Name = "WeatherTitle"
	header.AutomaticSize = Enum.AutomaticSize.None
	header.Position = UDim2.fromOffset(8, 6)
	header.Size = UDim2.fromOffset(88, 14)
	header.TextXAlignment = Enum.TextXAlignment.Center
	header.Parent = root

	local slot = Theme.createButton("6. Молния", UDim2.fromOffset(88, 52), 9)
	slot.Name = "LightningSlot"
	slot.Position = UDim2.fromOffset(8, 26)
	slot.TextScaled = true
	slot.TextWrapped = false
	slot.TextTransparency = 0
	slot.Parent = root

	local stroke = slot:FindFirstChildOfClass("UIStroke")
	local active = false

	local function setActive(value)
		active = value == true
		local backgroundTransparency = active and 0 or 0.1
		TweenService:Create(slot, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = backgroundTransparency,
		}):Play()
		if stroke then
			stroke.Color = active and Theme.Colors.Accent or Theme.Colors.GraphiteLight
			stroke.Transparency = active and 0.15 or 0.65
		end
	end

	slot.MouseLeave:Connect(function()
		if active then
			TweenService:Create(slot, TweenInfo.new(0.15), { BackgroundTransparency = 0 }):Play()
			if stroke then
				stroke.Color = Theme.Colors.Accent
				stroke.Transparency = 0.15
			end
		end
	end)

	slot.Activated:Connect(function()
		local nextActive = not active
		setActive(nextActive)
		if onSelect then
			onSelect(nextActive)
		end
	end)

	setActive(false)
	root.Visible = false

	return {
		setVisible = function(visible)
			if visible then
				Theme.show(root)
			else
				Theme.hide(root)
			end
		end,
		setActive = setActive,
		getActive = function()
			return active
		end,
	}
end


return WeatherHotbar

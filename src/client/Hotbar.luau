-- Кастомный нижний хотбар из 4 слотов.
-- Переключение выполняется кнопками интерфейса, клавишами 1–4 и колесиком мыши.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)

local Hotbar = {}

local SLOT_WIDTH = 72
local SLOT_HEIGHT = 68
local SLOT_PADDING = 8


function Hotbar.create(playerGui, onSelect)
	local weapons = require(ReplicatedStorage.Shared.Weapons)
	local hotbarWidth = #weapons * SLOT_WIDTH + (#weapons - 1) * SLOT_PADDING + 16

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "BlocksDownHotbar"
	screenGui.ResetOnSpawn = false
	pcall(function()
		screenGui.IgnoreGuiInset = true
	end)
	screenGui.DisplayOrder = 10
	screenGui.Parent = playerGui

	local hotbar = Instance.new("Frame")
	hotbar.Name = "Hotbar"
	hotbar.BackgroundColor3 = Color3.fromRGB(30, 35, 42)
	hotbar.BackgroundTransparency = 0.1
	hotbar.BorderSizePixel = 0
	hotbar.Position = UDim2.new(0.5, -hotbarWidth / 2, 1, -102)
	hotbar.Size = UDim2.fromOffset(hotbarWidth, SLOT_HEIGHT + 20)
	Theme.addCorner(hotbar, 10)
	Theme.addStroke(hotbar, Theme.Colors.GraphiteLight, 0.55, 1)
	hotbar.Parent = screenGui

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.Parent = hotbar

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, SLOT_PADDING)
	layout.Parent = hotbar

	local slots = {}
	local strokes = {}
	local slotTweens = {}
	local selected = 1

	local function select(index, notify)
		selected = math.clamp(index, 1, #weapons)
		for slotIndex, slot in ipairs(slots) do
			local isActive = slotIndex == selected
			if slotTweens[slotIndex] then
				slotTweens[slotIndex]:Cancel()
			end
			slotTweens[slotIndex] = TweenService:Create(slot, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = isActive and UDim2.fromOffset(SLOT_WIDTH + 4, SLOT_HEIGHT + 4) or UDim2.fromOffset(SLOT_WIDTH, SLOT_HEIGHT),
				BackgroundTransparency = isActive and 0 or 0.1,
			})
			slotTweens[slotIndex]:Play()
			strokes[slotIndex].Color = isActive and Theme.Colors.Accent or Theme.Colors.GraphiteLight
			strokes[slotIndex].Transparency = isActive and 0.15 or 0.65
		end
		if notify and onSelect then
			onSelect(selected)
		end
	end

	for index, definition in ipairs(weapons) do
		local slot = Instance.new("TextButton")
		slot.Name = "Slot" .. index
		slot.BackgroundColor3 = Color3.fromRGB(30, 35, 42)
		slot.BackgroundTransparency = 0.1
		slot.BorderSizePixel = 0
		slot.AutoButtonColor = false
		slot.Text = ""
		slot.TextTransparency = 0
		slot.Size = UDim2.fromOffset(SLOT_WIDTH, SLOT_HEIGHT)
		Theme.addCorner(slot, 6)
		strokes[index] = Theme.addStroke(slot, Theme.Colors.GraphiteLight, 0.65, 1)
		slot.Parent = hotbar
		slots[index] = slot

		local numberLabel = Theme.createLabel(tostring(index), 12, Theme.Colors.Accent, Theme.Fonts.Bold)
		numberLabel.AutomaticSize = Enum.AutomaticSize.None
		numberLabel.Position = UDim2.fromOffset(5, 3)
		numberLabel.Size = UDim2.fromOffset(22, 16)
		numberLabel.Parent = slot

		local nameLabel = Theme.createWrappedLabel(definition.Name, 9, Theme.Colors.TextMuted, SLOT_WIDTH - 4, 25)
		nameLabel.Position = UDim2.fromOffset(2, 38)
		nameLabel.TextWrapped = false
		nameLabel.TextScaled = true
		nameLabel.TextXAlignment = Enum.TextXAlignment.Center
		nameLabel.TextYAlignment = Enum.TextYAlignment.Bottom
		nameLabel.Parent = slot

		slot.Activated:Connect(function()
			select(index, true)
		end)
	end

	select(1, false)
	hotbar.Visible = false

	return {
		setVisible = function(visible)
			if visible then
				Theme.show(hotbar)
			else
				Theme.hide(hotbar)
			end
		end,
		select = function(index)
			select(index, true)
		end,
		getSelected = function()
			return selected
		end,
	}
end


return Hotbar

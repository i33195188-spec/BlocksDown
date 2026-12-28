-- Клиентские эффекты замедления и остановки времени.
-- Не меняет стандартную камеру: только Lighting, звук и отдельный ScreenGui.

local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)

local TimeEffects = {}


local function createEdge(parent, position, size, rotation)
	local edge = Instance.new("Frame")
	edge.BackgroundColor3 = Color3.fromRGB(60, 180, 255)
	edge.BackgroundTransparency = 0.55
	edge.BorderSizePixel = 0
	edge.Position = position
	edge.Size = size
	edge.Active = false
	edge.Parent = parent
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = rotation
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = edge
end


function TimeEffects.create(playerGui)
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "BlocksDownTimeEffects"
	screenGui.ResetOnSpawn = false
	pcall(function()
		screenGui.IgnoreGuiInset = true
	end)
	screenGui.DisplayOrder = 10
	screenGui.Parent = playerGui

	local root = Instance.new("Frame")
	root.Name = "TimeEffectRoot"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Active = false
	root.Visible = false
	root.Parent = screenGui

	createEdge(root, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 170), 90)
	createEdge(root, UDim2.new(0, 0, 1, -170), UDim2.new(1, 0, 0, 170), 270)
	createEdge(root, UDim2.fromOffset(0, 0), UDim2.new(0, 170, 1, 0), 0)
	createEdge(root, UDim2.new(1, -170, 0, 0), UDim2.new(0, 170, 1, 0), 180)

	local labelContainer = Instance.new("Frame")
	labelContainer.Name = "TimeEffectLabel"
	labelContainer.AutomaticSize = Enum.AutomaticSize.X
	labelContainer.AnchorPoint = Vector2.new(0.5, 0)
	labelContainer.BackgroundColor3 = Theme.Colors.Graphite
	labelContainer.BackgroundTransparency = 1
	labelContainer.BorderSizePixel = 0
	labelContainer.Size = UDim2.fromOffset(288, 30)
	labelContainer.Position = UDim2.new(0.5, 0, 1, -135)
	Theme.addCorner(labelContainer, 8)
	local stroke = Theme.addStroke(labelContainer, Color3.fromRGB(80, 190, 255), 0.25, 1)
	stroke.Parent = labelContainer
	labelContainer.Parent = root

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = labelContainer

	local label = Theme.createLabel("", 12, Color3.fromRGB(130, 215, 255), Theme.Fonts.Black)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(272, 30)
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.Parent = labelContainer

	local colorCorrection = Lighting:FindFirstChild("BlocksDownTimeColorCorrection")
	if not colorCorrection then
		colorCorrection = Instance.new("ColorCorrectionEffect")
		colorCorrection.Name = "BlocksDownTimeColorCorrection"
		colorCorrection.Parent = Lighting
	end
	colorCorrection.Enabled = false
	colorCorrection.Saturation = 0

	local currentMode = "Normal"
	local version = 0
	local soundStates = setmetatable({}, { __mode = "k" })

	local function eachSound(callback)
		local seen = {}
		local function visit(sound)
			if sound:IsA("Sound") and not seen[sound] then
				seen[sound] = true
				callback(sound)
			end
		end
		for _, child in ipairs(SoundService:GetChildren()) do
			visit(child)
		end
		for _, descendant in ipairs(workspace:GetDescendants()) do
			visit(descendant)
		end
	end

	local function restoreSounds()
		for sound, state in pairs(soundStates) do
			if sound.Parent then
				sound.PlaybackSpeed = state.Speed
				if state.WasPlaying and not sound.IsPlaying then
					pcall(function()
						sound:Play()
					end)
				end
			end
			soundStates[sound] = nil
		end
	end

	local function applySoundMode(mode)
		if mode == "Normal" then
			restoreSounds()
			return
		end
		eachSound(function(sound)
			local state = soundStates[sound]
			if not state then
				state = {
					Speed = sound.PlaybackSpeed,
					WasPlaying = sound.IsPlaying,
				}
				soundStates[sound] = state
			end
			if mode == "Slow" then
				sound.PlaybackSpeed = 0.5
				if state.WasPlaying and not sound.IsPlaying then
					pcall(function()
						sound:Play()
					end)
				end
			elseif sound.IsPlaying then
				state.WasPlaying = true
				pcall(function()
					sound:Pause()
				end)
			end
		end)
	end

	local function showLabel(mode)
		version += 1
		local currentVersion = version
		if mode == "Normal" then
			TweenService:Create(labelContainer, TweenInfo.new(0.25), {
				BackgroundTransparency = 1,
			}):Play()
			TweenService:Create(label, TweenInfo.new(0.25), {
				TextTransparency = 1,
			}):Play()
			task.delay(0.26, function()
				if currentVersion == version then
					root.Visible = false
				end
			end)
			return
		end

		root.Visible = true
		labelContainer.Position = UDim2.new(0.5, 0, 1, -125)
		labelContainer.BackgroundTransparency = 1
		label.TextTransparency = 1
		label.Text = mode == "Stopped" and "[V] ВРЕМЯ ОСТАНОВЛЕНО" or "[C] ЗАМЕДЛЕНИЕ 0.25x"
		label.TextColor3 = mode == "Stopped" and Color3.fromRGB(235, 235, 235) or Color3.fromRGB(130, 215, 255)
		stroke.Color = mode == "Stopped" and Color3.fromRGB(190, 190, 190) or Color3.fromRGB(80, 190, 255)
		TweenService:Create(labelContainer, TweenInfo.new(0.3, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
			Position = UDim2.new(0.5, 0, 1, -135),
			BackgroundTransparency = 0.25,
		}):Play()
		TweenService:Create(label, TweenInfo.new(0.3), {
			TextTransparency = 0,
		}):Play()
	end

	local api = {}
	function api.setState(state)
		if typeof(state) ~= "table" then
			return
		end
		local mode = state.Stopped == true and "Stopped" or ((state.Scale or 1) < 1 and "Slow" or "Normal")
		if mode == currentMode then
			return
		end
		currentMode = mode
		colorCorrection.Enabled = mode == "Stopped"
		colorCorrection.Saturation = mode == "Stopped" and -0.8 or 0
		applySoundMode(mode)
		showLabel(mode)
		if mode ~= "Normal" then
			Theme.playUiSound("Error", 0.18)
		end
	end

	return api
end


return TimeEffects

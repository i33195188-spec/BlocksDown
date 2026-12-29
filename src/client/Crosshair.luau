-- Тактический прицел по центру экрана с aim-подсветом и плавным расширением.

local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")

local Crosshair = {}

local WHITE = Color3.fromRGB(245, 245, 245)
local ORANGE = Color3.fromRGB(245, 175, 25)
local BLACK = Color3.fromRGB(0, 0, 0)


function Crosshair.create(playerGui)
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "BlocksDownCrosshair"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 11
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local root = Instance.new("Frame")
	root.Name = "Crosshair"
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Size = UDim2.fromOffset(56, 56)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Visible = false
	root.ZIndex = 20
	root.Parent = screenGui

	local function addStroke(guiObject, color, transparency, thickness)
		local stroke = Instance.new("UIStroke")
		stroke.Color = color
		stroke.Transparency = transparency
		stroke.Thickness = thickness
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = guiObject
		return stroke
	end

	local function createRing(name, size, color, transparency, thickness)
		local ring = Instance.new("Frame")
		ring.Name = name
		ring.Position = UDim2.fromScale(0.5, 0.5)
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Size = UDim2.fromOffset(size, size)
		ring.BackgroundTransparency = 1
		ring.BorderSizePixel = 0
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = ring
		local stroke = addStroke(ring, color, transparency, thickness)
		ring.Parent = root
		return ring, stroke
	end

	local ringOutline, _ = createRing("CrosshairRingOutline", 26, BLACK, 0.25, 3)
	local ring, ringStroke = createRing("CrosshairRing", 22, WHITE, 0.3, 1.5)

	local ticks = {}
	local function createTick(name, size)
		local tick = Instance.new("Frame")
		tick.Name = name
		tick.AnchorPoint = Vector2.new(0.5, 0.5)
		tick.Size = UDim2.fromOffset(size.X, size.Y)
		tick.BackgroundColor3 = WHITE
		tick.BackgroundTransparency = 0.25
		tick.BorderSizePixel = 0
		addStroke(tick, BLACK, 0.2, 1)
		tick.Parent = root
		table.insert(ticks, tick)
		return tick
	end

	local topTick = createTick("CrosshairTop", Vector2.new(2, 8))
	local bottomTick = createTick("CrosshairBottom", Vector2.new(2, 8))
	local leftTick = createTick("CrosshairLeft", Vector2.new(8, 2))
	local rightTick = createTick("CrosshairRight", Vector2.new(8, 2))
	local centerDot = createTick("CrosshairCenter", Vector2.new(3, 3))
	centerDot.Position = UDim2.fromScale(0.5, 0.5)

	local hitmarkerParts = {}
	for index, hitmarker in ipairs({
		{ Position = UDim2.new(0.5, -8, 0.5, -8), Rotation = 45 },
		{ Position = UDim2.new(0.5, 8, 0.5, -8), Rotation = -45 },
		{ Position = UDim2.new(0.5, -8, 0.5, 8), Rotation = -45 },
		{ Position = UDim2.new(0.5, 8, 0.5, 8), Rotation = 45 },
	}) do
		local part = Instance.new("Frame")
		part.Name = "Hitmarker" .. index
		part.AnchorPoint = Vector2.new(0.5, 0.5)
		part.Position = hitmarker.Position
		part.Size = UDim2.fromOffset(2, 9)
		part.Rotation = hitmarker.Rotation
		part.BackgroundColor3 = Color3.fromRGB(255, 245, 220)
		part.BackgroundTransparency = 1
		part.BorderSizePixel = 0
		addStroke(part, BLACK, 0.15, 1)
		part.Parent = root
		table.insert(hitmarkerParts, part)
	end

	local hitmarkerSound = Instance.new("Sound")
	hitmarkerSound.Name = "BlocksDownHitmarker"
	hitmarkerSound.SoundId = "rbxassetid://6895079853"
	hitmarkerSound.Volume = 0.35
	hitmarkerSound.PlaybackSpeed = 1.8
	hitmarkerSound.Parent = SoundService

	local spreadValue = Instance.new("NumberValue")
	spreadValue.Name = "Spread"
	spreadValue.Value = 0
	spreadValue.Parent = root

	local function layoutReticle()
		local gap = 14 + spreadValue.Value * 5
		local ringSize = 22 + spreadValue.Value * 4
		ringOutline.Size = UDim2.fromOffset(ringSize + 4, ringSize + 4)
		ring.Size = UDim2.fromOffset(ringSize, ringSize)
		topTick.Position = UDim2.new(0.5, 0, 0.5, -gap - 4)
		bottomTick.Position = UDim2.new(0.5, 0, 0.5, gap + 4)
		leftTick.Position = UDim2.new(0.5, -gap - 4, 0.5, 0)
		rightTick.Position = UDim2.new(0.5, gap + 4, 0.5, 0)
	end
	spreadValue.Changed:Connect(layoutReticle)
	layoutReticle()

	local tweens = {}
	local hitmarkerTweens = {}
	local targetActive = false
	local pulseVersion = 0

	local function cancelTweens()
		for _, tween in ipairs(tweens) do
			tween:Cancel()
		end
		tweens = {}
	end

	local function applyVisual(active)
		cancelTweens()
		local duration = active and 0.12 or 0.18
		local color = active and ORANGE or WHITE
		local info = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

		local spreadTween = TweenService:Create(spreadValue, info, {
			Value = active and 1 or 0,
		})
		table.insert(tweens, spreadTween)
		spreadTween:Play()

		for _, tick in ipairs(ticks) do
			local tween = TweenService:Create(tick, info, {
				BackgroundColor3 = color,
				BackgroundTransparency = active and 0.08 or 0.25,
			})
			table.insert(tweens, tween)
			tween:Play()
		end

		local ringTween = TweenService:Create(ringStroke, info, {
			Color = color,
			Transparency = active and 0.1 or 0.3,
		})
		table.insert(tweens, ringTween)
		ringTween:Play()
	end

	local function setTargeting(active)
		active = active == true
		if targetActive == active then
			return
		end
		targetActive = active
		pulseVersion += 1
		applyVisual(targetActive)
	end

	local function pulse()
		pulseVersion += 1
		local version = pulseVersion
		applyVisual(true)
		task.delay(0.12, function()
			if version == pulseVersion then
				applyVisual(targetActive)
			end
		end)
	end

	local api = {}
	function api.setVisible(visible)
		root.Visible = visible == true
		pulseVersion += 1
		cancelTweens()
		if root.Visible then
			applyVisual(targetActive)
		end
	end
	function api.setTargeting(active)
		setTargeting(active)
	end
	function api.pulse()
		pulse()
	end
	function api.hitmarker()
		for _, tween in ipairs(hitmarkerTweens) do
			tween:Cancel()
		end
		table.clear(hitmarkerTweens)
		for _, part in ipairs(hitmarkerParts) do
			part.BackgroundTransparency = 0
			local tween = TweenService:Create(part, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				BackgroundTransparency = 1,
			})
			table.insert(hitmarkerTweens, tween)
			tween:Play()
		end
		hitmarkerSound:Stop()
		hitmarkerSound.TimePosition = 0
		hitmarkerSound:Play()
	end

	applyVisual(false)
	return api
end


return Crosshair

-- Два интерактивных NPC на активной карте.
-- Модели и диалоговые пузыри реплицируются клиентам; сервер отвечает за поведение.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AchievementManager = require(script.Parent.AchievementManager)
local NPCDialogues = require(ReplicatedStorage.Shared.NPCDialogues)

local NPCManager = {}

local initialized = false
local npcsByMap = {}
local timeStopped = false
local scanAccumulator = 0
local interactNpc = nil


local function findSpawn(root)
	if root:IsA("SpawnLocation") then
		return root
	end
	for _, descendant in ipairs(root:GetDescendants()) do
		if descendant:IsA("SpawnLocation") then
			return descendant
		end
	end
	return nil
end


local function createPart(model, name, size, position, color, material, shape)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Position = position
	part.Color = color
	part.Material = material
	part.Shape = shape or Enum.PartType.Block
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	-- Атрибут уже понимается модулем разрушений как запрет на разрушение.
	part:SetAttribute("Indestructible", true)
	part.Parent = model
	return part
end


local function createDialogueGui(model, head, npcName, role)
	local gui = Instance.new("BillboardGui")
	gui.Name = "NpcDialogue"
	gui.Adornee = head
	gui.Size = UDim2.fromOffset(250, 112)
	gui.StudsOffset = Vector3.new(0, 2.4, 0)
	gui.MaxDistance = 45
	gui.AlwaysOnTop = false

	local bubble = Instance.new("Frame")
	bubble.BackgroundColor3 = Color3.fromRGB(22, 26, 30)
	bubble.BackgroundTransparency = 0.12
	bubble.BorderSizePixel = 0
	bubble.Size = UDim2.fromScale(1, 1)
	bubble.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = bubble
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(245, 175, 25)
	stroke.Transparency = 0.35
	stroke.Thickness = 2
	stroke.Parent = bubble

	local nameLabel = Instance.new("TextLabel")
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.Text = npcName .. " // " .. role
	nameLabel.TextColor3 = Color3.fromRGB(245, 175, 25)
	nameLabel.TextSize = 13
	nameLabel.TextWrapped = true
	nameLabel.TextXAlignment = Enum.TextXAlignment.Center
	nameLabel.Position = UDim2.fromOffset(8, 6)
	nameLabel.Size = UDim2.new(1, -16, 0, 28)
	nameLabel.Parent = bubble

	local dialogueLabel = Instance.new("TextLabel")
	dialogueLabel.Name = "DialogueText"
	dialogueLabel.BackgroundTransparency = 1
	dialogueLabel.Font = Enum.Font.GothamMedium
	dialogueLabel.Text = ""
	dialogueLabel.TextColor3 = Color3.fromRGB(240, 240, 240)
	dialogueLabel.TextSize = 14
	dialogueLabel.TextWrapped = true
	dialogueLabel.TextXAlignment = Enum.TextXAlignment.Center
	dialogueLabel.TextYAlignment = Enum.TextYAlignment.Top
	dialogueLabel.Position = UDim2.fromOffset(10, 36)
	dialogueLabel.Size = UDim2.new(1, -20, 1, -42)
	dialogueLabel.Parent = bubble
	local sizeConstraint = Instance.new("UITextSizeConstraint")
	sizeConstraint.MaxTextSize = 14
	sizeConstraint.Parent = dialogueLabel

	gui.Parent = model
	return gui, dialogueLabel
end


local function createNpc(map, spawn, id, index)
	local isMax = id == "Max"
	local displayName = isMax and "Макс" or "Доктор Вектор"
	local role = isMax and "ИНЖЕНЕР" or "ИССЛЕДОВАТЕЛЬ"
	local offset = index == 1 and Vector3.new(-4, 0, 4) or Vector3.new(4, 0, 4)
	local origin = spawn.Position + offset
	local model = Instance.new("Model")
	model.Name = isMax and "NpcMax" or "NpcVector"
	model:SetAttribute("Npc", true)
	model:SetAttribute("NpcId", id)

	-- Отдельная палитра помогает отличить инженера от учёного.
	local bodyColor = isMax and Color3.fromRGB(70, 85, 65) or Color3.fromRGB(70, 65, 110)
	local skinColor = isMax and Color3.fromRGB(190, 145, 110) or Color3.fromRGB(210, 170, 140)
	local torso = createPart(model, "Torso", Vector3.new(2, 2.4, 1), origin + Vector3.new(0, 2.2, 0), bodyColor, isMax and Enum.Material.Metal or Enum.Material.SmoothPlastic)
	torso.CanQuery = true
	local head = createPart(model, "Head", Vector3.new(1.25, 1.25, 1.25), origin + Vector3.new(0, 4, 0), skinColor, Enum.Material.SmoothPlastic)
	createPart(model, "LeftArm", Vector3.new(0.65, 2, 0.65), origin + Vector3.new(-1.35, 2.2, 0), bodyColor, Enum.Material.SmoothPlastic)
	createPart(model, "RightArm", Vector3.new(0.65, 2, 0.65), origin + Vector3.new(1.35, 2.2, 0), bodyColor, Enum.Material.SmoothPlastic)
	createPart(model, "LeftLeg", Vector3.new(0.75, 1.8, 0.8), origin + Vector3.new(-0.55, 0.9, 0), Color3.fromRGB(40, 45, 55), Enum.Material.Rubber)
	createPart(model, "RightLeg", Vector3.new(0.75, 1.8, 0.8), origin + Vector3.new(0.55, 0.9, 0), Color3.fromRGB(40, 45, 55), Enum.Material.Rubber)

	if isMax then
		createPart(model, "Helmet", Vector3.new(1.45, 0.35, 1.45), origin + Vector3.new(0, 4.75, 0), Color3.fromRGB(245, 175, 25), Enum.Material.Neon)
	else
		createPart(model, "Goggles", Vector3.new(1.35, 0.35, 0.25), origin + Vector3.new(0, 4.15, -0.7), Color3.fromRGB(80, 220, 255), Enum.Material.Neon)
		createPart(model, "Antenna", Vector3.new(0.12, 1.1, 0.12), origin + Vector3.new(0.45, 5, 0), Color3.fromRGB(80, 220, 255), Enum.Material.Neon)
	end

	model.PrimaryPart = torso
	model.Parent = map
	local _, dialogueLabel = createDialogueGui(model, head, displayName, role)

	local npc = {
		Id = id,
		Name = displayName,
		Model = model,
		Head = head,
		Torso = torso,
		DialogueLabel = dialogueLabel,
		LastPhraseIndex = 0,
		LastSaid = 0,
		LastGreeting = 0,
		TypingVersion = 0,
		MoveVersion = 0,
		ReactionTimes = {},
	}

	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = "ПОГОВОРИТЬ"
	prompt.ActionText = "ГОВОРИТЬ"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 5
	pcall(function()
		prompt.RequiresLineOfSight = false
	end)
	prompt.Parent = torso
	prompt.Triggered:Connect(function(player)
		interactNpc(npc, player)
	end)
	return npc
end


local function getTextLength(text)
	if utf8 and utf8.len then
		return utf8.len(text) or #text
	end
	return #text
end


local function getTextPrefix(text, characterCount)
	if utf8 and utf8.offset then
		local position = 1
		for _ = 1, characterCount do
			local nextPosition = utf8.offset(text, 2, position)
			if not nextPosition then
				return text
			end
			position = nextPosition
		end
		return string.sub(text, 1, position - 1)
	end
	return string.sub(text, 1, characterCount)
end


local function say(npc, situation, ignoreTimeStop)
	if not npc.Model.Parent or (timeStopped and not ignoreTimeStop) then
		return
	end
	local dialogue = NPCDialogues[npc.Id]
	local phrases = dialogue and dialogue.Situations[situation]
	if not phrases or #phrases == 0 then
		phrases = dialogue and dialogue.Situations.Idle or {}
	end
	if #phrases == 0 then
		return
	end

	local index = math.random(1, #phrases)
	if #phrases > 1 and index == npc.LastPhraseIndex then
		index = index % #phrases + 1
	end
	npc.LastPhraseIndex = index
	local text = phrases[index]
	npc.TypingVersion += 1
	local version = npc.TypingVersion
	npc.DialogueLabel.Text = ""
	npc.LastSaid = os.clock()

	local characterCount = getTextLength(text)
	task.spawn(function()
		for characterIndex = 1, characterCount do
			if version ~= npc.TypingVersion or not npc.DialogueLabel.Parent or (timeStopped and not ignoreTimeStop) then
				return
			end
			npc.DialogueLabel.Text = getTextPrefix(text, characterIndex)
			task.wait(0.018)
		end
	end)
end


interactNpc = function(npc, player)
	if not player or not npc.Model.Parent then
		return
	end
	AchievementManager.record(player, "NpcTotal", 1)
	if npc.Id == "Max" then
		AchievementManager.record(player, "NpcMax", 1)
	else
		AchievementManager.record(player, "NpcVector", 1)
	end
	say(npc, "Greeting", true)
end


local function canReact(npc, kind)
	local now = os.clock()
	local last = npc.ReactionTimes[kind] or 0
	if now - last < 5 then
		return false
	end
	npc.ReactionTimes[kind] = now
	return true
end


local function moveNpc(npc, target, crouch)
	npc.MoveVersion += 1
	local version = npc.MoveVersion
	local start = npc.Model:GetPivot()
	task.spawn(function()
		for step = 1, 8 do
			if version ~= npc.MoveVersion or not npc.Model.Parent or timeStopped then
				return
			end
			local ratio = step / 8
			local position = start.Position:Lerp(target, ratio)
			if crouch then
				position -= Vector3.new(0, math.sin(ratio * math.pi) * 0.45, 0)
			end
			npc.Model:PivotTo(CFrame.new(position) * start.Rotation)
			task.wait(0.03)
		end
	end)
end


local function fleeNpc(npc, fromPosition)
	local current = npc.Model:GetPivot().Position
	local away = current - fromPosition
	if away.Magnitude < 0.1 then
		away = Vector3.new(1, 0, 0)
	end
	local target = current + away.Unit * 4
	target = Vector3.new(target.X, current.Y, target.Z)
	moveNpc(npc, target, false)
end


function NPCManager.notify(kind, position, player)
	if not initialized then
		return
	end
	for map, npcs in pairs(npcsByMap) do
		if map.Parent then
			for _, npc in ipairs(npcs) do
				if not npc.Model.Parent then
					continue
				end
				local npcPosition = npc.Model:GetPivot().Position
				local reference = position
				if not reference and player and player.Character then
					local root = player.Character:FindFirstChild("HumanoidRootPart")
					reference = root and root.Position or nil
				end
				local distance = reference and (npcPosition - reference).Magnitude or 100
				local situation = nil
				if kind == "C4Install" and distance < 18 then
					situation = "C4Install"
					if distance < 7 then
						fleeNpc(npc, reference)
					end
				elseif kind == "Explosion" and distance < 28 then
					situation = "Explosion"
					if distance < 14 then
						moveNpc(npc, npcPosition, true)
					end
				elseif kind == "SlowMo" and distance < 35 then
					situation = "SlowMo"
				elseif kind == "TimeStop" and distance < 35 then
					situation = "TimeStop"
				elseif kind == "Jetpack" and distance < 35 then
					situation = "Jetpack"
				elseif (kind == "Fuel" or kind == "LowFuel") and distance < 35 then
					situation = "LowFuel"
				elseif kind == "Crouch" and distance < 25 then
					situation = "Crouch"
				elseif kind == "Sprint" and distance < 25 then
					situation = "Sprint"
				elseif kind == "Melee" and distance < 20 then
					situation = "Melee"
				elseif kind == "Damage" and distance < 24 then
					situation = "Damage"
				elseif kind == "Glass" and distance < 20 then
					situation = "Glass"
				elseif kind == "Collapse" and distance < 25 then
					situation = "Collapse"
				elseif kind == "BigVoxel" and distance < 20 then
					situation = "BigVoxel"
				end
				if situation and canReact(npc, kind) then
					say(npc, situation, kind == "TimeStop")
				end
			end
		end
	end
end


function NPCManager.setTimeState(stopped, _scale)
	timeStopped = stopped == true
	for _, npcs in pairs(npcsByMap) do
		for _, npc in ipairs(npcs) do
			npc.MoveVersion += 1
		end
	end
end


local function scanMaps()
	for map in pairs(npcsByMap) do
		if not map.Parent then
			npcsByMap[map] = nil
		end
	end
	local activeMap = workspace:FindFirstChild("ActiveMap")
	if not activeMap or npcsByMap[activeMap] then
		return
	end
	local spawn = findSpawn(activeMap)
	if not spawn then
		return
	end
	local npcs = {
		createNpc(activeMap, spawn, "Max", 1),
		createNpc(activeMap, spawn, "Vector", 2),
	}
	npcsByMap[activeMap] = npcs
	for _, npc in ipairs(npcs) do
		task.delay(1, function()
			say(npc, "MapStart", true)
		end)
	end
end


local function updateNpcs()
	for map, npcs in pairs(npcsByMap) do
		if not map.Parent then
			npcsByMap[map] = nil
			continue
		end
		for _, npc in ipairs(npcs) do
			if npc.Model.Parent and not timeStopped then
				local nearestPlayer = nil
				local nearestDistance = 16
				for _, player in ipairs(Players:GetPlayers()) do
					local character = player.Character
					local head = character and character:FindFirstChild("Head")
					if head then
						local distance = (head.Position - npc.Head.Position).Magnitude
						if distance < nearestDistance then
							nearestDistance = distance
							nearestPlayer = player
						end
					end
				end
				if nearestPlayer then
					local playerHead = nearestPlayer.Character:FindFirstChild("Head")
					local flatTarget = Vector3.new(playerHead.Position.X, npc.Head.Position.Y, playerHead.Position.Z)
					if (flatTarget - npc.Head.Position).Magnitude > 0.2 then
						npc.Head.CFrame = CFrame.lookAt(npc.Head.Position, flatTarget)
					end
					if nearestDistance < 3.5 and os.clock() - npc.LastGreeting > 15 then
						npc.LastGreeting = os.clock()
						say(npc, "Greeting")
					end
				end
			end
		end
	end
end


function NPCManager.setup()
	if initialized then
		return
	end
	initialized = true
	workspace.DescendantAdded:Connect(function(instance)
		if not instance:IsA("SpawnLocation") then
			return
		end
		local ancestor = instance.Parent
		while ancestor and ancestor.Name ~= "ActiveMap" do
			ancestor = ancestor.Parent
		end
		if ancestor then
			task.defer(scanMaps)
		end
	end)
	RunService.Heartbeat:Connect(function(deltaTime)
		scanAccumulator += deltaTime
		if scanAccumulator < 0.25 then
			return
		end
		scanAccumulator = 0
		scanMaps()
		updateNpcs()
	end)
	task.spawn(scanMaps)
end


return NPCManager

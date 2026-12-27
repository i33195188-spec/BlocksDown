-- Полноценные NPC-rig с Humanoid и ИИ передвижения через Humanoid:MoveTo().

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AchievementManager = require(script.Parent.AchievementManager)
local NPCDialogues = require(ReplicatedStorage.Shared.NPCDialogues)

local NPCManager = {}

local initialized = false
local npcsByMap = {}
local timeStopped = false
local timeScale = 1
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


local function getGroundPosition(position, height)
	local spawnHeight = height or 3
	local origin = position + Vector3.new(0, 8, 0)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignored = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			table.insert(ignored, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignored
	local hit = workspace:Raycast(origin, Vector3.new(0, -40, 0), params)
	local groundY = hit and hit.Position.Y or (position.Y - spawnHeight)
	return Vector3.new(origin.X, groundY + spawnHeight, origin.Z)
end


local function createRigPart(model, name, size, position, color, material, canCollide)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Position = position
	part.Color = color
	part.Material = material
	part.Anchored = false
	part.CanCollide = canCollide ~= false
	part.CanQuery = true
	part.CanTouch = false
	part:SetAttribute("Indestructible", true)
	part.Parent = model
	return part
end


local function weldParts(part0, part1)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = part0
	weld.Part1 = part1
	weld.Parent = part0
end


local function createMotor(part0, part1, name)
	local motor = Instance.new("Motor6D")
	motor.Name = name
	motor.C0 = part0.CFrame:toObjectSpace(part1.CFrame)
	motor.C1 = CFrame.identity
	motor.Part0 = part0
	motor.Part1 = part1
	motor.Parent = part0
	return motor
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
	bubble.BackgroundColor3 = Color3.fromRGB(18, 22, 28)
	bubble.BackgroundTransparency = 0.12
	bubble.BorderSizePixel = 0
	bubble.Size = UDim2.fromScale(1, 1)
	bubble.Parent = gui
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(30, 36, 44)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(18, 22, 28)),
	})
	gradient.Rotation = 90
	gradient.Parent = bubble
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = bubble
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 165, 0)
	stroke.Transparency = 0.35
	stroke.Thickness = 2
	stroke.Parent = bubble

	local nameLabel = Instance.new("TextLabel")
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.Text = npcName .. " // " .. role
	nameLabel.TextColor3 = Color3.fromRGB(255, 165, 0)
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


local function createR6Face(head)
	local mesh = Instance.new("SpecialMesh")
	mesh.Name = "RoundedMesh"
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = Vector3.new(1.05, 1.05, 1.05)
	mesh.Parent = head

	local surface = Instance.new("SurfaceGui")
	surface.Name = "Face"
	surface.ResetOnSpawn = false
	surface.LightInfluence = 0
	surface.Parent = head

	local face = Instance.new("TextLabel")
	face.BackgroundTransparency = 1
	face.Font = Enum.Font.GothamBold
	face.Text = "•  •\n‿"
	face.TextColor3 = Color3.fromRGB(35, 35, 35)
	face.TextSize = 18
	face.Size = UDim2.fromScale(1, 1)
	face.Parent = surface
end


-- Собирает полноценный R6-rig: Humanoid управляет Motor6D суставами.
local function CreateHumanoidNPC(name, position, shirtColor, pantsColor)
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("Npc", true)

	local root = createRigPart(model, "HumanoidRootPart", Vector3.new(2, 1, 1), position, shirtColor, Enum.Material.Metal, true)
	local torso = createRigPart(model, "Torso", Vector3.new(2, 2, 1), position + Vector3.new(0, 0.5, 0), shirtColor, Enum.Material.SmoothPlastic, true)
	local head = createRigPart(model, "Head", Vector3.new(1, 1, 1), torso.Position + Vector3.new(0, 1.5, 0), Color3.fromRGB(205, 165, 135), Enum.Material.SmoothPlastic, false)
	local leftArm = createRigPart(model, "Left Arm", Vector3.new(1, 2, 1), torso.Position + Vector3.new(-1.5, 0, 0), shirtColor, Enum.Material.SmoothPlastic, false)
	local rightArm = createRigPart(model, "Right Arm", Vector3.new(1, 2, 1), torso.Position + Vector3.new(1.5, 0, 0), shirtColor, Enum.Material.SmoothPlastic, false)
	local leftLeg = createRigPart(model, "Left Leg", Vector3.new(1, 2, 1), position + Vector3.new(-0.5, -2, 0), pantsColor, Enum.Material.Rubber, false)
	local rightLeg = createRigPart(model, "Right Leg", Vector3.new(1, 2, 1), position + Vector3.new(0.5, -2, 0), pantsColor, Enum.Material.Rubber, false)

	weldParts(root, torso)
	local neck = createMotor(torso, head, "Neck")
	createMotor(torso, leftArm, "LeftShoulder")
	createMotor(torso, rightArm, "RightShoulder")
	createMotor(root, leftLeg, "LeftHip")
	createMotor(root, rightLeg, "RightHip")
	createR6Face(head)

	model.PrimaryPart = root
	local humanoid = Instance.new("Humanoid")
	humanoid.Name = "Humanoid"
	humanoid.WalkSpeed = 12
	humanoid.HipHeight = 0
	humanoid.JumpHeight = 7
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = true
	pcall(function()
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	end)
	humanoid.Parent = model
	return model, humanoid, root, head, torso, neck
end


local function createNpc(map, spawn, id, index)
	local isMax = id == "Max"
	local displayName = isMax and "Макс" or "Доктор Вектор"
	local role = isMax and "ИНЖЕНЕР" or "ИССЛЕДОВАТЕЛЬ"
	local offset = index == 1 and Vector3.new(-4, 0, 4) or Vector3.new(4, 0, 4)
	-- Raycast вниз гарантирует спавн ровно на 3 studs выше поверхности.
	local origin = getGroundPosition(spawn.Position + offset, 3)
	local bodyColor = isMax and Color3.fromRGB(70, 85, 65) or Color3.fromRGB(70, 65, 110)
	local clothingColor = isMax and Color3.fromRGB(40, 45, 55) or Color3.fromRGB(45, 40, 65)
	local model, humanoid, root, head, torso, neck = CreateHumanoidNPC(displayName, origin, bodyColor, clothingColor)
	model.Name = isMax and "NpcMax" or "NpcVector"
	model:SetAttribute("NpcId", id)

	if isMax then
		local helmet = createRigPart(model, "Helmet", Vector3.new(1.2, 0.25, 1.2), head.Position + Vector3.new(0, 0.65, 0), Color3.fromRGB(255, 165, 0), Enum.Material.Neon, false)
		weldParts(head, helmet)
		local backpack = createRigPart(model, "Backpack", Vector3.new(0.8, 1, 0.4), torso.Position + Vector3.new(0, 0, 0.7), clothingColor, Enum.Material.Metal, false)
		weldParts(torso, backpack)
	else
		local goggles = createRigPart(model, "Goggles", Vector3.new(1.1, 0.25, 0.2), head.Position + Vector3.new(0, 0.15, -0.55), Color3.fromRGB(80, 220, 255), Enum.Material.Neon, false)
		weldParts(head, goggles)
		local antenna = createRigPart(model, "Antenna", Vector3.new(0.1, 0.8, 0.1), head.Position + Vector3.new(0.4, 0.9, 0), Color3.fromRGB(80, 220, 255), Enum.Material.Neon, false)
		weldParts(head, antenna)
	end

	model.Parent = map
	model:PivotTo(CFrame.new(origin))
	local _, dialogueLabel = createDialogueGui(model, head, displayName, role)

	local npc = {
		Id = id,
		Name = displayName,
		Model = model,
		Humanoid = humanoid,
		Root = root,
		Head = head,
		Torso = torso,
		Neck = neck,
		HomePosition = origin,
		DialogueLabel = dialogueLabel,
		LastPhraseIndex = 0,
		LastSaid = 0,
		LastGreeting = 0,
		TypingVersion = 0,
		ReactionTimes = {},
		Mode = "Wander",
		Target = nil,
		ModeUntil = 0,
		NextDecision = 0,
		Frozen = false,
		FrozenParts = {},
	}

	humanoid.MoveToFinished:Connect(function(reached)
		if reached and npc.Mode ~= "Panic" and not timeStopped then
			npc.Mode = "Wander"
			npc.NextDecision = 0
		end
	end)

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


local function walkingSpeed(baseSpeed)
	return baseSpeed * (timeStopped and 0 or timeScale)
end


local function setDestination(npc, target, mode, duration)
	if timeStopped or not npc.Humanoid.Parent then
		return
	end
	npc.Mode = mode
	npc.Target = target
	npc.ModeUntil = os.clock() + (duration or 4)
	npc.NextDecision = npc.ModeUntil
	npc.Humanoid.WalkSpeed = walkingSpeed(mode == "Panic" and 16 or 12)
	npc.Humanoid:MoveTo(target)
end


local function wanderNpc(npc)
	local angle = math.random() * math.pi * 2
	local distance = 4 + math.random() * 8
	local target = getGroundPosition(npc.HomePosition + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance))
	setDestination(npc, target, "Wander", 5 + math.random() * 5)
end


local function fleeNpc(npc, fromPosition)
	local current = npc.Root.Position
	local away = current - fromPosition
	if away.Magnitude < 0.1 then
		away = Vector3.new(1, 0, 0)
	end
	local target = getGroundPosition(current + away.Unit * 7)
	setDestination(npc, target, "Panic", 3)
end


local function inspectNpc(npc, position)
	if npc.Mode == "Panic" then
		return
	end
	local target = getGroundPosition(position, 3)
	setDestination(npc, target, "Inspect", 4)
end


function NPCManager.notify(kind, position, player)
	if not initialized then
		return
	end
	for map, npcs in pairs(npcsByMap) do
		if map.Parent then
			for _, npc in ipairs(npcs) do
				if npc.Model.Parent then
					local npcPosition = npc.Root.Position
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
							fleeNpc(npc, reference)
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
						inspectNpc(npc, reference)
					elseif kind == "Glass" and distance < 20 then
						situation = "Glass"
						inspectNpc(npc, reference)
					elseif kind == "Collapse" and distance < 25 then
						situation = "Collapse"
						inspectNpc(npc, reference)
					elseif kind == "BigVoxel" and distance < 20 then
						situation = "BigVoxel"
						inspectNpc(npc, reference)
					end
					if situation and canReact(npc, kind) then
						say(npc, situation, kind == "TimeStop")
					end
				end
			end
		end
	end
end


local function freezeNpc(npc)
	if npc.Frozen then
		return
	end
	npc.Frozen = true
	npc.FrozenParts = {}
	for _, descendant in ipairs(npc.Model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			table.insert(npc.FrozenParts, {
				Part = descendant,
				Anchored = descendant.Anchored,
				Linear = descendant.AssemblyLinearVelocity,
				Angular = descendant.AssemblyAngularVelocity,
			})
			descendant.AssemblyLinearVelocity = Vector3.zero
			descendant.AssemblyAngularVelocity = Vector3.zero
			descendant.Anchored = true
		end
	end
	npc.Humanoid.WalkSpeed = 0
end


local function unfreezeNpc(npc)
	if not npc.Frozen then
		return
	end
	for _, state in ipairs(npc.FrozenParts) do
		if state.Part.Parent then
			state.Part.Anchored = state.Anchored
			if not state.Anchored then
				state.Part.AssemblyLinearVelocity = state.Linear
				state.Part.AssemblyAngularVelocity = state.Angular
			end
		end
	end
	npc.FrozenParts = {}
	npc.Frozen = false
	npc.Humanoid.WalkSpeed = walkingSpeed(12)
	npc.NextDecision = 0
end


function NPCManager.setTimeState(stopped, scale)
	timeStopped = stopped == true
	timeScale = scale or 1
	for _, npcs in pairs(npcsByMap) do
		for _, npc in ipairs(npcs) do
			if timeStopped then
				freezeNpc(npc)
			else
				unfreezeNpc(npc)
				npc.Humanoid.WalkSpeed = walkingSpeed(12)
			end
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
			wanderNpc(npc)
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
			if npc.Model.Parent and not timeStopped and not npc.Frozen then
				if npc.Root.Position.Y < -50 then
					local pivot = npc.Model:GetPivot()
					npc.Model:PivotTo(CFrame.new(npc.HomePosition) * pivot.Rotation)
					npc.Humanoid.Health = npc.Humanoid.MaxHealth
					wanderNpc(npc)
				end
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
						local localDirection = npc.Torso.CFrame:VectorToObjectSpace(flatTarget - npc.Head.Position)
						local yaw = math.atan2(localDirection.X, -localDirection.Z)
						npc.Neck.DesiredAngle = math.clamp(yaw, -1.2, 1.2)
					end
				end

				local now = os.clock()
				if npc.Mode == "Panic" or npc.Mode == "Inspect" then
					if now >= npc.ModeUntil then
						wanderNpc(npc)
					end
				elseif nearestPlayer and nearestDistance < 10 then
					if nearestDistance < 3.5 then
						if npc.Mode ~= "Idle" then
							npc.Mode = "Idle"
							npc.Humanoid:MoveTo(npc.Root.Position)
						end
						if now - npc.LastGreeting > 15 then
							npc.LastGreeting = now
							say(npc, "Greeting")
						end
					elseif now >= npc.NextDecision then
						local playerRoot = nearestPlayer.Character:FindFirstChild("HumanoidRootPart")
						if playerRoot then
							setDestination(npc, playerRoot.Position, "Approach", 2)
						end
					end
				elseif now >= npc.NextDecision or npc.Mode ~= "Wander" then
					wanderNpc(npc)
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

-- Клиентская сеть и экранные эффекты погодного инструмента "Молния".
-- Сервер присылает позицию удара; здесь создаются вспышка и тряска камеры.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local WeatherEffects = {}


function WeatherEffects.create(player, cameraController)
	local actionRemote = nil
	local flashVersion = 0
	local colorCorrection = nil

	local function playFlash(strength)
		flashVersion += 1
		local currentVersion = flashVersion
		if not colorCorrection then
			colorCorrection = Lighting:FindFirstChild("BlocksDownLightningColorCorrection")
			if not colorCorrection then
				colorCorrection = Instance.new("ColorCorrectionEffect")
				colorCorrection.Name = "BlocksDownLightningColorCorrection"
				colorCorrection.Parent = Lighting
			end
		end
		colorCorrection.Enabled = true
		colorCorrection.Brightness = 0.65 * math.clamp(strength, 0.1, 1)
		colorCorrection.Saturation = 0.2
		local tween = TweenService:Create(colorCorrection, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Brightness = 0,
		})
		tween:Play()
		task.delay(0.11, function()
			if currentVersion == flashVersion and colorCorrection then
				colorCorrection.Enabled = false
			end
		end)
	end

	-- Ожидаем серверные remote без Infinite yield при перезапуске игры.
	task.spawn(function()
		for _ = 1, 30 do
			local remotes = ReplicatedStorage:FindFirstChild("BlocksDownRemotes")
			local strikeRemote = remotes and remotes:FindFirstChild("WeatherAction")
			local fxRemote = remotes and remotes:FindFirstChild("WeatherFX")
			if strikeRemote and fxRemote then
				actionRemote = strikeRemote
				fxRemote.OnClientEvent:Connect(function(position)
					if typeof(position) ~= "Vector3" then
						return
					end
					local character = player.Character
					local root = character and (character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Head"))
					if not root then
						return
					end
					local distance = (root.Position - position).Magnitude
					if distance > 80 then
						return
					end
					local strength = math.clamp(1 - distance / 60, 0.1, 1)
					playFlash(strength)
					if cameraController and cameraController.addShake then
						cameraController.addShake(strength * 0.8, 0.25 + strength * 0.25)
					end
					if cameraController and cameraController.addFovKick then
						cameraController.addFovKick(strength * 2.5)
					end
					if strength > 0.55 and cameraController and cameraController.addHitstop then
						cameraController.addHitstop(0.035)
					end
				end)
				return
			end
			task.wait(0.5)
		end
	end)

	return {
		strike = function(direction)
			if not actionRemote or typeof(direction) ~= "Vector3" then
				return false
			end
			actionRemote:FireServer({ Direction = direction })
			return true
		end,
		playFlash = playFlash,
	}
end


return WeatherEffects

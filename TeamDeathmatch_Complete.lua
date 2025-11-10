-- Team Deathmatch System - COMPLETE & FULLY FIXED
-- Letakkan script ini di ServerScriptService
-- Command: /TDM untuk join game
-- By: Fixed Version - No More Bugs!

local Players = game:GetService("Players")
local Teams = game:GetService("Teams")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Konfigurasi
local TDM_FOLDER = workspace:WaitForChild("TeamDM")
local REQUIRED_PLAYERS = 6
local WIN_GUI_DURATION = 5
local FULL_GUI_DURATION = 3
local GAME_DURATION = 300 -- 5 menit (300 detik)
local JOIN_COOLDOWN = 2 -- Anti-spam

-- Status Game
local tdmPlayers = {}
local gameActive = false
local waitingForPlayers = false
local blackTeamPlayers = {}
local whiteTeamPlayers = {}
local gameStartTime = 0
local timerRunning = false
local gameStarted = false

-- Anti-spam & Tools storage
local joinCooldown = {}
local playerTools = {}
local usedSpawns = {}
local deathConnections = {} -- Track death event connections

-- ==================== UTILITY FUNCTIONS ====================

-- Clear ghost players
local function clearOldData()
	local actualPlayers = Players:GetPlayers()

	for i = #tdmPlayers, 1, -1 do
		local playerInList = tdmPlayers[i]
		local isStillInGame = false

		for _, actualPlayer in pairs(actualPlayers) do
			if actualPlayer == playerInList then
				isStillInGame = true
				break
			end
		end

		if not isStillInGame then
			table.remove(tdmPlayers, i)
			print("[TDM] Removed ghost player from tdmPlayers")
		end
	end
end

-- Check if player is already in TDM
local function isPlayerInTDM(player)
	for _, p in pairs(tdmPlayers) do
		if p == player then
			return true
		end
	end
	return false
end

-- Get unique spawn point to prevent collision
local function getUniqueSpawn()
	local available = {}
	for i = 1, 6 do
		if not usedSpawns[i] then
			table.insert(available, i)
		end
	end

	if #available > 0 then
		local spawn = available[math.random(#available)]
		usedSpawns[spawn] = true
		return spawn
	end

	return math.random(1, 6)
end

-- Setup Teams
local function setupTeams()
	local blackTeam = Teams:FindFirstChild("Black Team")
	if not blackTeam then
		blackTeam = Instance.new("Team")
		blackTeam.Name = "Black Team"
		blackTeam.TeamColor = BrickColor.new("Black")
		blackTeam.Parent = Teams
	end

	local whiteTeam = Teams:FindFirstChild("White Team")
	if not whiteTeam then
		whiteTeam = Instance.new("Team")
		whiteTeam.Name = "White Team"
		whiteTeam.TeamColor = BrickColor.new("White")
		whiteTeam.Parent = Teams
	end

	return blackTeam, whiteTeam
end

local blackTeam, whiteTeam = setupTeams()

-- ==================== PLAYER MANIPULATION ====================

-- Set warna kulit player
local function setSkinColor(player, color)
	if not player or not player.Parent then return end

	local character = player.Character
	if not character then return end

	local bodyParts = {"Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg"}
	for _, partName in pairs(bodyParts) do
		if not character:FindFirstChild(partName) then
			local success = pcall(function()
				character:WaitForChild(partName, 5)
			end)
			if not success then
				warn("[TDM] Failed to wait for " .. partName)
			end
		end
	end

	wait(0.2)

	local bodyColors = character:FindFirstChild("Body Colors")
	if not bodyColors then
		bodyColors = Instance.new("BodyColors")
		bodyColors.Parent = character
	end

	local targetColor = color == "black" and Color3.fromRGB(0, 0, 0) or Color3.fromRGB(255, 255, 255)

	bodyColors.HeadColor3 = targetColor
	bodyColors.TorsoColor3 = targetColor
	bodyColors.LeftArmColor3 = targetColor
	bodyColors.RightArmColor3 = targetColor
	bodyColors.LeftLegColor3 = targetColor
	bodyColors.RightLegColor3 = targetColor

	for _, part in pairs(character:GetDescendants()) do
		if part:IsA("BasePart") and (part.Name == "Head" or part.Name:find("Arm") or part.Name:find("Leg") or part.Name == "Torso") then
			part.Color = targetColor
		end
	end
end

-- Teleport player ke spawn point
local function teleportPlayer(player, spawnIndex)
	if not player or not player.Parent then return end

	local spawnPoint = TDM_FOLDER:FindFirstChild("tdm" .. spawnIndex)
	if not spawnPoint then
		warn("[TDM] Spawn point tdm" .. spawnIndex .. " tidak ditemukan!")
		return
	end

	local character = player.Character
	if not character then return end

	local humanoidRootPart = character:FindFirstChild("HumanoidRootPart")
	if not humanoidRootPart then
		humanoidRootPart = character:WaitForChild("HumanoidRootPart", 5)
	end

	if humanoidRootPart then
		for i = 1, 3 do
			humanoidRootPart.CFrame = spawnPoint.CFrame + Vector3.new(0, 3, 0)
			wait(0.1)

			local distance = (humanoidRootPart.Position - spawnPoint.Position).Magnitude
			if distance < 10 then
				return true
			end
		end
		warn("[TDM] Failed to teleport " .. player.Name .. " after 3 attempts")
	end
	return false
end

-- Freeze player dan simpan/hapus senjata
local function freezePlayer(player, freeze)
	if not player or not player.Parent then return end

	local character = player.Character
	if not character then return end

	local humanoid = character:FindFirstChild("Humanoid")
	local humanoidRootPart = character:FindFirstChild("HumanoidRootPart")

	if humanoid then
		humanoid.WalkSpeed = freeze and 0 or 16
		humanoid.JumpPower = freeze and 0 or 50
	end

	if humanoidRootPart then
		humanoidRootPart.Anchored = freeze
	end

	if freeze then
		if humanoid then
			humanoid:UnequipTools()
		end

		if not playerTools[player.UserId] then
			playerTools[player.UserId] = {}
		end

		local backpack = player:FindFirstChild("Backpack")
		if backpack then
			for _, tool in pairs(backpack:GetChildren()) do
				if tool:IsA("Tool") then
					table.insert(playerTools[player.UserId], tool:Clone())
					tool:Destroy()
				end
			end
		end

		for _, tool in pairs(character:GetChildren()) do
			if tool:IsA("Tool") then
				tool:Destroy()
			end
		end
	else
		if playerTools[player.UserId] and #playerTools[player.UserId] > 0 then
			local backpack = player:FindFirstChild("Backpack")
			if backpack then
				for _, tool in pairs(playerTools[player.UserId]) do
					local newTool = tool:Clone()
					newTool.Parent = backpack
				end
			end
		end
	end
end

-- Set invincibility
local function setInvincibility(player, invincible)
	if not player or not player.Parent then return end

	local character = player.Character
	if not character then return end

	local humanoid = character:FindFirstChild("Humanoid")
	if humanoid then
		if invincible then
			humanoid.MaxHealth = math.huge
			humanoid.Health = math.huge
		else
			humanoid.MaxHealth = 100
			humanoid.Health = 100
		end
	end
end

-- ==================== GUI FUNCTIONS ====================

local function createWaitingGUI(player)
	if not player or not player.Parent then return end

	local playerGui = player:WaitForChild("PlayerGui", 5)
	if not playerGui then return end

	local oldGUI = playerGui:FindFirstChild("TDM_WaitingGUI")
	if oldGUI then oldGUI:Destroy() end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "TDM_WaitingGUI"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = playerGui

	local textLabel = Instance.new("TextLabel")
	textLabel.Size = UDim2.new(0, 300, 0, 50)
	textLabel.Position = UDim2.new(0.5, -150, 0.5, -25)
	textLabel.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	textLabel.BackgroundTransparency = 0.5
	textLabel.BorderSizePixel = 2
	textLabel.BorderColor3 = Color3.fromRGB(255, 255, 255)
	textLabel.Text = "Tunggu pemain lain..."
	textLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	textLabel.TextSize = 20
	textLabel.Font = Enum.Font.SourceSansBold
	textLabel.Parent = screenGui
end

local function createFullGUI(player)
	if not player or not player.Parent then return end

	local playerGui = player:WaitForChild("PlayerGui", 5)
	if not playerGui then return end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "TDM_FullGUI"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = playerGui

	local textLabel = Instance.new("TextLabel")
	textLabel.Size = UDim2.new(0, 350, 0, 60)
	textLabel.Position = UDim2.new(0.5, -175, 0.5, -30)
	textLabel.BackgroundColor3 = Color3.fromRGB(200, 0, 0)
	textLabel.BackgroundTransparency = 0.3
	textLabel.BorderSizePixel = 3
	textLabel.BorderColor3 = Color3.fromRGB(255, 255, 255)
	textLabel.Text = "Arena TDM sedang penuh!"
	textLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	textLabel.TextSize = 24
	textLabel.Font = Enum.Font.SourceSansBold
	textLabel.Parent = screenGui

	delay(FULL_GUI_DURATION, function()
		if screenGui and screenGui.Parent then
			screenGui:Destroy()
		end
	end)
end

local function createTimerGUI(player)
	if not player or not player.Parent then return end

	local playerGui = player:WaitForChild("PlayerGui", 5)
	if not playerGui then return end

	local oldTimer = playerGui:FindFirstChild("TDM_TimerGUI")
	if oldTimer then oldTimer:Destroy() end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "TDM_TimerGUI"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = playerGui

	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(0, 200, 0, 50)
	frame.Position = UDim2.new(0.5, -100, 0, 10)
	frame.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	frame.BackgroundTransparency = 0.5
	frame.BorderSizePixel = 2
	frame.BorderColor3 = Color3.fromRGB(255, 215, 0)
	frame.Parent = screenGui

	local timerLabel = Instance.new("TextLabel")
	timerLabel.Name = "TimerLabel"
	timerLabel.Size = UDim2.new(1, 0, 1, 0)
	timerLabel.BackgroundTransparency = 1
	timerLabel.Text = "5:00"
	timerLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	timerLabel.TextSize = 28
	timerLabel.Font = Enum.Font.SourceSansBold
	timerLabel.Parent = frame
end

local function createTeamGUI(player, teamColor)
	if not player or not player.Parent then return end

	local playerGui = player:WaitForChild("PlayerGui", 5)
	if not playerGui then return end

	local oldTeamGUI = playerGui:FindFirstChild("TDM_TeamGUI")
	if oldTeamGUI then oldTeamGUI:Destroy() end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "TDM_TeamGUI"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = playerGui

	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(0, 180, 0, 100)
	frame.Position = UDim2.new(1, -190, 0, 70)
	frame.BackgroundColor3 = teamColor == "black" and Color3.fromRGB(0, 0, 0) or Color3.fromRGB(255, 255, 255)
	frame.BackgroundTransparency = 0.3
	frame.BorderSizePixel = 2
	frame.BorderColor3 = Color3.fromRGB(255, 215, 0)
	frame.Parent = screenGui

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(1, 0, 0, 25)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Text = "TEAM " .. (teamColor == "black" and "HITAM" or "PUTIH")
	titleLabel.TextColor3 = teamColor == "black" and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(0, 0, 0)
	titleLabel.TextSize = 16
	titleLabel.Font = Enum.Font.SourceSansBold
	titleLabel.Parent = frame

	local teammatesLabel = Instance.new("TextLabel")
	teammatesLabel.Name = "TeammatesLabel"
	teammatesLabel.Size = UDim2.new(1, -10, 1, -30)
	teammatesLabel.Position = UDim2.new(0, 5, 0, 25)
	teammatesLabel.BackgroundTransparency = 1
	teammatesLabel.Text = ""
	teammatesLabel.TextColor3 = teamColor == "black" and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(0, 0, 0)
	teammatesLabel.TextSize = 14
	teammatesLabel.Font = Enum.Font.SourceSans
	teammatesLabel.TextXAlignment = Enum.TextXAlignment.Left
	teammatesLabel.TextYAlignment = Enum.TextYAlignment.Top
	teammatesLabel.Parent = frame
end

local function updateTeamGUI(player, teamPlayers)
	if not player or not player.Parent then return end

	local playerGui = player:FindFirstChild("PlayerGui")
	if not playerGui then return end

	local teamGUI = playerGui:FindFirstChild("TDM_TeamGUI")
	if not teamGUI then return end

	local frame = teamGUI:FindFirstChildOfClass("Frame")
	if not frame then return end

	local teammatesLabel = frame:FindFirstChild("TeammatesLabel")
	if not teammatesLabel then return end

	local text = ""
	for _, teammate in pairs(teamPlayers) do
		if teammate and teammate.Parent then
			local char = teammate.Character
			local status = "💚"
			if char then
				local hum = char:FindFirstChild("Humanoid")
				if hum and hum.Health <= 0 then
					status = "💀"
				end
			end
			text = text .. status .. " " .. teammate.Name .. "\n"
		end
	end
	teammatesLabel.Text = text
end

local function createWinGUI(player, winningTeam)
	if not player or not player.Parent then return end

	local playerGui = player:WaitForChild("PlayerGui", 5)
	if not playerGui then return end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "TDM_WinGUI"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = playerGui

	local textLabel = Instance.new("TextLabel")
	textLabel.Size = UDim2.new(0, 400, 0, 80)
	textLabel.Position = UDim2.new(0.5, -200, 0.5, -40)

	if winningTeam == "draw" or winningTeam == "none" then
		textLabel.BackgroundColor3 = Color3.fromRGB(128, 128, 128)
		textLabel.Text = "DRAW! KEDUA TIM SEIMBANG!"
		textLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	else
		textLabel.BackgroundColor3 = winningTeam == "black" and Color3.fromRGB(0, 0, 0) or Color3.fromRGB(255, 255, 255)
		textLabel.Text = "TEAM KULIT " .. (winningTeam == "black" and "HITAM" or "PUTIH") .. " MENANG!"
		textLabel.TextColor3 = winningTeam == "black" and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(0, 0, 0)
	end

	textLabel.BackgroundTransparency = 0.3
	textLabel.BorderSizePixel = 3
	textLabel.BorderColor3 = Color3.fromRGB(255, 215, 0)
	textLabel.TextSize = 28
	textLabel.Font = Enum.Font.SourceSansBold
	textLabel.Parent = screenGui
end

local function removeGUI(player, guiName)
	if not player or not player.Parent then return end

	local playerGui = player:FindFirstChild("PlayerGui")
	if playerGui then
		local gui = playerGui:FindFirstChild(guiName)
		if gui then
			gui:Destroy()
		end
	end
end

-- ==================== MESSAGING ====================

local function sendGlobalMessage(message)
	for _, player in pairs(Players:GetPlayers()) do
		spawn(function()
			pcall(function()
				game:GetService("StarterGui"):SetCore("ChatMakeSystemMessage", {
					Text = "[TDM] " .. message,
					Color = Color3.fromRGB(255, 255, 0),
					Font = Enum.Font.SourceSansBold,
					TextSize = 18
				})
			end)
		end)
	end
end

local function sendPlayerMessage(player, message)
	if not player or not player.Parent then return end

	spawn(function()
		pcall(function()
			local starterGui = player:FindFirstChild("PlayerGui") and player:FindFirstChild("PlayerGui").Parent
			if starterGui then
				game:GetService("StarterGui"):SetCore("ChatMakeSystemMessage", {
					Text = "[TDM] " .. message,
					Color = Color3.fromRGB(255, 255, 0),
					Font = Enum.Font.SourceSansBold,
					TextSize = 18
				})
			end
		end)
	end)
end

-- ==================== GAME LOGIC ====================

local function updateTimer()
	while timerRunning and gameActive do
		local elapsed = tick() - gameStartTime
		local remaining = math.max(0, GAME_DURATION - elapsed)

		local minutes = math.floor(remaining / 60)
		local seconds = math.floor(remaining % 60)
		local timeText = string.format("%d:%02d", minutes, seconds)

		for _, player in pairs(tdmPlayers) do
			if player and player.Parent then
				pcall(function()
					local playerGui = player:FindFirstChild("PlayerGui")
					if playerGui then
						local timerGUI = playerGui:FindFirstChild("TDM_TimerGUI")
						if timerGUI then
							local frame = timerGUI:FindFirstChildOfClass("Frame")
							if frame then
								local timerLabel = frame:FindFirstChild("TimerLabel")
								if timerLabel then
									timerLabel.Text = timeText
								end
							end
						end
					end
				end)
			end
		end

		if remaining <= 0 then
			timerRunning = false
			endGameByTime()
			break
		end

		wait(1)
	end
end

function endGameByTime()
	if not gameActive then return end

	gameActive = false
	timerRunning = false

	local blackAlive = 0
	local whiteAlive = 0

	for _, player in pairs(blackTeamPlayers) do
		if player and player.Parent and player.Character then
			local hum = player.Character:FindFirstChild("Humanoid")
			if hum and hum.Health > 0 then
				blackAlive = blackAlive + 1
			end
		end
	end

	for _, player in pairs(whiteTeamPlayers) do
		if player and player.Parent and player.Character then
			local hum = player.Character:FindFirstChild("Humanoid")
			if hum and hum.Health > 0 then
				whiteAlive = whiteAlive + 1
			end
		end
	end

	local winningTeam
	if blackAlive > whiteAlive then
		winningTeam = "black"
	elseif whiteAlive > blackAlive then
		winningTeam = "white"
	else
		winningTeam = "draw"
	end

	sendGlobalMessage("⏰ WAKTU HABIS!")

	if winningTeam == "draw" then
		sendGlobalMessage("⚔️ DRAW! KEDUA TIM SEIMBANG!")
	else
		sendGlobalMessage("🏆 TIM KULIT " .. (winningTeam == "black" and "HITAM" or "PUTIH") .. " MENANG!")
	end

	for _, player in pairs(tdmPlayers) do
		if player and player.Parent then
			spawn(function()
				createWinGUI(player, winningTeam)
				wait(WIN_GUI_DURATION)
				removeGUI(player, "TDM_WinGUI")
			end)
		end
	end

	delay(WIN_GUI_DURATION + 1, function()
		resetTDM()
		sendGlobalMessage("✅ Arena TDM siap digunakan lagi!")
	end)
end

local function checkWinCondition()
	if not gameActive then return end

	clearOldData()

	local function teamStillAlive(teamPlayers)
		for i = #teamPlayers, 1, -1 do
			local player = teamPlayers[i]
			if not player or not player.Parent or not player.Character then
				table.remove(teamPlayers, i)
			else
				local humanoid = player.Character:FindFirstChild("Humanoid")
				if not humanoid or humanoid.Health <= 0 then
					table.remove(teamPlayers, i)
				end
			end
		end
		return #teamPlayers > 0
	end

	local blackAlive = teamStillAlive(blackTeamPlayers)
	local whiteAlive = teamStillAlive(whiteTeamPlayers)

	for _, player in pairs(blackTeamPlayers) do
		if player and player.Parent then
			updateTeamGUI(player, blackTeamPlayers)
		end
	end
	for _, player in pairs(whiteTeamPlayers) do
		if player and player.Parent then
			updateTeamGUI(player, whiteTeamPlayers)
		end
	end

	if (not blackAlive and #blackTeamPlayers == 0) or (not whiteAlive and #whiteTeamPlayers == 0) then
		gameActive = false
		timerRunning = false

		local winningTeam
		if blackAlive and #blackTeamPlayers > 0 then
			winningTeam = "black"
		elseif whiteAlive and #whiteTeamPlayers > 0 then
			winningTeam = "white"
		else
			winningTeam = "none"
		end

		sendGlobalMessage("🎯 TEAM DEATHMATCH SELESAI!")

		if winningTeam ~= "none" then
			sendGlobalMessage("🏆 TIM KULIT " .. (winningTeam == "black" and "HITAM" or "PUTIH") .. " MENANG!")
		else
			sendGlobalMessage("⚔️ SEMUA TIM GUGUR! DRAW!")
		end

		for _, player in pairs(tdmPlayers) do
			if player and player.Parent then
				spawn(function()
					createWinGUI(player, winningTeam)
					wait(WIN_GUI_DURATION)
					removeGUI(player, "TDM_WinGUI")
				end)
			end
		end

		delay(WIN_GUI_DURATION + 1, function()
			resetTDM()
			sendGlobalMessage("✅ Arena TDM siap digunakan lagi!")
		end)
	end
end

function resetTDM()
	gameActive = false
	waitingForPlayers = false
	timerRunning = false
	gameStarted = false

	-- Disconnect all death event listeners
	for playerId, connection in pairs(deathConnections) do
		if connection then
			connection:Disconnect()
		end
	end
	deathConnections = {}

	clearOldData()

	for _, player in pairs(tdmPlayers) do
		if player and player.Parent then
			removeGUI(player, "TDM_WaitingGUI")
			removeGUI(player, "TDM_WinGUI")
			removeGUI(player, "TDM_TimerGUI")
			removeGUI(player, "TDM_TeamGUI")

			freezePlayer(player, false)
			setInvincibility(player, false)

			player.Team = nil

			playerTools[player.UserId] = nil

			spawn(function()
				wait(0.3)
				if player and player.Parent then
					pcall(function()
						player:LoadCharacter()
					end)
				end
			end)
		end
	end

	tdmPlayers = {}
	blackTeamPlayers = {}
	whiteTeamPlayers = {}
	usedSpawns = {}

	print("[TDM] System reset complete")
end

local function assignTeams()
	local validPlayers = {}
	for _, p in pairs(tdmPlayers) do
		if p and p.Parent and p.Character then
			table.insert(validPlayers, p)
		end
	end

	if #validPlayers ~= REQUIRED_PLAYERS then
		warn("[TDM] Invalid player count: " .. #validPlayers .. " (expected " .. REQUIRED_PLAYERS .. ")")
		sendGlobalMessage("❌ Error: Tidak cukup pemain valid! Game dibatalkan.")
		resetTDM()
		return false
	end

	for i = 1, 3 do
		validPlayers[i].Team = blackTeam
		table.insert(blackTeamPlayers, validPlayers[i])
	end

	for i = 4, 6 do
		validPlayers[i].Team = whiteTeam
		table.insert(whiteTeamPlayers, validPlayers[i])
	end

	return true
end

local function startGame()
	if gameStarted then
		warn("[TDM] Game already started, ignoring duplicate call")
		return
	end

	gameStarted = true
	gameActive = true
	waitingForPlayers = false
	gameStartTime = tick()
	timerRunning = true

	if not assignTeams() then
		return
	end

	-- Clear used spawns untuk game baru
	usedSpawns = {}

	wait(0.5)

	for i = 1, 3 do
		local player = blackTeamPlayers[i]
		if player and player.Parent then
			setSkinColor(player, "black")
			wait(0.2)
			teleportPlayer(player, i)
			createTimerGUI(player)
			createTeamGUI(player, "black")
		end
	end

	for i = 1, 3 do
		local player = whiteTeamPlayers[i]
		if player and player.Parent then
			setSkinColor(player, "white")
			wait(0.2)
			teleportPlayer(player, i + 3)
			createTimerGUI(player)
			createTeamGUI(player, "white")
		end
	end

	wait(1)

	for _, player in pairs(tdmPlayers) do
		if player and player.Parent then
			removeGUI(player, "TDM_WaitingGUI")
			freezePlayer(player, false)
			setInvincibility(player, false)

			local teamPlayers = player.Team == blackTeam and blackTeamPlayers or whiteTeamPlayers
			updateTeamGUI(player, teamPlayers)
		end
	end

	sendGlobalMessage("⚔️ MULAI! SELAMAT BERTARUNG!")

	spawn(updateTimer)

	-- Monitor death events with proper cleanup
	for _, player in pairs(tdmPlayers) do
		if player and player.Character then
			local humanoid = player.Character:FindFirstChild("Humanoid")
			if humanoid then
				local connection = humanoid.Died:Connect(function()
					wait(0.5)
					checkWinCondition()
				end)
				deathConnections[player.UserId] = connection
			end
		end
	end
end

-- ==================== JOIN/LEAVE FUNCTIONS ====================

local function joinTDM(player)
	clearOldData()

	-- Anti-spam check
	if joinCooldown[player.UserId] and tick() - joinCooldown[player.UserId] < JOIN_COOLDOWN then
		sendPlayerMessage(player, "❌ Tunggu " .. JOIN_COOLDOWN .. " detik sebelum join lagi!")
		return
	end
	joinCooldown[player.UserId] = tick()

	-- Check duplicate
	if isPlayerInTDM(player) then
		sendPlayerMessage(player, "❌ Kamu sudah join TDM!")
		return
	end

	-- Check arena penuh/aktif
	if gameActive or #tdmPlayers >= REQUIRED_PLAYERS then
		spawn(function()
			createFullGUI(player)
		end)
		return
	end

	-- Tunggu character load
	if not player.Character then
		player.CharacterAdded:Wait()
	end

	local character = player.Character
	if not character:FindFirstChild("HumanoidRootPart") then
		character:WaitForChild("HumanoidRootPart", 10)
	end

	wait(0.5)

	-- Add to list
	table.insert(tdmPlayers, player)

	-- Get unique spawn dan teleport
	local spawnIndex = getUniqueSpawn()
	teleportPlayer(player, spawnIndex)

	-- Freeze dan invincible
	freezePlayer(player, true)
	setInvincibility(player, true)

	-- Show waiting GUI
	createWaitingGUI(player)

	-- Update waiting GUI untuk semua player
	for _, p in pairs(tdmPlayers) do
		if p and p.Parent then
			local playerGui = p:FindFirstChild("PlayerGui")
			if playerGui then
				local waitGUI = playerGui:FindFirstChild("TDM_WaitingGUI")
				if waitGUI then
					local textLabel = waitGUI:FindFirstChildOfClass("TextLabel")
					if textLabel then
						textLabel.Text = "Menunggu pemain... (" .. #tdmPlayers .. "/" .. REQUIRED_PLAYERS .. ")"
					end
				end
			end
		end
	end

	sendGlobalMessage("✅ " .. player.Name .. " bergabung! (" .. #tdmPlayers .. "/" .. REQUIRED_PLAYERS .. ")")

	-- Check kalau sudah cukup pemain
	if #tdmPlayers >= REQUIRED_PLAYERS then
		waitingForPlayers = false
		sendGlobalMessage("🎮 Game akan dimulai dalam 3 detik!")

		wait(3)

		-- Double check masih ada 6 pemain
		clearOldData()
		if #tdmPlayers >= REQUIRED_PLAYERS then
			startGame()
		else
			sendGlobalMessage("❌ Pemain kurang! Butuh " .. REQUIRED_PLAYERS .. " pemain.")
			resetTDM()
		end
	else
		waitingForPlayers = true
	end
end

local function leaveTDM(player)
	if not isPlayerInTDM(player) then
		sendPlayerMessage(player, "❌ Kamu tidak sedang dalam TDM!")
		return
	end

	-- Remove dari list
	for i, p in pairs(tdmPlayers) do
		if p == player then
			table.remove(tdmPlayers, i)
			break
		end
	end

	-- Remove GUI
	removeGUI(player, "TDM_WaitingGUI")
	removeGUI(player, "TDM_WinGUI")
	removeGUI(player, "TDM_TimerGUI")
	removeGUI(player, "TDM_TeamGUI")

	-- Unfreeze dan restore
	freezePlayer(player, false)
	setInvincibility(player, false)

	player.Team = nil

	-- Disconnect death listener
	if deathConnections[player.UserId] then
		deathConnections[player.UserId]:Disconnect()
		deathConnections[player.UserId] = nil
	end

	sendGlobalMessage("❌ " .. player.Name .. " keluar dari TDM")

	-- Kalau game active, check win condition
	if gameActive then
		checkWinCondition()
	else
		-- Kalau masih waiting, update waiting GUI
		if waitingForPlayers then
			for _, p in pairs(tdmPlayers) do
				if p and p.Parent then
					local playerGui = p:FindFirstChild("PlayerGui")
					if playerGui then
						local waitGUI = playerGui:FindFirstChild("TDM_WaitingGUI")
						if waitGUI then
							local textLabel = waitGUI:FindFirstChildOfClass("TextLabel")
							if textLabel then
								textLabel.Text = "Menunggu pemain... (" .. #tdmPlayers .. "/" .. REQUIRED_PLAYERS .. ")"
							end
						end
					end
				end
			end
		end
	end

	-- Respawn player
	spawn(function()
		wait(0.5)
		if player and player.Parent then
			pcall(function()
				player:LoadCharacter()
			end)
		end
	end)
end

-- ==================== COMMAND HANDLER ====================

-- Chat command handler
Players.PlayerAdded:Connect(function(player)
	player.Chatted:Connect(function(message)
		local lowerMessage = message:lower()

		if lowerMessage == "/tdm" then
			joinTDM(player)
		elseif lowerMessage == "/leave" or lowerMessage == "/quit" then
			leaveTDM(player)
		elseif lowerMessage == "/tdmstatus" then
			local status = "📊 STATUS TDM:\n"
			status = status .. "Game Active: " .. tostring(gameActive) .. "\n"
			status = status .. "Players: " .. #tdmPlayers .. "/" .. REQUIRED_PLAYERS .. "\n"
			status = status .. "Black Team: " .. #blackTeamPlayers .. "\n"
			status = status .. "White Team: " .. #whiteTeamPlayers
			sendPlayerMessage(player, status)
		elseif lowerMessage == "/tdmhelp" then
			sendPlayerMessage(player, "📖 COMMANDS:\n/tdm - Join TDM\n/leave - Leave TDM\n/tdmstatus - Check status\n/tdmhelp - Show help")
		end
	end)
end)

-- Handle player leaving game
Players.PlayerRemoving:Connect(function(player)
	if isPlayerInTDM(player) then
		leaveTDM(player)
	end

	-- Cleanup
	joinCooldown[player.UserId] = nil
	playerTools[player.UserId] = nil

	if deathConnections[player.UserId] then
		deathConnections[player.UserId]:Disconnect()
		deathConnections[player.UserId] = nil
	end
end)

-- ==================== INITIALIZATION ====================

print("[TDM] ✅ Team Deathmatch System Loaded!")
print("[TDM] Command: /tdm untuk join")
print("[TDM] Required Players: " .. REQUIRED_PLAYERS)
print("[TDM] Game Duration: " .. GAME_DURATION .. " seconds")

-- Verify spawn points exist
spawn(function()
	wait(2)
	local missingSpawns = {}
	for i = 1, 6 do
		if not TDM_FOLDER:FindFirstChild("tdm" .. i) then
			table.insert(missingSpawns, "tdm" .. i)
		end
	end

	if #missingSpawns > 0 then
		warn("[TDM] ⚠️ Missing spawn points: " .. table.concat(missingSpawns, ", "))
		warn("[TDM] ⚠️ Create these parts in workspace.TeamDM folder!")
	else
		print("[TDM] ✅ All spawn points verified!")
	end
end)

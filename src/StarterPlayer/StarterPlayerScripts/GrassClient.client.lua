-- 잔디를 만지고 아우라로 대결하세요! : 화면(UI) 스크립트
-- 위치: StarterPlayer > StarterPlayerScripts 안의 LocalScript

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("GrassRemotes")
local touchRemote = remotes:WaitForChild("TouchGrass") :: RemoteEvent
local replyRemote = remotes:WaitForChild("DuelReply") :: RemoteEvent
local tapRemote = remotes:WaitForChild("DuelTap") :: RemoteEvent
local notifyRemote = remotes:WaitForChild("Notify") :: RemoteEvent

local GREEN = Color3.fromRGB(85, 220, 70)
local RED = Color3.fromRGB(255, 70, 70)
local YELLOW = Color3.fromRGB(255, 215, 50)
local PURPLE = Color3.fromRGB(165, 95, 255)
local WHITE = Color3.new(1, 1, 1)

------------------------------------------------------------
-- 로블록스 시뮬레이터 스타일 UI 도구 (통통한 글씨 + 두꺼운 테두리)
------------------------------------------------------------
local screen = Instance.new("ScreenGui")
screen.Name = "GrassGui"
screen.ResetOnSpawn = false
screen.Parent = player:WaitForChild("PlayerGui")

local function addStroke(parent: Instance, thickness: number, border: boolean?)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = thickness
	stroke.Color = Color3.fromRGB(25, 25, 35)
	stroke.ApplyStrokeMode = if border then Enum.ApplyStrokeMode.Border else Enum.ApplyStrokeMode.Contextual
	stroke.Parent = parent
end

local function newLabel(text: string, size: UDim2, position: UDim2, color: Color3, parent: Instance): TextLabel
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Size = size
	label.Position = position
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.Text = text
	label.TextColor3 = color
	label.TextScaled = true
	label.Parent = parent
	addStroke(label, 3)
	return label
end

local function decorate(object: GuiObject, color: Color3)
	object.AnchorPoint = Vector2.new(0.5, 0.5)
	object.BackgroundColor3 = color
	object.BorderSizePixel = 0

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.25, 0)
	corner.Parent = object

	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(WHITE, Color3.fromRGB(185, 185, 185))
	gradient.Parent = object
	addStroke(object, 5, true)
end

local function newButton(text: string, size: UDim2, position: UDim2, color: Color3, parent: Instance): TextButton
	local button = Instance.new("TextButton")
	button.Size = size
	button.Position = position
	button.Text = ""
	button.AutoButtonColor = false
	button.Parent = parent
	decorate(button, color)
	newLabel(text, UDim2.fromScale(0.88, 0.65), UDim2.fromScale(0.5, 0.5), WHITE, button)

	local scale = Instance.new("UIScale")
	scale.Parent = button
	button.Activated:Connect(function()
		scale.Scale = 0.85
		TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end)
	return button
end

local function popIn(object: GuiObject)
	local scale = object:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = object
	scale.Scale = 0.2
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
end

local function shorten(value: number): string
	if value >= 1e9 then
		return string.format("%.1fB", value / 1e9)
	elseif value >= 1e6 then
		return string.format("%.1fM", value / 1e6)
	elseif value >= 1e3 then
		return string.format("%.1fK", value / 1e3)
	end
	return tostring(value)
end

local sound = Instance.new("Sound")
sound.SoundId = "rbxasset://sounds/electronicpingshort.wav"
sound.Volume = 0.4
sound.Parent = screen

local function ping(speed: number)
	sound.PlaybackSpeed = speed
	sound:Play()
end

------------------------------------------------------------
-- 기본 화면
------------------------------------------------------------
local auraPanel = Instance.new("Frame")
auraPanel.Size = UDim2.fromScale(0.24, 0.09)
auraPanel.Position = UDim2.fromScale(0.5, 0.08)
auraPanel.Parent = screen
decorate(auraPanel, PURPLE)
local auraLabel = newLabel("✨ 0 아우라", UDim2.fromScale(0.9, 0.75), UDim2.fromScale(0.5, 0.5), WHITE, auraPanel)

local touchButton = newButton("🌱 잔디 만지기 [F]", UDim2.fromScale(0.28, 0.13), UDim2.fromScale(0.5, 0.86), GREEN, screen)

local toast = newLabel("", UDim2.fromScale(0.6, 0.055), UDim2.fromScale(0.5, 0.2), YELLOW, screen)
toast.Visible = false

local bigText = newLabel("", UDim2.fromScale(0.8, 0.2), UDim2.fromScale(0.5, 0.42), WHITE, screen)
bigText.Visible = false

-- 대결 신청 창
local inviteFrame = Instance.new("Frame")
inviteFrame.Size = UDim2.fromScale(0.36, 0.3)
inviteFrame.Position = UDim2.fromScale(0.5, 0.48)
inviteFrame.Visible = false
inviteFrame.Parent = screen
decorate(inviteFrame, Color3.fromRGB(80, 165, 255))
local inviteLabel = newLabel("", UDim2.fromScale(0.9, 0.4), UDim2.fromScale(0.5, 0.3), WHITE, inviteFrame)
local acceptButton = newButton("덤벼!", UDim2.fromScale(0.4, 0.3), UDim2.fromScale(0.27, 0.75), GREEN, inviteFrame)
local declineButton = newButton("쫄았음", UDim2.fromScale(0.4, 0.3), UDim2.fromScale(0.73, 0.75), RED, inviteFrame)

-- 대결 화면
local mashButton = newButton("연타!!! [F]", UDim2.fromScale(0.36, 0.2), UDim2.fromScale(0.5, 0.8), RED, screen)
mashButton.Visible = false
local scoreLabel = newLabel("", UDim2.fromScale(0.5, 0.08), UDim2.fromScale(0.5, 0.63), YELLOW, screen)
scoreLabel.Visible = false

------------------------------------------------------------
-- 화면 효과
------------------------------------------------------------
local toastId = 0
local function showToast(text: string)
	toastId += 1
	local id = toastId
	toast.Text = text
	toast.Visible = true
	task.delay(2.5, function()
		if id == toastId then
			toast.Visible = false
		end
	end)
end

local bigId = 0
local function showBig(text: string, color: Color3, seconds: number)
	bigId += 1
	local id = bigId
	bigText.Text = text
	bigText.TextColor3 = color
	bigText.Visible = true
	popIn(bigText)
	task.delay(seconds, function()
		if id == bigId then
			bigText.Visible = false
		end
	end)
end

local function showGain(amount: number)
	local x, y = 0.5 + (math.random() - 0.5) * 0.4, 0.68 - math.random() * 0.15
	local label = newLabel(`+{amount} 아우라`, UDim2.fromScale(0.16, 0.06), UDim2.fromScale(x, y), GREEN, screen)
	label.Rotation = math.random(-15, 15)
	popIn(label)
	local tween = TweenService:Create(label, TweenInfo.new(0.9), { Position = UDim2.fromScale(x, y - 0.18) })
	tween.Completed:Once(function()
		label:Destroy()
	end)
	tween:Play()
	ping(0.9 + math.random() * 0.4)
end

local function shakeCamera()
	task.spawn(function()
		for power = 12, 1, -1 do
			local camera = Workspace.CurrentCamera
			if camera then
				local amount = power * 0.05
				camera.CFrame *= CFrame.new((math.random() - 0.5) * amount, (math.random() - 0.5) * amount, 0)
			end
			task.wait()
		end
	end)
end

-- 대결에서 지면 빙글빙글 날아갑니다.
local function flyAway()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid) then
		return
	end
	local limit = os.clock() + 1
	while root.Anchored and os.clock() < limit do
		task.wait()
	end
	humanoid.PlatformStand = true
	root.AssemblyLinearVelocity = -root.CFrame.LookVector * 70 + Vector3.new(0, 90, 0)
	root.AssemblyAngularVelocity = Vector3.new(15, 10, 15)
	task.delay(3.5, function()
		humanoid.PlatformStand = false
	end)
end

------------------------------------------------------------
-- 입력
------------------------------------------------------------
local mashing = false

local function touchGrass()
	if touchButton.Visible then
		touchRemote:FireServer()
	end
end

local function mash()
	if mashing then
		tapRemote:FireServer()
		ping(1.6)
	end
end

touchButton.Activated:Connect(touchGrass)
mashButton.Activated:Connect(mash)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or input.KeyCode ~= Enum.KeyCode.F then
		return
	end
	if mashing then
		mash()
	else
		touchGrass()
	end
end)

local inviteId = 0
local function reply(accepted: boolean)
	inviteId += 1
	inviteFrame.Visible = false
	replyRemote:FireServer(accepted)
end
acceptButton.Activated:Connect(function()
	reply(true)
end)
declineButton.Activated:Connect(function()
	reply(false)
end)

------------------------------------------------------------
-- 서버에서 온 소식 처리
------------------------------------------------------------
local function endDuel()
	mashing = false
	mashButton.Visible = false
	scoreLabel.Visible = false
	touchButton.Visible = true
end

local handlers: { [string]: (...any) -> () } = {
	Toast = showToast,
	Gain = showGain,
	Invite = function(name, seconds)
		inviteId += 1
		local id = inviteId
		inviteLabel.Text = `⚔️ {name}\n아우라 대결 신청!`
		inviteFrame.Visible = true
		popIn(inviteFrame)
		task.delay(seconds, function()
			if id == inviteId then
				inviteFrame.Visible = false
			end
		end)
	end,
	DuelReady = function(name, aura)
		inviteFrame.Visible = false
		touchButton.Visible = false
		showBig(`VS {name}\n✨ {shorten(aura)}`, YELLOW, 3)
	end,
	DuelStart = function()
		mashing = true
		mashButton.Visible = true
		scoreLabel.Text = "나 0 : 0 상대"
		scoreLabel.Visible = true
		showBig("연타해!!!", RED, 1)
	end,
	DuelScore = function(mine, theirs)
		scoreLabel.Text = `나 {mine} : {theirs} 상대`
	end,
	Win = function(amount)
		endDuel()
		showBig(`아우라 +{shorten(amount)}\n개쩐다`, GREEN, 3)
		ping(2)
	end,
	Lose = function(amount)
		endDuel()
		showBig("-10,000 아우라", RED, 3)
		showToast(`(진짜로는 {shorten(amount)} 잃음)`)
		ping(0.4)
		shakeCamera()
		flyAway()
	end,
}

notifyRemote.OnClientEvent:Connect(function(kind, ...)
	local handler = handlers[kind]
	if handler then
		handler(...)
	end
end)

-- 아우라 숫자 표시
local auraStat = player:WaitForChild("leaderstats"):WaitForChild("아우라") :: IntValue
local function updateAura()
	auraLabel.Text = `✨ {shorten(auraStat.Value)} 아우라`
end
auraStat.Changed:Connect(updateAura)
updateAura()

-- 내 캐릭터에 뜨는 대결 버튼은 나에게만 숨깁니다.
local function hideOwnPrompt(character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	local prompt = root and root:WaitForChild("DuelPrompt", 10)
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Enabled = false
	end
end
player.CharacterAdded:Connect(hideOwnPrompt)
if player.Character then
	hideOwnPrompt(player.Character)
end

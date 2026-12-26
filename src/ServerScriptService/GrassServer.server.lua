-- 잔디를 만지고 아우라로 대결하세요! : 서버 스크립트
-- 위치: ServerScriptService 안의 Script
-- 맵, 아우라 점수, 대결 판정을 모두 여기서 처리합니다.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

------------------------------------------------------------
-- 설정 (숫자를 바꾸면 밸런스가 바뀝니다)
------------------------------------------------------------
local ZONES = {
	{ name = "동네 잔디", gain = 1, need = 0, x = 0, color = Color3.fromRGB(90, 220, 80) },
	{ name = "학교 운동장 잔디", gain = 10, need = 500, x = -90, color = Color3.fromRGB(40, 190, 120) },
	{ name = "들어가지 마시오", gain = 100, need = 10000, x = 90, color = Color3.fromRGB(190, 230, 40) },
}
local ZONE_Z = -70
local ZONE_SIZE = 60

local TITLES = {
	{ need = 0, name = "방구석 폐인", color = Color3.fromRGB(190, 190, 190), particles = 0 },
	{ need = 100, name = "산책러", color = Color3.fromRGB(110, 230, 100), particles = 6 },
	{ need = 2000, name = "잔디 장인", color = Color3.fromRGB(70, 190, 255), particles = 18 },
	{ need = 50000, name = "잔디 그 자체", color = Color3.fromRGB(255, 200, 40), particles = 45 },
}

local TOUCH_COOLDOWN = 0.15 -- 잔디 만지기 최소 간격(초)
local INVITE_TIME = 10 -- 대결 신청 유효 시간(초)
local DUEL_TIME = 5 -- 연타 시간(초)
local MAX_TAPS_PER_SECOND = 15 -- 오토클리커 방지
local AUTOSAVE_TIME = 120 -- 자동 저장 간격(초)
local LOSE_RATE = 0.1 -- 지면 잃는 비율 (0.1 = 10%)

------------------------------------------------------------
-- 통신
------------------------------------------------------------
local remotes = Instance.new("Folder")
remotes.Name = "GrassRemotes"

local function newRemote(name: string): RemoteEvent
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = remotes
	return remote
end

local touchRemote = newRemote("TouchGrass")
local replyRemote = newRemote("DuelReply")
local tapRemote = newRemote("DuelTap")
local notifyRemote = newRemote("Notify") -- 서버 -> 클라이언트
remotes.Parent = ReplicatedStorage

------------------------------------------------------------
-- 맵 만들기
------------------------------------------------------------
local function newPart(size: Vector3, position: Vector3, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.Size = size
	part.Position = position
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function newSign(part: BasePart, text: string, color: Color3)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(26, 9)
	gui.StudsOffset = Vector3.new(0, 14, 0)
	gui.MaxDistance = 300
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.Text = text
	label.TextColor3 = color
	label.TextScaled = true
	label.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Parent = label
end

local function buildMap()
	local map = Instance.new("Folder")
	map.Name = "GrassMap"
	map.Parent = Workspace

	-- 템플릿에 Baseplate가 있으면 그대로 쓰고, 없으면 새로 만듭니다.
	local base = Workspace:FindFirstChild("Baseplate")
	if not (base and base:IsA("BasePart")) then
		base = newPart(Vector3.new(512, 16, 512), Vector3.new(0, -8, 0), Color3.new(1, 1, 1), map)
	end
	(base :: BasePart).Color = Color3.fromRGB(245, 205, 130)

	if not Workspace:FindFirstChildWhichIsA("SpawnLocation", true) then
		local spawnPad = Instance.new("SpawnLocation")
		spawnPad.Anchored = true
		spawnPad.Size = Vector3.new(12, 1, 12)
		spawnPad.Position = Vector3.new(0, 0.5, 0)
		spawnPad.Parent = map
	end

	local random = Random.new(7)
	for _, zone in ZONES do
		local center = Vector3.new(zone.x, 0.25, ZONE_Z)
		local floor = newPart(Vector3.new(ZONE_SIZE, 0.5, ZONE_SIZE), center, zone.color, map)
		floor.Material = Enum.Material.Grass

		local text = `{zone.name}\n+{zone.gain} 아우라`
		if zone.need > 0 then
			text ..= `\n🔒 최고 아우라 {zone.need}`
		end
		newSign(floor, text, zone.color)

		for _ = 1, 130 do
			local height = random:NextNumber(1, 2.6)
			local half = ZONE_SIZE / 2 - 1
			local offset = Vector3.new(random:NextNumber(-half, half), height / 2, random:NextNumber(-half, half))
			local blade = newPart(
				Vector3.new(0.35, height, 0.35),
				center + offset,
				zone.color:Lerp(Color3.new(0, 0.3, 0), random:NextNumber(0, 0.5)),
				map
			)
			blade.CanCollide = false
			blade.CanTouch = false
			blade.CanQuery = false
			blade.CastShadow = false
			blade.Orientation = Vector3.new(random:NextNumber(-15, 15), random:NextNumber(0, 360), random:NextNumber(-15, 15))
		end
	end
	return map
end

local map = buildMap()

------------------------------------------------------------
-- 플레이어 데이터
------------------------------------------------------------
type Data = {
	aura: number,
	best: number,
	lastTouch: number,
	auraStat: IntValue,
	winStat: IntValue,
	canSave: boolean,
}
type Duel = { taps: { [Player]: number }, active: boolean }

local dataOf: { [Player]: Data } = {}
local duelOf: { [Player]: Duel } = {}
local inviteTo: { [Player]: { from: Player, expires: number } } = {}

------------------------------------------------------------
-- 저장
------------------------------------------------------------
-- 아직 게시하지 않은 맵에서는 저장소를 열 수 없어서 저장 없이 진행합니다.
local storeOk, store = pcall(function()
	return DataStoreService:GetDataStore("GrassAura_v1")
end)
if not storeOk then
	warn("저장 기능을 쓸 수 없어요 (게시 후 사용 가능):", store)
end

local function loadSave(player: Player): (boolean, any)
	if not storeOk then
		return false, nil
	end
	for attempt = 1, 3 do
		local ok, result = pcall(function()
			return store:GetAsync(`player_{player.UserId}`)
		end)
		if ok then
			return true, result
		end
		warn("불러오기 실패:", result)
		if attempt < 3 then
			task.wait(1)
		end
	end
	return false, nil
end

local function saveData(player: Player, data: Data)
	-- 불러오기에 실패한 사람은 저장하지 않습니다. 기존 기록을 0으로 덮어쓰지 않기 위해서예요.
	if not data.canSave then
		return
	end
	local ok, message = pcall(function()
		store:SetAsync(`player_{player.UserId}`, {
			aura = data.aura,
			best = data.best,
			wins = data.winStat.Value,
		})
	end)
	if not ok then
		warn("저장 실패:", message)
	end
end

local function getTitle(aura: number)
	local result = TITLES[1]
	for _, title in TITLES do
		if aura >= title.need then
			result = title
		end
	end
	return result
end

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- 머리 위 칭호와 몸 주변 이펙트를 아우라에 맞춥니다.
local function updateLook(player: Player)
	local data = dataOf[player]
	local root = getRoot(player)
	if not data or not root then
		return
	end
	local title = getTitle(data.aura)

	local emitter = root:FindFirstChild("AuraEffect")
	if emitter and emitter:IsA("ParticleEmitter") then
		emitter.Rate = title.particles
		emitter.Color = ColorSequence.new(title.color)
	end

	local gui = root:FindFirstChild("TitleGui")
	local label = gui and gui:FindFirstChildOfClass("TextLabel")
	if label then
		label.Text = `[{title.name}]`
		label.TextColor3 = title.color
	end
end

local function setAura(player: Player, data: Data, value: number)
	data.aura = math.max(0, math.floor(value))
	data.best = math.max(data.best, data.aura)
	data.auraStat.Value = data.aura
	updateLook(player)
end

local function setupCharacter(player: Player, character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not root then
		return
	end

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "AuraEffect"
	emitter.Rate = 0
	emitter.Lifetime = NumberRange.new(0.8, 1.4)
	emitter.Speed = NumberRange.new(3, 6)
	emitter.SpreadAngle = Vector2.new(40, 40)
	emitter.LightEmission = 0.8
	emitter.Size = NumberSequence.new(1.2, 0)
	emitter.Parent = root

	local gui = Instance.new("BillboardGui")
	gui.Name = "TitleGui"
	gui.Size = UDim2.fromScale(7, 1.4)
	gui.StudsOffset = Vector3.new(0, 4.2, 0)
	gui.MaxDistance = 100
	gui.Parent = root

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Parent = label

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DuelPrompt"
	prompt.ObjectText = player.DisplayName
	prompt.ActionText = "아우라 대결!"
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = root

	prompt.Triggered:Connect(function(challenger)
		if challenger == player or duelOf[challenger] or duelOf[player] then
			return
		end
		local old = inviteTo[player]
		if old and old.expires > os.clock() then
			notifyRemote:FireClient(challenger, "Toast", "이미 다른 신청을 받고 있어요")
			return
		end
		inviteTo[player] = { from = challenger, expires = os.clock() + INVITE_TIME }
		notifyRemote:FireClient(player, "Invite", challenger.DisplayName, INVITE_TIME)
		notifyRemote:FireClient(challenger, "Toast", `{player.DisplayName}에게 대결을 신청했어요!`)
	end)

	updateLook(player)
end

local joined: { [Player]: boolean } = {}

local function onPlayerAdded(player: Player)
	if joined[player] then
		return
	end
	joined[player] = true

	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"

	local auraStat = Instance.new("IntValue")
	auraStat.Name = "아우라"
	auraStat.Parent = stats

	local winStat = Instance.new("IntValue")
	winStat.Name = "승리"
	winStat.Parent = stats

	stats.Parent = player
	player.CharacterAdded:Connect(function(character)
		setupCharacter(player, character)
	end)
	if player.Character then
		task.spawn(setupCharacter, player, player.Character)
	end

	local loaded, save = loadSave(player)
	if not joined[player] then
		return -- 불러오는 동안 나간 경우
	end
	local data: Data = {
		aura = 0,
		best = 0,
		lastTouch = 0,
		auraStat = auraStat,
		winStat = winStat,
		canSave = loaded,
	}
	if type(save) == "table" then
		data.best = save.best or 0
		winStat.Value = save.wins or 0
	end
	dataOf[player] = data
	setAura(player, data, if type(save) == "table" then save.aura or 0 else 0)
	if not loaded then
		notifyRemote:FireClient(player, "Toast", "⚠️ 저장을 불러오지 못했어요. 이번 기록은 저장되지 않아요")
	end
end

------------------------------------------------------------
-- 잔디 만지기
------------------------------------------------------------
local function findZone(position: Vector3)
	for _, zone in ZONES do
		local half = ZONE_SIZE / 2
		if math.abs(position.X - zone.x) <= half and math.abs(position.Z - ZONE_Z) <= half and position.Y < 20 then
			return zone
		end
	end
	return nil
end

touchRemote.OnServerEvent:Connect(function(player)
	local data = dataOf[player]
	local root = getRoot(player)
	if not data or not root or duelOf[player] then
		return
	end
	local now = os.clock()
	if now - data.lastTouch < TOUCH_COOLDOWN then
		return
	end
	data.lastTouch = now

	local zone = findZone(root.Position)
	if not zone then
		notifyRemote:FireClient(player, "Toast", "여긴 잔디가 없어요! 잔디 위로 가세요 🌱")
	elseif data.best < zone.need then
		notifyRemote:FireClient(player, "Toast", `🔒 최고 아우라 {zone.need}부터 만질 수 있어요`)
	else
		setAura(player, data, data.aura + zone.gain)
		notifyRemote:FireClient(player, "Gain", zone.gain)
	end
end)

------------------------------------------------------------
-- 대결
------------------------------------------------------------
-- 아우라가 10배 많으면 연타 10번만큼 유리합니다. 그래서 역전이 가능해요.
local function getPower(aura: number, taps: number): number
	return math.log10(aura + 10) * 10 + taps
end

local usedSlots: { [number]: boolean } = {}

local function placeInArena(player: Player, position: Vector3, lookAt: Vector3)
	local root = getRoot(player)
	if root and player.Character then
		player.Character:PivotTo(CFrame.lookAt(position, lookAt))
		root.AssemblyLinearVelocity = Vector3.zero
		root.Anchored = true
	end
end

local function runDuel(a: Player, b: Player)
	local dataA, dataB = dataOf[a], dataOf[b]
	if not dataA or not dataB then
		return
	end
	local duel: Duel = { taps = { [a] = 0, [b] = 0 }, active = false }
	duelOf[a], duelOf[b] = duel, duel

	local slot = 1
	while usedSlots[slot] do
		slot += 1
	end
	usedSlots[slot] = true

	local center = Vector3.new((slot - 1) * 60, 150, 60)
	local arena = newPart(Vector3.new(40, 2, 24), center, Color3.fromRGB(150, 80, 255), map)
	arena.Material = Enum.Material.Neon

	local posA, posB = center + Vector3.new(-7, 4.5, 0), center + Vector3.new(7, 4.5, 0)
	placeInArena(a, posA, posB)
	placeInArena(b, posB, posA)

	notifyRemote:FireClient(a, "DuelReady", b.DisplayName, dataB.aura)
	notifyRemote:FireClient(b, "DuelReady", a.DisplayName, dataA.aura)
	task.wait(3)

	duel.active = true
	notifyRemote:FireClient(a, "DuelStart", DUEL_TIME)
	notifyRemote:FireClient(b, "DuelStart", DUEL_TIME)

	-- 도중에 나가거나 리셋하면 바로 패배입니다.
	local finish = os.clock() + DUEL_TIME
	while os.clock() < finish and getRoot(a) and getRoot(b) do
		task.wait(0.1)
		notifyRemote:FireClient(a, "DuelScore", duel.taps[a], duel.taps[b])
		notifyRemote:FireClient(b, "DuelScore", duel.taps[b], duel.taps[a])
	end
	duel.active = false

	local maxTaps = DUEL_TIME * MAX_TAPS_PER_SECOND
	local powerA = getPower(dataA.aura, math.min(duel.taps[a], maxTaps))
	local powerB = getPower(dataB.aura, math.min(duel.taps[b], maxTaps))
	local aHere, bHere = getRoot(a) ~= nil, getRoot(b) ~= nil

	local aWins
	if aHere ~= bHere then
		aWins = aHere
	elseif powerA == powerB then
		aWins = math.random() < 0.5
	else
		aWins = powerA > powerB
	end

	local winner, loser = if aWins then a else b, if aWins then b else a
	local winData, loseData = if aWins then dataA else dataB, if aWins then dataB else dataA

	local lost = math.min(loseData.aura, math.max(1, math.floor(loseData.aura * LOSE_RATE)))
	setAura(loser, loseData, loseData.aura - lost)
	setAura(winner, winData, winData.aura + lost)
	winData.winStat.Value += 1
	-- 대결 도중 나간 사람은 이미 저장됐으므로, 깎인 점수로 다시 저장합니다.
	for player, data in { [a] = dataA, [b] = dataB } do
		if not joined[player] then
			task.spawn(saveData, player, data)
		end
	end

	for _, player in { a, b } do
		local root = getRoot(player)
		if root then
			root.Anchored = false
		end
	end
	notifyRemote:FireClient(winner, "Win", lost)
	notifyRemote:FireClient(loser, "Lose", lost)
	notifyRemote:FireAllClients("Toast", `⚔️ {winner.DisplayName} 승리! {loser.DisplayName}의 아우라 -{lost}`)

	task.wait(3.5)
	for index, player in { a, b } do
		if getRoot(player) and player.Character then
			player.Character:PivotTo(CFrame.new(index * 6 - 9, 5, 12))
			local root = getRoot(player)
			if root then
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
			end
		end
		duelOf[player] = nil
	end
	arena:Destroy()
	usedSlots[slot] = nil
end

replyRemote.OnServerEvent:Connect(function(player, accepted)
	local invite = inviteTo[player]
	inviteTo[player] = nil
	if not invite or invite.expires < os.clock() then
		return
	end
	local challenger = invite.from
	if not dataOf[challenger] then
		return
	end
	if accepted ~= true then
		notifyRemote:FireClient(challenger, "Toast", `{player.DisplayName}이(가) 쫄았어요 🐔`)
		return
	end
	if duelOf[player] or duelOf[challenger] or not getRoot(player) or not getRoot(challenger) then
		notifyRemote:FireClient(player, "Toast", "지금은 대결할 수 없어요")
		return
	end
	runDuel(challenger, player)
end)

tapRemote.OnServerEvent:Connect(function(player)
	local duel = duelOf[player]
	if duel and duel.active then
		duel.taps[player] += 1
	end
end)

------------------------------------------------------------
-- 입장 / 퇴장
------------------------------------------------------------
Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

Players.PlayerRemoving:Connect(function(player)
	local data = dataOf[player]
	joined[player] = nil
	dataOf[player] = nil
	inviteTo[player] = nil
	if data then
		saveData(player, data)
	end
	-- 대결 중이면 runDuel이 패배 처리 후 duelOf를 정리합니다.
end)

task.spawn(function()
	while true do
		task.wait(AUTOSAVE_TIME)
		for player, data in table.clone(dataOf) do
			task.spawn(saveData, player, data)
		end
	end
end)

-- 서버가 꺼질 때 남아 있는 사람을 모두 저장하고 기다립니다.
game:BindToClose(function()
	local left = 0
	for player, data in table.clone(dataOf) do
		left += 1
		task.spawn(function()
			saveData(player, data)
			left -= 1
		end)
	end
	while left > 0 do
		task.wait()
	end
end)

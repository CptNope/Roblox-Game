--!strict
-- EVERMALL server: lobby, round loop, puzzles and player handling.
--
-- A round is one "dream": the mall is generated, players are dropped in the
-- atrium, and they need three loyalty stamps to open the exit before closing
-- time while the Night Manager walks the floor.
--   Stamp 1  Pleasant Goods: put the three riddle items in the cart, check out
--   Stamp 2  Security: read four sale tags in the directory's order, enter the code
--   Stamp 3  Maintenance: find three fuses and fit them to the main breaker

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Layout = require(Shared:WaitForChild("Layout"))
local Analytics = require(script.Parent:WaitForChild("Analytics"))
local Data = require(script.Parent:WaitForChild("Data"))
local Lobby = require(script.Parent:WaitForChild("Lobby"))
local Mall = require(script.Parent:WaitForChild("Mall"))
local Manager = require(script.Parent:WaitForChild("Manager"))

-- Build the lobby before anything can yield, so the first player has a spawn.
local lobby = Lobby.build()

-- Shared state replicates to every client through attributes on this object.
local state = Instance.new("Configuration")
state.Name = "GameState"
state:SetAttribute("Phase", "Intermission")
state:SetAttribute("EndsAt", 0)
state.Parent = ReplicatedStorage

local net = Instance.new("RemoteEvent")
net.Name = "Net"
net.Parent = ReplicatedStorage

Data.init()

-- One player's game on an arcade cabinet.
type ArcadeGame = { cabinet: Mall.Cabinet, game: Config.ArcadeGame, hits: number, started: number, lastHit: number }
type Round = {
	mall: Mall.Built,
	managers: { Manager.Handle },
	stamps: { boolean },
	cart: { [string]: boolean },
	needed: { string },
	fuses: number,
	unlocked: boolean,
	exitOpen: boolean,
	endsAt: number,
	startedAt: number,
	modifier: string,
	rewardScale: number,
	assistant: Player?, -- the player working this dream as Assistant Night Manager, if any
	assistantBody: Model?, -- the character they started the shift in
	shiftStart: number,
	drainScale: number,
	shiftScale: number,
	depth: number,
	entered: { [Player]: boolean },
	sleeperUsed: { [Player]: boolean },
	deeds: { [Player]: number }, -- jobs each shopper has done themselves (see Config.AWARD)
	formsUsed: { [Player]: number }, -- times Lost & Found has let this shopper out by themselves
	releaseAt: { [Player]: number }, -- server time a lost shopper's form comes through
	immuneUntil: { [Player]: number },
	hiding: { [Player]: Mall.Booth },
	carrying: { [Player]: Mall.LostItem },
	wanted: string,
	objectives: { string },
	phonesAnswered: number,
	photos: { [Mall.Booth]: boolean }, -- lit photo booths that have taken their picture
	photoCount: number,
	ringing: Mall.Station?,
	ringEnds: number,
	nextRing: number,
	punched: { [Mall.Station]: boolean },
	punchEnds: number,
	returned: number,
	arcadeTokens: { [Player]: number },
	arcadeGames: { [Player]: ArcadeGame },
	arcadeWon: number,
	nextFlood: number,
	floodEnds: number,
	outageAt: number, -- the Back Rooms: when the lights next cut out (math.huge in any other dream)
	outageEnds: number, -- and when they come back, 0 while they are on
	puddles: { BasePart },
	mannequinRest: { [Mall.Mannequin]: number },
	cameraRest: { [Mall.Camera]: number }, -- server time a camera wakes up again
	cameraSeen: { [Mall.Camera]: { [Player]: number } }, -- seconds each shopper has been in its light
	bonusDone: boolean,
	codeCooldown: { [Player]: number },
	nextShift: number,
	nextAnnouncement: number,
	emptySince: number?,
	anyEscaped: boolean,
	over: boolean,
}

local rng = Random.new()
local round: Round? = nil
local status: { [Player]: string } = {} -- "Lobby" | "Active" | "Lost" | "Escaped"
local lastAction: { [Player]: number } = {}
local dreamsRun = 0
local coffeeUntil: { [Player]: number } = {} -- when each player's coffee wears off (server time)
local wet: { [Player]: boolean } = {} -- players standing in a flood puddle
local sprintHeld: { [Player]: boolean } = {} -- players holding the run key
local stamina: { [Player]: number } = {} -- 0 to 1; missing means full
local winded: { [Player]: boolean } = {} -- ran the bar empty and has not got enough back yet
local ranAt: { [Player]: number } = {} -- when each player last ran (server time)
local depth = 0 -- how far down this server's next dream is (see Config.DEPTH)
local function nextDepth(): number
	return if Config.FORCE_DEPTH >= 0 then math.min(Config.FORCE_DEPTH, Config.DEPTH.max) else depth
end
state:SetAttribute("Depth", nextDepth())

local TIPS = {
	"Tip: press F for your flashlight. It helps you see, and it helps the Night Manager see you.",
	"Tip: the loyalty card on the right lists the three stamps you need before the exit opens.",
	"Tip: photo booths are hiding places. If a teammate is caught, claim them at the Lost & Found desk.",
}

-- Private servers: the owner is the host, and picks tonight's special.
local hostSpecial = "" -- a modifier id, or "" for the usual draw
local function isHost(player: Player): boolean
	if not Config.HOST.enabled then
		return false
	end
	local owner = game.PrivateServerOwnerId
	if game.PrivateServerId ~= "" and owner ~= 0 then
		return player.UserId == owner
	end
	return Config.HOST.studio and state:GetAttribute("Studio") == true
end

local function pickModifier(): Config.Modifier
	local list = Config.Modifiers
	if Config.FORCE_MODIFIER ~= "" then
		for _, m in list do
			if m.id == Config.FORCE_MODIFIER then
				return m
			end
		end
	end
	if hostSpecial ~= "" then
		local hostHere = false
		for _, p in Players:GetPlayers() do
			hostHere = hostHere or isHost(p)
		end
		for _, m in list do
			if hostHere and m.id == hostSpecial then
				return m
			end
		end
	end
	if dreamsRun == 0 then
		return list[1]
	end
	local total = 0
	for _, m in list do
		total += m.weight
	end
	-- This week's featured special comes up more often.
	local featured = if Config.WEEKLY.enabled then Config.weekly().special else ""
	local function weightOf(m: Config.Modifier): number
		if m.id == "backrooms" and not Config.BACKROOMS.enabled then
			return 0
		end
		return if m.id == featured then math.max(m.weight, Config.WEEKLY.weight) else m.weight
	end
	total = 0
	for _, m in list do
		total += weightOf(m)
	end
	local roll = rng:NextNumber(0, total)
	for _, m in list do
		roll -= weightOf(m)
		if roll <= 0 then
			return m
		end
	end
	return list[1]
end

-------------------------------------------------------------------------------
-- Small helpers
-------------------------------------------------------------------------------
local function toast(player: Player?, text: string, tone: string?)
	if player then
		net:FireClient(player, "Toast", text, tone)
	else
		net:FireAllClients("Toast", text, tone)
	end
end

local function setStatus(player: Player, value: string)
	status[player] = value
	player:SetAttribute("Status", value)
	if value == "Lobby" then
		player:SetAttribute("WithFriends", nil) -- the friends bonus lasts one dream
	end
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- Jump scares (Chloe's idea). The nearest teammate in the dream who has not
-- switched scares off, and was not scared a moment ago, gets a face on their
-- screen. If there is nobody like that, nothing is spent.
local lastScare: { [Player]: number } = {}
local scaredAt: { [Player]: number } = {}
local function sendScare(player: Player)
	local settings = Config.SCARE
	if not settings.enabled or status[player] ~= "Active" then
		return
	end
	local profile = Data.get(player)
	if not profile or profile.scares < 1 then
		toast(player, "No jump scares left. They are in the shop.", "bad")
		return
	end
	local now = os.clock()
	local sentAt = lastScare[player]
	if sentAt and now - sentAt < settings.cooldown then
		toast(player, string.format("Your next scare is ready in %d s.", math.ceil(settings.cooldown - (now - sentAt))))
		return
	end
	local from = rootOf(player)
	local target: Player? = nil
	local nearest = math.huge
	for _, other in Players:GetPlayers() do
		local last = scaredAt[other]
		if other ~= player and status[other] == "Active" and Data.acceptsScares(other) and not (last and now - last < settings.immunity) then
			local root = rootOf(other)
			local distance = if from and root then (root.Position - from.Position).Magnitude else 0
			if distance < nearest then
				target, nearest = other, distance
			end
		end
	end
	if not target then
		toast(player, "Nobody in this dream can be scared right now. Nothing was spent.")
		return
	end
	if not Data.spendScare(player) then
		return
	end
	lastScare[player] = now
	scaredAt[target] = now
	net:FireClient(target, "Scare", player.DisplayName)
	toast(player, "You scared " .. target.DisplayName .. ".", "good")
end

-- The dream map is a sheet of paper the player holds up while reading it
-- (Chloe's idea), so teammates can see who has their nose in the map.
local function holdMap(player: Player, open: boolean)
	local character = player.Character
	if not character then
		return
	end
	local old = character:FindFirstChild("HeldMap")
	if old then
		old:Destroy()
	end
	local root = rootOf(player)
	if not open or not root then
		return
	end
	local sheet = Instance.new("Part")
	sheet.Name = "HeldMap"
	sheet.Size = Vector3.new(2.4, 0.05, 1.7)
	sheet.Color = Color3.fromRGB(236, 226, 200)
	sheet.Material = Enum.Material.SmoothPlastic
	sheet.CanCollide = false
	sheet.CanQuery = false
	sheet.CanTouch = false
	sheet.Massless = true
	sheet.CastShadow = false
	sheet.CFrame = root.CFrame * CFrame.new(0, 0.4, -1.5) * CFrame.Angles(math.rad(55), 0, 0)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = sheet
	weld.Parent = sheet
	sheet.Parent = character
end

local function flashlightOf(player: Player): SpotLight?
	local character = player.Character
	local light = if character then character:FindFirstChild("Flashlight", true) else nil
	if light and light:IsA("SpotLight") then
		return light
	end
	return nil
end

local function setFlash(player: Player, on: boolean)
	local light = flashlightOf(player)
	if light then
		light.Enabled = on
	end
	player:SetAttribute("FlashOn", on)
end

local function teleport(player: Player, pos: Vector3, spread: number)
	local character = player.Character
	if not character then
		return
	end
	local offset = Vector3.new(rng:NextNumber(-spread, spread), 3.5, rng:NextNumber(-spread, spread))
	local dest = pos + offset
	task.spawn(function()
		pcall(function()
			player:RequestStreamAroundAsync(dest, 3)
		end)
		if player.Character == character and character.Parent then
			local root = rootOf(player)
			if root then
				root.Anchored = false
				root.AssemblyLinearVelocity = Vector3.zero
			end
			character:PivotTo(CFrame.new(dest))
		end
	end)
end

local function leaveBooth(player: Player)
	local r = round
	player:SetAttribute("Hidden", false)
	local root = rootOf(player)
	if root then
		root.Anchored = false
	end
	if r then
		local booth = r.hiding[player]
		if booth then
			booth.occupant = nil
			booth.prompt.ActionText = "Hide"
			r.hiding[player] = nil
		end
	end
end

-- Whatever the player is carrying goes back to where it was found.
local function dropItem(player: Player)
	local r = round
	player:SetAttribute("Carrying", "")
	if r then
		local item = r.carrying[player]
		if item then
			r.carrying[player] = nil
			item.part.Transparency = 0
			item.prompt.Enabled = true
		end
	end
end

-- Coffee from the vending machine: walk faster until it wears off.
local function setWalkSpeed(player: Player, speed: number)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid then
		humanoid.WalkSpeed = speed
	end
end
-- A player's walk speed is the normal one, raised by coffee and cut by wet floor.
local function running(player: Player): boolean
	return sprintHeld[player] == true and not winded[player] and (stamina[player] or 1) > 0 and status[player] == "Active"
end
local function refreshSpeed(player: Player)
	if status[player] == "Manager" then
		-- The Assistant Night Manager: held still while the shoppers get a head start, then a steady walk.
		local r = round
		local waiting = r ~= nil and os.clock() - r.shiftStart < Config.NIGHTSHIFT.headStart
		setWalkSpeed(player, if waiting then 0 else Config.NIGHTSHIFT.speed)
		return
	end
	local speed = if coffeeUntil[player] then Config.COFFEE_SPEED elseif running(player) then Config.SPRINT.speed else Config.WALK_SPEED
	if wet[player] then
		speed *= Config.FLOOD.slow
	end
	setWalkSpeed(player, speed)
end
local function setWet(player: Player, on: boolean)
	if (wet[player] == true) ~= on then
		wet[player] = if on then true else nil
		player:SetAttribute("Wet", on)
		refreshSpeed(player)
	end
end
local function endCoffee(player: Player, tell: boolean)
	if coffeeUntil[player] then
		coffeeUntil[player] = nil
		player:SetAttribute("CoffeeEndsAt", 0)
		refreshSpeed(player)
		if tell then
			toast(player, "The coffee has worn off.")
		end
	end
end

-- Progress a daily task and tell the player if that finished it.
local function progressTask(player: Player, id: string)
	local message = Data.task(player, id, 1)
	if message then
		toast(player, message, "good")
	end
end

local function canTarget(player: Player): boolean
	local r = round
	if not r or status[player] ~= "Active" then
		return false
	end
	return (r.immuneUntil[player] or 0) < os.clock()
end

-------------------------------------------------------------------------------
-- Calling out: an OVER HERE marker teammates see through walls. He hears it too.
-------------------------------------------------------------------------------
local lastCall: { [Player]: number } = {}
local callHinted: { [Player]: boolean } = {}
local function callOut(player: Player)
	local r = round
	local root = rootOf(player)
	local character = player.Character
	local head = if character then character:FindFirstChild("Head") else nil
	if not Config.CALL.enabled or not r or status[player] ~= "Active" or not root or not head or not head:IsA("BasePart") then
		return
	end
	local now = os.clock()
	local last = lastCall[player]
	if last and now - last < Config.CALL.cooldown then
		return
	end
	lastCall[player] = now
	local old = head:FindFirstChild("Callout")
	if old then
		old:Destroy()
	end
	local board = Instance.new("BillboardGui")
	board.Name = "Callout"
	board.Size = UDim2.fromOffset(190, 46) -- pixels, so it reads the same from across the mall
	board.StudsOffset = Vector3.new(0, 4.2, 0)
	board.AlwaysOnTop = true
	board.MaxDistance = Config.CALL.reach
	board.Adornee = head
	local label = Instance.new("TextLabel")
	label.Name = "CalloutText"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 17
	label.TextColor3 = Color3.fromRGB(255, 226, 120)
	label.TextStrokeTransparency = 0.2
	label.Text = "OVER HERE\n" .. player.DisplayName
	label.Parent = board
	board.Parent = head
	task.delay(Config.CALL.seconds, function()
		if board.Parent then
			board:Destroy()
		end
	end)
	for other in r.entered do
		local value = status[other]
		if other ~= player and other.Parent and (value == "Active" or value == "Lost") then
			net:FireClient(other, "Called", player.DisplayName)
		end
	end
	if Config.CALL.hearing > 0 then
		for _, manager in r.managers do
			if (manager.position() - root.Position).Magnitude <= Config.CALL.hearing then
				manager.alert(root.Position)
			end
		end
	end
end

-- Told once per visit, the first time a player is in a dream with company.
local function hintCall(player: Player, r: Round)
	if not Config.CALL.enabled then
		return
	end
	local company = 0
	for _ in r.entered do
		company += 1
	end
	if company < 2 then
		return
	end
	for other in r.entered do
		if not callHinted[other] and other.Parent and status[other] == "Active" then
			callHinted[other] = true
			toast(other, "Q or CALL shows your team where you are. He can hear it too.")
		end
	end
end

-------------------------------------------------------------------------------
-- The receipt: what a dream paid each player, line by line
-------------------------------------------------------------------------------
type Tally = { order: { string }, count: { [string]: number }, tokens: { [string]: number }, member: number, points: number }
local tallies: { [Player]: Tally } = {}

-- Pay a reward earned inside a dream and write it on the player's receipt.
local function pay(player: Player, base: number, label: string): number
	local asMember = Data.quote(player, base, true)
	local got = Data.reward(player, base)
	if got <= 0 then
		return got
	end
	local tally = tallies[player]
	if not tally then
		tally = { order = {}, count = {}, tokens = {}, member = 0, points = 0 }
		tallies[player] = tally
	end
	if tally.count[label] == nil then
		table.insert(tally.order, label)
		tally.count[label] = 0
		tally.tokens[label] = 0
	end
	tally.count[label] += 1
	tally.tokens[label] += got
	tally.member += asMember
	-- The same things earn Rewards Club points; a tier reached pays at once.
	local points = if Config.SEASON.enabled then Config.SEASON.points[label] else nil
	if points then
		-- A dream running this week's featured special earns more of them.
		local r = round
		if r and Config.WEEKLY.enabled and r.modifier == Config.weekly().special then
			points = math.floor(points * Config.WEEKLY.points + 0.5)
		end
		tally.points += points
		for _, line in Data.seasonPoints(player, points) do
			toast(player, line, "good")
		end
	end
	return got
end

-- One-tap feedback: the dream each player last answered about.
local feedbackGiven: { [Player]: number } = {}

-- Scratch cards whose prize is worth telling the server about, until the
-- winner has scratched and seen it for themselves.
local bigWins: { [Player]: string } = {}

-- Employee of the Night: note a job a shopper did themselves.
local function credit(r: Round, player: Player, jobs: number)
	r.deeds[player] = (r.deeds[player] or 0) + jobs
end

-- Staff training: pay a step the first time the player does it.
local function train(player: Player, id: string)
	local step, finished = Data.train(player, id)
	if not step then
		return
	end
	local got = pay(player, step.tokens, "STAFF TRAINING")
	toast(player, string.format("Staff training: %s, done. +%d Mall Tokens.", step.done, got), "good")
	if finished then
		local bonus = pay(player, Config.TRAINING.bonus, "STAFF TRAINING")
		toast(player, string.format("Staff training complete. +%d Mall Tokens and the %s title.", bonus, Config.cosmeticName(Config.TRAINING.title)), "good")
	end
end

-- Payday: looked at every couple of seconds from the loops below, in the lot
-- and in a dream alike.
local payLooked = 0
local function payday()
	if not Config.PAYDAY.enabled or os.clock() - payLooked < 2 then
		return
	end
	payLooked = os.clock()
	for _, player in Players:GetPlayers() do
		local line = Data.payday(player)
		if line then
			toast(player, line, "good")
		end
	end
end

-- Hand the receipt over when the dream ends for this player. `member` is what
-- a Lifetime Member would have been paid, sent only to players who could buy
-- the pass and have not.
local function sendReceipt(player: Player, r: Round, outcome: string, card: string?)
	local tally = tallies[player]
	tallies[player] = nil
	if not Config.RECEIPT.enabled or not tally then
		return
	end
	local lines = {}
	local total = 0
	for _, label in tally.order do
		table.insert(lines, { label = label, count = tally.count[label], tokens = tally.tokens[label] })
		total += tally.tokens[label]
	end
	local offer = Config.Passes.VIP.id > 0 and not Data.ownsPass(player, "VIP")
	local club = Data.season(player)
	net:FireClient(player, "Receipt", {
		club = if Config.SEASON.enabled
			then { earned = tally.points, tier = club.tier, into = club.into, per = Config.SEASON.perTier, tiers = Config.SEASON.tiers }
			else nil,
		-- The Welcome Pack is offered here until it has been bought (one per player).
		starter = Config.Products.StarterPack.id > 0 and player:GetAttribute("Starter") ~= true,
		level = Config.levelName(r.depth),
		outcome = outcome,
		card = card, -- what the scratch card says, when one is stapled on
		lines = lines,
		total = total,
		member = if offer then tally.member else 0,
		friends = player:GetAttribute("WithFriends") == true,
	})
end

-------------------------------------------------------------------------------
-- Friends: a dream shared with a Roblox friend pays both of them a little more
-------------------------------------------------------------------------------
-- Roblox is asked once per pair per server. A failed lookup is not remembered,
-- so it is asked again next dream.
local friendPairs: { [string]: boolean } = {}
local function areFriends(a: Player, b: Player): boolean
	local low, high = math.min(a.UserId, b.UserId), math.max(a.UserId, b.UserId)
	local key = tostring(low) .. ":" .. tostring(high)
	local known = friendPairs[key]
	if known ~= nil then
		return known
	end
	local ok, result = pcall(function()
		return a:IsFriendsWithAsync(b.UserId)
	end)
	if ok then
		friendPairs[key] = result == true
	end
	return ok and result == true
end

-- Called as a player enters a dream: mark them and any friend already in it.
local function markFriends(player: Player, r: Round)
	if not Config.FRIENDS.enabled then
		return
	end
	task.spawn(function()
		local percent = math.floor((Config.FRIENDS.bonus - 1) * 100 + 0.5)
		for other in r.entered do
			if other ~= player and other.Parent and player.Parent and areFriends(player, other) then
				if round ~= r then
					return
				end
				for _, who in { player, other } do
					local value = status[who]
					if who.Parent and who:GetAttribute("WithFriends") ~= true and (value == "Active" or value == "Lost") then
						who:SetAttribute("WithFriends", true)
						toast(who, string.format("Shopping with a friend: +%d%% Mall Tokens this dream.", percent), "good")
					end
				end
			end
		end
	end)
end

-------------------------------------------------------------------------------
-- Entering and leaving a dream
-------------------------------------------------------------------------------
local function enterDream(player: Player, r: Round)
	if not player.Character then
		return
	end
	setStatus(player, "Active")
	r.entered[player] = true
	r.immuneUntil[player] = os.clock() + Config.MANAGER.reviveImmunity
	player:SetAttribute("Battery", 100)
	player:SetAttribute("ReleaseAt", 0)
	local profile = Data.get(player)
	if profile then
		profile.dreams += 1
		if profile.dreams == 1 then
			-- First ever dream: three short tips, spaced out.
			for i, tip in TIPS do
				task.delay(4 + (i - 1) * 8, function()
					if round == r and player.Parent then
						toast(player, tip, "tip")
					end
				end)
			end
		end
	end
	markFriends(player, r)
	hintCall(player, r)
	Data.badge(player, "FirstDream")
	Data.funnel(player, 2, "Entered first dream")
	progressTask(player, "dreams")
	net:FireClient(player, "Fade", "You fall asleep in the parking lot.")
	task.delay(0.8, function()
		if round == r and status[player] == "Active" then
			teleport(player, r.mall.spawn, 6)
		end
	end)
end

local function escape(player: Player, r: Round)
	leaveBooth(player)
	dropItem(player)
	setStatus(player, "Escaped")
	setFlash(player, false)
	r.anyEscaped = true
	Data.recordEscape(player)
	Data.badge(player, "FirstEscape")
	Data.funnel(player, 4, "First escape")
	progressTask(player, "escape")
	local escapes = player:GetAttribute("Escapes")
	if type(escapes) == "number" and escapes >= 10 then
		Data.badge(player, "Sleepwalker")
	end
	Data.recordDepth(player, r.depth)
	-- Collections: the floor woken up from, and tonight's special if there was one.
	local notes = { Data.collect(player, "floors", Config.levelName(r.depth)) }
	for _, m in Config.Modifiers do
		if m.id == r.modifier and m.name ~= "" then
			table.insert(notes, Data.collect(player, "specials", m.name))
		end
	end
	for _, line in notes do
		toast(player, line, "good")
	end
	if r.depth >= Config.DEPTH.badgeAt then
		Data.badge(player, "Basement")
	end
	local got = pay(player, Config.REWARD.escape * r.rewardScale, "WOKE UP")
	train(player, "escape")
	-- The ending: waking up from the last floor.
	local finished = Config.ENDING.enabled and r.depth >= Config.DEPTH.max
	if finished then
		got += pay(player, Config.ENDING.tokens, "THE LAST FLOOR")
		Data.ending(player)
		Data.badge(player, Config.ENDING.badge)
		toast(nil, player.DisplayName .. " went all the way down, and woke up.", "good")
	end
	net:FireClient(player, "Fade", if finished then Config.ENDING.line else "You wake up in your car.")
	-- The scratch card: drawn and handed over now, revealed when the player scratches it.
	local card: string? = nil
	if Config.SCRATCH.enabled then
		local forced = Config.SCRATCH.force
		local draws = { if forced >= 0 then forced else rng:NextNumber() }
		if r.depth >= Config.SCRATCH.luckyFrom then
			table.insert(draws, if forced >= 0 then forced else rng:NextNumber())
		end
		local text, rank = Data.scratch(player, draws)
		card = text
		bigWins[player] = if text and rank <= Config.SCRATCH.announce then text else nil
	end
	sendReceipt(player, r, "Escaped", card)
	task.delay(0.8, function()
		teleport(player, lobby.spawn, 6)
	end)
	toast(nil, string.format("%s woke up. (+%d Mall Tokens)", player.DisplayName, got), "good")
end

local function loseShopper(player: Player, r: Round, moveNow: boolean)
	leaveBooth(player)
	dropItem(player)
	setFlash(player, false)
	setStatus(player, "Lost")
	if moveNow then
		teleport(player, r.mall.lostInside, 5)
	end
	toast(nil, player.DisplayName .. " was helped to Lost & Found.", "bad")
	-- The form: let out again after a wait, while this dream still owes them one.
	local settings = Config.PAPERWORK
	if settings.enabled and (r.formsUsed[player] or 0) < settings.perDream then
		local at = workspace:GetServerTimeNow() + settings.seconds
		r.releaseAt[player] = at
		player:SetAttribute("ReleaseAt", at)
	else
		r.releaseAt[player] = nil
		player:SetAttribute("ReleaseAt", 0)
	end
end

local function onCaught(player: Player)
	local r = round
	if not r or r.over or status[player] ~= "Active" then
		return
	end
	net:FireClient(player, "Caught")
	Data.badge(player, "CustomerService")
	Analytics.event(player, "Caught")
	if Data.ownsPass(player, "LightSleeper") and not r.sleeperUsed[player] then
		r.sleeperUsed[player] = true
		r.immuneUntil[player] = os.clock() + Config.MANAGER.reviveImmunity + 2
		leaveBooth(player)
		teleport(player, r.mall.spawn, 6)
		toast(player, "Light Sleeper: you jolt awake back in the atrium.", "good")
		return
	end
	loseShopper(player, r, true)
end

local function useRevive(player: Player)
	local r = round
	if not r or r.over or status[player] ~= "Lost" then
		return
	end
	if not player.Character then
		return
	end
	if not Data.spendRevive(player) then
		toast(player, "No Wake-Up Tokens left. Open the shop to get more.", "bad")
		return
	end
	setStatus(player, "Active")
	r.immuneUntil[player] = os.clock() + Config.MANAGER.reviveImmunity
	teleport(player, r.mall.spawn, 6)
	toast(nil, player.DisplayName .. " used a Wake-Up Token.", "good")
end

-- The night shift: what the Assistant Night Manager wears, and taking it off again.
local nightShift: { [Player]: boolean } = {}
local function stripCostume(player: Player)
	local character = player.Character
	if character then
		for _, item in character:GetDescendants() do
			if string.sub(item.Name, 1, 10) == "NightShift" then
				item:Destroy()
			end
		end
	end
end
local function costume(player: Player)
	local character = player.Character
	local root = rootOf(player)
	local head = if character then character:FindFirstChild("Head") else nil
	if not character or not root then
		return
	end
	stripCostume(player)
	-- A dark silhouette with a red edge, hidden by walls like anything else.
	local suit = Instance.new("Highlight")
	suit.Name = "NightShiftSuit"
	suit.FillColor = Color3.fromRGB(20, 20, 24)
	suit.FillTransparency = 0.08
	suit.OutlineColor = Color3.fromRGB(255, 70, 60)
	suit.OutlineTransparency = 0.15
	suit.DepthMode = Enum.HighlightDepthMode.Occluded
	suit.Adornee = character
	suit.Parent = character
	local glow = Instance.new("PointLight")
	glow.Name = "NightShiftGlow"
	glow.Color = Color3.fromRGB(255, 90, 80)
	glow.Range = 26
	glow.Brightness = 0.8
	glow.Parent = root
	if Config.Sounds.Keys > 0 then
		local keys = Instance.new("Sound")
		keys.Name = "NightShiftKeys"
		keys.SoundId = "rbxassetid://" .. tostring(Config.Sounds.Keys)
		keys.Looped = true
		keys.Volume = Config.SOUND.keysVolume
		keys.PlaybackSpeed = Config.SOUND.keysChaseSpeed
		keys.RollOffMode = Enum.RollOffMode.InverseTapered
		keys.RollOffMinDistance = Config.SOUND.keysNear
		keys.RollOffMaxDistance = Config.SOUND.keysFar
		keys.Playing = true
		keys.Parent = root
	end
	if head and head:IsA("BasePart") then
		local board = Instance.new("BillboardGui")
		board.Name = "NightShiftBadge"
		board.Size = UDim2.fromScale(9, 1)
		board.StudsOffset = Vector3.new(0, 3.4, 0)
		board.MaxDistance = 70
		board.Adornee = head
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.TextScaled = true
		label.Font = Enum.Font.GothamBold
		label.TextColor3 = Color3.fromRGB(255, 90, 80)
		label.TextStrokeTransparency = 0.3
		label.Text = "ASSISTANT MANAGER"
		label.Parent = board
		board.Parent = head
	end
end
-- Holding the elevator: the level a dream nobody woke from was on, while the
-- offer to start the next dream there still stands (0 when there is none).
local heldDepth = 0
local function offerElevator(level: number)
	heldDepth = level
	state:SetAttribute("HoldDepth", level)
	state:SetAttribute("HoldCost", level * Config.ELEVATOR.perLevel)
end
offerElevator(0)
local function holdElevator(player: Player)
	local r = round
	if heldDepth <= 0 or (r and not r.over) then
		toast(player, "The elevator is not waiting for anyone.")
		return
	end
	local level = heldDepth
	if not Data.spend(player, level * Config.ELEVATOR.perLevel, "hold_elevator") then
		toast(player, "Not enough Mall Tokens.", "bad")
		return
	end
	depth = level
	offerElevator(0)
	state:SetAttribute("Depth", nextDepth())
	toast(nil, string.format("%s held the elevator. Next dream: %s.", player.DisplayName, Config.levelName(level)), "good")
end

-- Sign up for, or back out of, the next dream's night shift. Only out in the lot.
local function signUp(player: Player)
	if not Config.NIGHTSHIFT.enabled then
		return
	end
	if status[player] == "Active" or status[player] == "Lost" or status[player] == "Manager" then
		toast(player, "The night shift is signed up for in the parking lot.")
		return
	end
	if nightShift[player] then
		nightShift[player] = nil
		player:SetAttribute("NightShift", false)
		toast(player, "You are off the night shift list.")
		return
	end
	local tokens = player:GetAttribute("Tokens")
	if type(tokens) ~= "number" or tokens < Config.NIGHTSHIFT.cost then
		toast(player, string.format("The night shift costs %d Mall Tokens.", Config.NIGHTSHIFT.cost), "bad")
		return
	end
	nightShift[player] = true
	player:SetAttribute("NightShift", true)
	toast(player, string.format("Signed up. If you get the shift, %d Mall Tokens are taken when the doors open.", Config.NIGHTSHIFT.cost), "good")
end

-- Wake Everyone: a Robux purchase that brings back every player held at Lost &
-- Found, the buyer included. A charge bought when nobody is there is kept.
local function wakeEveryone(player: Player, justBought: boolean)
	local r = round
	local held: { Player } = {}
	if r and not r.over and r.entered[player] then
		for other, value in status do
			if value == "Lost" and other.Character and r.entered[other] then
				table.insert(held, other)
			end
		end
	end
	if not r or #held == 0 then
		toast(player, if justBought then "Wake Everyone is in your pocket for the next time someone is held at Lost & Found." else "Nobody in your dream is being held at Lost & Found.")
		return
	end
	if not Data.spendWakeAll(player) then
		local problem = Data.promptProduct(player, "WakeEveryone")
		if problem then
			toast(player, problem)
		end
		return
	end
	for _, other in held do
		setStatus(other, "Active")
		r.immuneUntil[other] = os.clock() + Config.MANAGER.reviveImmunity
		teleport(other, r.mall.spawn, 6)
	end
	toast(nil, string.format("%s woke everyone up: %d back from Lost & Found.", player.DisplayName, #held), "good")
end
Data.onPurchase(function(player: Player, key: string)
	if key == "WakeEveryone" then
		wakeEveryone(player, true)
	end
end)

-------------------------------------------------------------------------------
-- Objectives
-------------------------------------------------------------------------------
local function openExit(r: Round)
	r.exitOpen = true
	state:SetAttribute("ExitOpen", true)
	local door = r.mall.exitDoor
	door.CanCollide = false
	r.mall.exitLabel.Text = "OPEN"
	TweenService:Create(door, TweenInfo.new(2), { Transparency = 0.92 }):Play()
	for _, manager in r.managers do
		manager.setBoost(true)
	end
	for player, value in status do
		if value == "Active" then
			Data.badge(player, "FullCard")
		end
	end
	toast(nil, "All three stamps. The EXIT is open. The Night Manager has noticed.", "good")
end

-- Light or darken the lamp on a pay phone or time clock.
local function setLamp(station: Mall.Station, color: Color3?)
	local lamp = station.light
	local glow = lamp:FindFirstChildOfClass("PointLight")
	if color then
		lamp.Material = Enum.Material.Neon
		lamp.Color = color
	else
		lamp.Material = Enum.Material.SmoothPlastic
		lamp.Color = Color3.fromRGB(60, 52, 30)
	end
	if glow then
		glow.Enabled = color ~= nil
		if color then
			glow.Color = color
		end
	end
end

-- Which line of the loyalty card a puzzle is on this dream, if it is on it at all.
local function slotOf(r: Round, kind: string): number?
	return table.find(r.objectives, kind)
end

-- True while a puzzle is on tonight's card and not yet stamped.
local function open(r: Round, kind: string): boolean
	local index = slotOf(r, kind)
	return index ~= nil and not r.stamps[index]
end

local function awardStamp(r: Round, kind: string, text: string)
	local index = slotOf(r, kind)
	if not index or r.stamps[index] then
		return
	end
	r.stamps[index] = true
	state:SetAttribute("Stamp" .. tostring(index), true)
	for player, value in status do
		if value == "Active" then
			pay(player, Config.REWARD.stamp * r.rewardScale, "LOYALTY STAMP")
			train(player, "stamp")
			Data.funnel(player, 3, "First stamp")
			progressTask(player, "stamps")
		end
	end
	net:FireAllClients("Stamp", index)
	toast(nil, text, "good")
	if r.stamps[1] and r.stamps[2] and r.stamps[3] then
		openExit(r)
	end
end

local function setProductVisible(product: Mall.Product, visible: boolean)
	product.part.Transparency = if visible then 0 else 1
	product.part.CanCollide = visible
	product.prompt.Enabled = visible
	for _, child in product.part:GetChildren() do
		if child:IsA("SurfaceGui") then
			child.Enabled = visible
		end
	end
end

local function publishCart(r: Round)
	local names: { string } = {}
	for name in r.cart do
		table.insert(names, name)
	end
	table.sort(names)
	state:SetAttribute("Cart", table.concat(names, ", "))
end

local function checkout(player: Player, r: Round, registerPos: Vector3)
	if not open(r, "groceries") then
		toast(player, "This register is closed.")
		return
	end
	local count, correct = 0, 0
	for name in r.cart do
		count += 1
		if table.find(r.needed, name) then
			correct += 1
		end
	end
	if count == 0 then
		toast(player, "The cart is empty. Read the shopping list.")
		return
	end
	if count == #r.needed and correct == #r.needed then
		credit(r, player, 1)
		awardStamp(r, "groceries", "Pleasant Goods thanks you. Stamp: groceries.")
		return
	end
	r.cart = {}
	publishCart(r)
	for _, product in r.mall.products do
		setProductVisible(product, true)
	end
	for _, manager in r.managers do
		manager.alert(registerPos)
	end
	toast(nil, string.format("%d of %d items were on the list. Everything was restocked, loudly.", correct, count), "bad")
end

-- Flash flood. Puddles go in the atrium and in other corridor cells; a rain
-- emitter hangs under the atrium roof.
local function endFlood(r: Round, now: number, tell: boolean)
	for _, puddle in r.puddles do
		puddle:Destroy()
	end
	table.clear(r.puddles)
	local rain = r.mall.folder:FindFirstChild("Rain")
	if rain then
		rain:Destroy()
	end
	r.floodEnds = 0
	r.nextFlood = now + rng:NextNumber(Config.FLOOD.every[1], Config.FLOOD.every[2])
	state:SetAttribute("Flood", false)
	if tell then
		toast(nil, "The rain has stopped. The floor is drying.", "pa")
	end
end
local function startFlood(r: Round, now: number)
	local layout = r.mall.layout
	local cells: { Layout.Cell } = {}
	for _, c in layout.cells do
		if c.kind == "corridor" and c.key ~= layout.atrium then
			table.insert(cells, c)
		end
	end
	Layout.shuffle(cells, rng :: any)
	table.insert(cells, 1, layout.cells[layout.atrium])
	local size = Config.FLOOD.size
	for i = 1, math.min(Config.FLOOD.puddles, #cells) do
		local x, z = Layout.center(cells[i].x, cells[i].z)
		local puddle = Instance.new("Part")
		puddle.Name = "Puddle"
		puddle.Anchored = true
		puddle.CanCollide = false
		puddle.CastShadow = false
		puddle.Size = Vector3.new(size, 0.12, size)
		puddle.CFrame = CFrame.new(x, 0.08, z)
		puddle.Color = Color3.fromRGB(70, 120, 160)
		puddle.Material = Enum.Material.Glass
		puddle.Transparency = 0.45
		puddle.Reflectance = 0.3
		puddle.Parent = r.mall.folder
		table.insert(r.puddles, puddle)
	end
	-- Rain under the atrium roof.
	local ax, az = Layout.center(layout.cells[layout.atrium].x, layout.cells[layout.atrium].z)
	local cloud = Instance.new("Part")
	cloud.Name = "Rain"
	cloud.Anchored = true
	cloud.CanCollide = false
	cloud.CanQuery = false
	cloud.Transparency = 1
	cloud.Size = Vector3.new(30, 0.2, 30)
	cloud.CFrame = CFrame.new(ax, Config.WALL_HEIGHT - 0.6, az)
	local drops = Instance.new("ParticleEmitter")
	drops.Name = "Drops"
	drops.EmissionDirection = Enum.NormalId.Bottom
	drops.Rate = 260
	drops.Lifetime = NumberRange.new(0.7, 0.9)
	drops.Speed = NumberRange.new(22, 28)
	drops.Size = NumberSequence.new(0.12)
	drops.Transparency = NumberSequence.new(0.35)
	drops.Color = ColorSequence.new(Color3.fromRGB(190, 215, 240))
	drops.LightEmission = 0.3
	drops.Parent = cloud
	cloud.Parent = r.mall.folder
	r.floodEnds = now + Config.FLOOD.seconds
	state:SetAttribute("Flood", true)
	toast(nil, "The atrium roof is leaking again. Wet floor slows you down. Stores stay dry.", "pa")
end

-- Tell a player's HUD what their cabinet is showing: which game, the score, and
-- where the target is this time.
local function sendArcade(player: Player, game: Config.ArcadeGame, hits: number)
	net:FireClient(player, "Arcade", {
		kind = game.kind,
		name = game.name,
		hits = hits,
		need = game.need,
		period = game.period,
		width = game.zone,
		window = game.window,
		zone = rng:NextNumber(0.2, 0.8),
		delay = rng:NextNumber(1, 2.6),
	})
end

-- End a player's arcade game. A win lights the cabinet; a loss pages the Night Manager.
local function endArcade(r: Round, player: Player, won: boolean)
	local game = r.arcadeGames[player]
	if not game then
		return
	end
	r.arcadeGames[player] = nil
	net:FireClient(player, "ArcadeEnd", won)
	local cabinet = game.cabinet
	if won then
		cabinet.done = true
		cabinet.prompt.Enabled = false
		cabinet.screen.Color = Color3.fromRGB(110, 255, 150)
		cabinet.light.Color = Color3.fromRGB(110, 255, 150)
		local label = cabinet.screen:FindFirstChild("Text", true)
		if label and label:IsA("TextLabel") then
			label.Text = "HIGH\nSCORE"
		end
		r.arcadeWon += 1
		credit(r, player, 1)
		state:SetAttribute("Arcade", r.arcadeWon)
		toast(nil, string.format("%s got the high score on a cabinet. (%d of %d)", player.DisplayName, r.arcadeWon, #r.mall.cabinets), "good")
		if r.arcadeWon >= #r.mall.cabinets then
			awardStamp(r, "arcade", "Stamp: arcade. \"Enter your initials. They were already there.\"")
		end
	else
		for _, manager in r.managers do
			manager.alert(cabinet.part.Position)
		end
		toast(player, "GAME OVER. The cabinet plays its losing tune, loudly.", "bad")
	end
end

-- The player pressed the button on their cabinet. The client says whether the
-- marker was inside the zone; the server checks that a game is running, that
-- the player is at the cabinet, and that presses are not arriving too fast.
local function arcadeHit(player: Player, inZone: boolean)
	local r = round
	local game = if r then r.arcadeGames[player] else nil
	local root = rootOf(player)
	if not (r and game and root) or status[player] ~= "Active" then
		return
	end
	local now = workspace:GetServerTimeNow()
	if now - game.lastHit < 0.25 or (root.Position - game.cabinet.part.Position).Magnitude > 16 then
		return
	end
	game.lastHit = now
	if not inZone then
		endArcade(r, player, false)
		return
	end
	game.hits += 1
	if game.hits >= game.game.need then
		endArcade(r, player, true)
	else
		sendArcade(player, game.game, game.hits)
	end
end

local function submitCode(player: Player, code: string)
	local r = round
	if not r or r.over or status[player] ~= "Active" or r.unlocked or not open(r, "security") then
		return
	end
	if not string.match(code, "^%d%d%d%d$") then
		return
	end
	local root = rootOf(player)
	if not root or (root.Position - r.mall.keypadPos).Magnitude > 18 then
		return
	end
	local now = os.clock()
	if (r.codeCooldown[player] or 0) > now then
		return
	end
	r.codeCooldown[player] = now + 3
	if code == r.mall.code then
		r.unlocked = true
		local door = r.mall.securityDoor
		door.CanCollide = false
		TweenService:Create(door, TweenInfo.new(1.2), { Transparency = 1 }):Play()
		r.mall.keypad.Enabled = false
		toast(nil, "The security office unlocks. The stamp is on the desk.", "good")
	else
		for _, manager in r.managers do
			manager.alert(r.mall.keypadPos)
		end
		toast(nil, "Wrong code at Mall Security. An alarm rings somewhere.", "bad")
	end
end

-------------------------------------------------------------------------------
-- The mall rearranging itself
-------------------------------------------------------------------------------
local function applyGates(r: Round, closed: { [string]: boolean }, instant: boolean)
	for edge, shutter in r.mall.shutters do
		local goal = if closed[edge] then shutter.closed else shutter.open
		if instant then
			shutter.part.CFrame = goal
		else
			TweenService:Create(shutter.part, TweenInfo.new(2.5, Enum.EasingStyle.Quad), { CFrame = goal }):Play()
		end
	end
	for _, manager in r.managers do
		manager.setClosed(closed)
	end
end

local function shift(r: Round)
	net:FireAllClients("Shift")
	task.delay(1.2, function()
		if round ~= r or r.over then
			return
		end
		applyGates(r, Layout.pickClosedGates(r.mall.layout, rng :: any, Config.CLOSED_GATES), false)

		-- Mannequins change places and turn to whoever is nearest.
		local shoppers: { Vector3 } = {}
		for player, value in status do
			local root = rootOf(player)
			if value == "Active" and root then
				table.insert(shoppers, root.Position)
			end
		end
		for _, m in r.mall.mannequins do
			local spot = m.spots[rng:NextInteger(1, #m.spots)]
			local nearest: Vector3? = nil
			local best = math.huge
			for _, p in shoppers do
				local d = (p - spot.Position).Magnitude
				if d < best then
					best = d
					nearest = p
				end
			end
			if nearest and best > 2 then
				m.model:PivotTo(CFrame.lookAt(spot.Position, Vector3.new(nearest.X, spot.Position.Y, nearest.Z)))
			else
				m.model:PivotTo(spot)
			end
		end
	end)
end

-- The Back Rooms: the ceiling lights cut out together and come back together.
-- The atrium's stays on, so there is somewhere to get your bearings.
local function backLights(r: Round, on: boolean)
	local look = Config.BACKROOMS
	for _, d in r.mall.folder:GetDescendants() do
		local panel = d.Parent
		if d:IsA("PointLight") and panel and panel:IsA("BasePart") and panel.Name == "LightPanel" and (panel.Position - r.mall.spawn).Magnitude > 30 then
			d.Enabled = on
			d:SetAttribute("Lit", on)
			panel.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
			panel.Color = if on then look.light else Color3.fromRGB(24, 24, 28)
		end
	end
end

-- Security cameras: a shopper who stays in a camera's light is reported, and
-- the Night Manager walks to where they were seen. Called a few times a second.
local function watch(r: Round, dt: number)
	local settings = Config.CAMERAS
	if #r.mall.cameras == 0 then
		return
	end
	local now = workspace:GetServerTimeNow()
	for _, camera in r.mall.cameras do
		if (r.cameraRest[camera] or 0) > now then
			continue
		end
		local yaw = Config.cameraYaw(camera.yaw, camera.phase, now)
		local seen: { [Player]: number } = r.cameraSeen[camera] or {}
		r.cameraSeen[camera] = seen
		for player, value in status do
			local root = rootOf(player)
			local lit = value == "Active" and root ~= nil and not player:GetAttribute("Hidden") and Config.cameraSees(camera.base, yaw, root.Position)
			if not lit or not root then
				seen[player] = nil
				continue
			end
			local time = (seen[player] or 0) + dt
			seen[player] = time
			if time >= Config.cameraSeconds(Data.job(player)) then
				r.cameraRest[camera] = now + settings.rest
				r.cameraSeen[camera] = {}
				camera.head:SetAttribute("RestUntil", now + settings.rest)
				for _, manager in r.managers do
					manager.alert(root.Position)
				end
				toast(player, "A security camera picked you up. The Night Manager knows where you were standing.", "bad")
				break
			end
		end
	end
end

-- Mannequins: each one edges toward a shopper standing in its store, but only
-- while no shopper anywhere near is facing it. Called a few times a second, so
-- they move in small jumps, never while you look.
local function creep(r: Round, dt: number)
	local settings = Config.MANNEQUIN
	if not settings.enabled then
		return
	end
	local shoppers: { BasePart } = {}
	local owners: { Player } = {}
	for player, value in status do
		local root = rootOf(player)
		if value == "Active" and root and not player:GetAttribute("Hidden") then
			table.insert(shoppers, root)
			table.insert(owners, player)
		end
	end
	if #shoppers == 0 then
		return
	end
	local now = os.clock()
	local limit = Layout.CELL / 2 - 3
	for _, m in r.mall.mannequins do
		if (r.mannequinRest[m] or 0) > now then
			continue
		end
		local pos = m.model:GetPivot().Position
		local prey: number? = nil
		local nearest = math.huge
		local watched = false
		for i, root in shoppers do
			local to = Vector3.new(pos.X - root.Position.X, 0, pos.Z - root.Position.Z)
			local distance = to.Magnitude
			-- Only shoppers in or right outside its store can hold it still by looking;
			-- someone facing this way from the far side of a wall does not count.
			local fromStore = (root.Position - m.origin).Magnitude
			if distance > 0.1 and fromStore < settings.range + 10 and root.CFrame.LookVector:Dot(to.Unit) > 0.3 then
				watched = true
			end
			if distance < nearest and fromStore < settings.range then
				nearest = distance
				prey = i
			end
		end
		if prey and not watched then
			local root = shoppers[prey]
			if nearest <= settings.touch then
				local player = owners[prey]
				r.mannequinRest[m] = now + settings.cooldown
				m.model:PivotTo(m.spots[1])
				player:SetAttribute("Battery", 0)
				setFlash(player, false)
				for _, manager in r.managers do
					manager.alert(root.Position)
				end
				toast(player, "A mannequin was standing right behind you. Your flashlight is dead, and something heard.", "bad")
			else
				local heading = Vector3.new(root.Position.X - pos.X, 0, root.Position.Z - pos.Z).Unit
				local step = pos + heading * math.min(settings.speed * dt, nearest)
				local inside = Vector3.new(
					math.clamp(step.X, m.origin.X - limit, m.origin.X + limit),
					pos.Y,
					math.clamp(step.Z, m.origin.Z - limit, m.origin.Z + limit)
				)
				m.model:PivotTo(CFrame.lookAt(inside, inside + heading))
			end
		end
	end
end

-------------------------------------------------------------------------------
-- Starting a round: build the mall and wire up everything in it
-------------------------------------------------------------------------------
local function startRound(): Round
	offerElevator(0) -- too late to hold it now
	-- Tonight's loyalty card: three of the stamp puzzles, in a fixed display order.
	local pool = table.clone(Config.Objectives)
	if Config.PHOTOS.enabled then
		table.insert(pool, "photos")
	end
	local order = table.clone(Config.Objectives)
	table.insert(order, "photos")
	if #Config.FORCE_OBJECTIVES == 3 then
		pool = table.clone(Config.FORCE_OBJECTIVES)
	else
		Layout.shuffle(pool, rng :: any)
	end
	local chosen: { [string]: boolean } = { [pool[1]] = true, [pool[2]] = true, [pool[3]] = true }
	local objectives: { string } = {}
	for _, kind in order do
		if chosen[kind] then
			table.insert(objectives, kind)
		end
	end

	-- Deeper levels: faster Night Manager, quicker shifts, dimmer lights, better
	-- pay, and from B1 restrooms, from B2 a hospital ward and a school hallway.
	-- (The shutter count stays the same: closing a fifth always cuts the corridors apart.)
	local level = nextDepth()
	local deep = Config.DEPTH
	local mall = Mall.build(rng:NextInteger(1, 2000000000), chosen, level)
	local modifier = pickModifier()
	dreamsRun += 1

	local speedScale = 1 + level * deep.speedPerLevel
	local shiftScale = (if modifier.id == "stocktake" then 0.5 else 1) * math.max(0.5, 1 - level * deep.shiftPerLevel)
	if level > 0 then
		local dim = math.max(0.4, 1 - level * deep.dimPerLevel)
		local tint = deep.tints[math.min(level, #deep.tints)]
		for _, item in mall.folder:GetDescendants() do
			if item:IsA("PointLight") then
				item.Brightness *= dim
				-- Each level has its own ceiling-light colour.
				local panel = item.Parent
				if panel and panel:IsA("BasePart") and panel.Name == "LightPanel" then
					item.Color = item.Color:Lerp(tint, 0.7)
					if panel.Material == Enum.Material.Neon then
						panel.Color = panel.Color:Lerp(tint, 0.7)
					end
				end
			end
		end
	end

	local managers = { Manager.spawn(mall, "4,0", canTarget, onCaught, speedScale) }
	if #Players:GetPlayers() >= Config.MANAGER.secondAt or modifier.id == "doubleshift" or level >= Config.DEPTH.finaleAt then
		table.insert(managers, Manager.spawn(mall, "6,6", canTarget, onCaught, speedScale))
	end

	local names: { string } = {}
	for _, item in Config.Groceries do
		table.insert(names, item.name)
	end
	Layout.shuffle(names, rng :: any)
	local needed = { names[1], names[2], names[3] }
	local riddles: { string } = {}
	for _, item in Config.Groceries do
		if table.find(needed, item.name) then
			table.insert(riddles, item.riddle)
		end
	end
	Layout.shuffle(riddles, rng :: any)

	local now = workspace:GetServerTimeNow()
	local r: Round = {
		mall = mall,
		managers = managers,
		stamps = { false, false, false },
		cart = {},
		needed = needed,
		fuses = 0,
		unlocked = false,
		exitOpen = false,
		endsAt = now + Config.ROUND_LENGTH * (if modifier.id == "clearance" then 0.75 else 1),
		startedAt = now,
		modifier = modifier.id,
		rewardScale = (if modifier.id == "clearance" then 2 elseif modifier.id == "backrooms" then Config.BACKROOMS.pay else 1) * (1 + level * deep.rewardPerLevel),
		assistant = nil,
		assistantBody = nil,
		shiftStart = 0,
		drainScale = if modifier.id == "blackout" then 0.6 else 1,
		shiftScale = shiftScale,
		depth = level,
		entered = {},
		sleeperUsed = {},
		deeds = {},
		formsUsed = {},
		releaseAt = {},
		immuneUntil = {},
		hiding = {},
		carrying = {},
		wanted = "",
		objectives = objectives,
		phonesAnswered = 0,
		photos = {},
		photoCount = 0,
		ringing = nil,
		ringEnds = 0,
		nextRing = now + 20,
		punched = {},
		punchEnds = 0,
		returned = 0,
		arcadeTokens = {},
		arcadeGames = {},
		arcadeWon = 0,
		nextFlood = now + rng:NextNumber(Config.FLOOD.first[1], Config.FLOOD.first[2]),
		floodEnds = 0,
		outageAt = if modifier.id == "backrooms" and Config.BACKROOMS.outage.enabled then now + rng:NextNumber(Config.BACKROOMS.outage.first[1], Config.BACKROOMS.outage.first[2]) else math.huge,
		outageEnds = 0,
		puddles = {},
		mannequinRest = {},
		cameraRest = {},
		cameraSeen = {},
		bonusDone = false,
		codeCooldown = {},
		nextShift = now + rng:NextNumber(Config.SHIFT_MIN, Config.SHIFT_MAX) * shiftScale,
		nextAnnouncement = now + 40,
		emptySince = nil,
		anyEscaped = false,
		over = false,
	}
	round = r

	for i, kind in objectives do
		state:SetAttribute("Obj" .. tostring(i), kind)
	end
	state:SetAttribute("Phones", 0)
	state:SetAttribute("Photos", 0)
	state:SetAttribute("PhoneHint", "")
	state:SetAttribute("Punches", 0)
	state:SetAttribute("Returns", 0)
	state:SetAttribute("Arcade", 0)
	for _, player in Players:GetPlayers() do
		player:SetAttribute("ArcadeTokens", 0)
	end
	state:SetAttribute("PunchEndsAt", 0)
	state:SetAttribute("Stamp1", false)
	state:SetAttribute("Stamp2", false)
	state:SetAttribute("Stamp3", false)
	state:SetAttribute("Fuses", 0)
	state:SetAttribute("ExitOpen", false)
	state:SetAttribute("Cart", "")
	state:SetAttribute("List", table.concat(riddles, "\n"))
	state:SetAttribute("Modifier", modifier.name)
	state:SetAttribute("Depth", level)
	if level > 0 then
		task.delay(2, function()
			if round == r and not r.over then
				toast(nil, string.format("%s. The escalator only went down. (+%d%% Mall Tokens)", Config.levelName(level), math.floor(level * deep.rewardPerLevel * 100 + 0.5)), "pa")
			end
		end)
	end
	if modifier.id ~= "none" then
		task.delay(5, function()
			if round == r and not r.over then
				toast(nil, "Tonight: " .. modifier.name .. ". " .. modifier.desc, "pa")
			end
		end)
	end
	if #mall.cameras > 0 then
		task.delay(9, function()
			if round == r and not r.over then
				toast(nil, "Security cameras are running on this level. Keep out of the red light.", "pa")
			end
		end)
	end
	if modifier.id == "backrooms" then
		-- The Back Rooms (Chloe's): one wallpaper, one carpet, and every ceiling
		-- light on and the same colour. Store signs and stock are left alone.
		local look = Config.BACKROOMS
		local fullWalls: { BasePart } = {}
		for _, d in mall.folder:GetDescendants() do
			if d:IsA("BasePart") then
				if d.Name == "Wall" then
					d.Color = look.wall
					d.Material = Enum.Material.SmoothPlastic
					if d.Size.X >= Layout.CELL - 0.5 then
						table.insert(fullWalls, d)
					end
				elseif d.Name == "Pilaster" then
					d.Color = look.trim
				elseif d.Name == "Floor" or d.Name == "FloorInlay" or d.Name == "FloorJoint" then
					d.Color = look.carpet
					d.Material = Enum.Material.Carpet
				elseif d.Name == "Ceiling" then
					d.Color = look.ceiling
				elseif d.Name == "LightPanel" then
					d.Color = look.light
					d.Material = Enum.Material.Neon
				elseif d.Name == "CoveLight" or d.Name == "AtriumTrim" or d.Name == "DoorTrim" then
					d.Color = look.light
				end
			elseif d:IsA("PointLight") then
				local panel = d.Parent
				if panel and panel.Name == "LightPanel" then
					d.Color = look.light
					d.Enabled = true
					d:SetAttribute("Lit", true)
				end
			end
		end
		-- Writing on some of the walls, the same on both sides of each.
		for i = 1, math.min(look.scrawls.count, #fullWalls) do
			local wall = table.remove(fullWalls, rng:NextInteger(1, #fullWalls)) :: BasePart
			local line = look.scrawls.lines[(i - 1) % #look.scrawls.lines + 1]
			local across, down, tilt = rng:NextNumber(0.08, 0.58), rng:NextNumber(0.3, 0.5), rng:NextNumber(-5, 5)
			for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
				local gui = Instance.new("SurfaceGui")
				gui.Name = "Scrawl"
				gui.Face = face
				gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
				gui.PixelsPerStud = 24
				gui.LightInfluence = 1
				local label = Instance.new("TextLabel")
				label.Name = "Text"
				label.Size = UDim2.fromScale(0.34, 0.26)
				label.Position = UDim2.fromScale(across, down)
				label.Rotation = tilt
				label.BackgroundTransparency = 1
				label.Text = line
				label.TextColor3 = look.scrawls.ink
				label.TextScaled = true
				label.Font = Enum.Font.PermanentMarker
				label.Parent = gui
				gui.Parent = wall
			end
		end
	end
	if modifier.id == "blackout" then
		-- Every corridor light goes dark except the atrium's, so players can get their bearings.
		for _, d in mall.folder:GetDescendants() do
			local panel = d.Parent
			if d:IsA("PointLight") and panel and panel:IsA("BasePart") and panel.Name == "LightPanel" then
				if (panel.Position - mall.spawn).Magnitude > 30 then
					d.Enabled = false
					d:SetAttribute("Lit", false)
					panel.Material = Enum.Material.SmoothPlastic
					panel.Color = Color3.fromRGB(24, 24, 28)
				end
			end
		end
	end

	local wantedItem = Config.LostItems[rng:NextInteger(1, #Config.LostItems)]
	r.wanted = wantedItem.name
	state:SetAttribute("Wanted", wantedItem.hint)
	state:SetAttribute("EndsAt", r.endsAt)
	state:SetAttribute("Phase", "Dream")

	local function active(player: Player): boolean
		return round == r and not r.over and status[player] == "Active"
	end

	-- A prompt only counts when the player is really standing by it. Roblox
	-- enforces prompt range on honest clients; this stops a modified client
	-- from setting off every puzzle from the atrium and farming Mall Tokens.
	local function on(prompt: ProximityPrompt, handler: (player: Player) -> ())
		prompt.Triggered:Connect(function(player: Player)
			local root = rootOf(player)
			local part = prompt.Parent
			if root and part and part:IsA("BasePart") and (root.Position - part.Position).Magnitude <= prompt.MaxActivationDistance + 8 then
				handler(player)
			end
		end)
	end

	-- Stamp 1: groceries
	for _, product in mall.products do
		on(product.prompt, function(player: Player)
			if not active(player) or not open(r, "groceries") then
				return
			end
			r.cart[product.name] = true
			setProductVisible(product, false)
			publishCart(r)
			toast(nil, product.name .. " is in the cart.")
			toast(player, string.format("The label reads: \"%s\"", product.label), "tip")
		end)
	end
	for _, register in mall.registers do
		on(register, function(player: Player)
			if active(player) then
				local parent = register.Parent
				local pos = if parent and parent:IsA("BasePart") then parent.Position else mall.spawn
				checkout(player, r, pos)
			end
		end)
	end

	-- Stamp 2: security code
	on(mall.keypad, function(player: Player)
		if active(player) and not r.unlocked and open(r, "security") then
			net:FireClient(player, "Keypad")
		end
	end)
	on(mall.stampDesk, function(player: Player)
		if active(player) and r.unlocked then
			credit(r, player, 1)
			awardStamp(r, "security", "Stamp: security. Someone has been watching the cameras.")
		end
	end)

	-- Stamp 3: fuses
	for _, fuse in mall.fuses do
		on(fuse, function(player: Player)
			if not active(player) then
				return
			end
			local item = fuse.Parent
			if item then
				item:Destroy()
			end
			r.fuses += 1
			credit(r, player, 1)
			state:SetAttribute("Fuses", r.fuses)
			mall.breakerLabel.Text = string.format("MAIN BREAKER\n%d / 3 FUSES", math.min(r.fuses, 3))
			toast(nil, string.format("%s found a fuse (%d of 3).", player.DisplayName, r.fuses))
		end)
	end
	on(mall.breaker, function(player: Player)
		if not active(player) or not open(r, "fuses") then
			return
		end
		if r.fuses >= 3 then
			mall.breakerLabel.Text = "MAIN BREAKER\nONLINE"
			credit(r, player, 1)
			awardStamp(r, "fuses", "Stamp: maintenance. Somewhere, an escalator starts moving.")
		else
			toast(player, string.format("The breaker needs 3 fuses. The team has %d.", r.fuses))
		end
	end)

	-- Pay phones: answer the one that is ringing, three times.
	for _, phone in mall.phones do
		on(phone.prompt, function(player: Player)
			if not active(player) or not open(r, "phones") then
				return
			end
			if r.ringing ~= phone then
				toast(player, "Dial tone. This is not the phone that is ringing.")
				return
			end
			r.ringing = nil
			setLamp(phone, nil)
			phone.light:SetAttribute("Ringing", false)
			r.phonesAnswered += 1
			credit(r, player, 1)
			progressTask(player, "phones")
			state:SetAttribute("Phones", r.phonesAnswered)
			state:SetAttribute("PhoneHint", "")
			if r.phonesAnswered >= Config.PHONES_TO_ANSWER then
				awardStamp(r, "phones", "Stamp: phones. \"Thank you for holding. Your call has always been important.\"")
			else
				r.nextRing = workspace:GetServerTimeNow() + 10
				toast(nil, string.format("%s answered the phone (%d of %d). Nobody was on the line.", player.DisplayName, r.phonesAnswered, Config.PHONES_TO_ANSWER))
			end
		end)
	end

	-- Time clocks: all four inside one countdown.
	for _, clock in mall.timeclocks do
		on(clock.prompt, function(player: Player)
			if not active(player) or not open(r, "timeclock") then
				return
			end
			local now = workspace:GetServerTimeNow()
			if r.punchEnds == 0 then
				r.punchEnds = now + Config.TIMECLOCK_SECONDS
				state:SetAttribute("PunchEndsAt", r.punchEnds)
				toast(nil, string.format("%s punched in. Punch the other three time clocks within %d seconds.", player.DisplayName, Config.TIMECLOCK_SECONDS))
			elseif r.punched[clock] then
				toast(player, "This clock already has your card.")
				return
			end
			r.punched[clock] = true
			credit(r, player, 1)
			setLamp(clock, Color3.fromRGB(120, 255, 150))
			local count = 0
			for _ in r.punched do
				count += 1
			end
			state:SetAttribute("Punches", count)
			if count >= #mall.timeclocks then
				awardStamp(r, "timeclock", "Stamp: time clocks. You are now on shift. You have always been on shift.")
				state:SetAttribute("PunchEndsAt", 0)
			end
		end)
	end

	-- Batteries
	for _, battery in mall.batteries do
		on(battery, function(player: Player)
			if not active(player) then
				return
			end
			local item = battery.Parent
			if item then
				item:Destroy()
			end
			local level = player:GetAttribute("Battery")
			local current = if type(level) == "number" then level else 0
			player:SetAttribute("Battery", math.min(100, current + Config.BATTERY_PICKUP))
			toast(player, "Battery topped up.", "good")
		end)
	end

	-- Hiding booths
	for _, booth in mall.booths do
		on(booth.prompt, function(player: Player)
			if not active(player) then
				return
			end
			if r.hiding[player] == booth then
				leaveBooth(player)
				local character = player.Character
				if character then
					character:PivotTo(booth.outside)
				end
				return
			end
			if booth.occupant or r.hiding[player] then
				toast(player, "Someone is already in there.")
				return
			end
			local root = rootOf(player)
			local character = player.Character
			if not root or not character then
				return
			end
			for _, manager in r.managers do
				if manager.isHunting(player) and (manager.position() - root.Position).Magnitude < 30 then
					toast(player, "It watched you walk up to the booth.", "bad")
					return
				end
			end
			booth.occupant = player
			r.hiding[player] = booth
			train(player, "hide")
			booth.prompt.ActionText = "Step out"
			setFlash(player, false)
			character:PivotTo(booth.inside)
			root.Anchored = true
			player:SetAttribute("Hidden", true)
			-- The photo puzzle: a lit booth takes one picture, and the flash is noticed.
			local sign, flash = booth.sign, booth.flash
			if sign and flash and open(r, "photos") and not r.photos[booth] then
				r.photos[booth] = true
				r.photoCount += 1
				credit(r, player, 1)
				state:SetAttribute("Photos", r.photoCount)
				sign.Color = Color3.fromRGB(70, 66, 50)
				sign.Material = Enum.Material.SmoothPlastic
				local glow = sign:FindFirstChild("Glow")
				if glow and glow:IsA("PointLight") then
					glow.Enabled = false
				end
				flash.Enabled = true
				task.delay(0.3, function()
					flash.Enabled = false
				end)
				for _, manager in r.managers do
					manager.alert(booth.outside.Position)
				end
				local need = 0
				for _, other in mall.booths do
					if other.sign then
						need += 1
					end
				end
				if r.photoCount >= need then
					awardStamp(r, "photos", "Stamp: photos. There are four of you on the strip. You came in alone.")
				else
					toast(nil, string.format("%s had a photo taken (%d of %d). The flash was very bright.", player.DisplayName, r.photoCount, need))
				end
			end
		end)
	end

	-- Bonus job: lost property
	for _, item in mall.lostItems do
		on(item.prompt, function(player: Player)
			if not active(player) then
				return
			end
			if r.carrying[player] then
				toast(player, "Your hands are full. Finish with what you are carrying first.")
				return
			end
			r.carrying[player] = item
			item.part.Transparency = 1
			item.prompt.Enabled = false
			player:SetAttribute("Carrying", item.name)
			toast(player, "You picked up the " .. item.name .. ". Take it to Lost & Found if it is the one they want.")
		end)
	end

	-- Returns: carry each parcel from the atrium cart to the hatch in its store.
	for _, parcel in mall.parcels do
		on(parcel.prompt, function(player: Player)
			if not active(player) or not open(r, "returns") then
				return
			end
			if r.carrying[player] then
				toast(player, "Your hands are full. Finish with what you are carrying first.")
				return
			end
			r.carrying[player] = parcel
			parcel.part.Transparency = 1
			parcel.prompt.Enabled = false
			player:SetAttribute("Carrying", parcel.name)
			toast(player, string.format("You picked up the %s. Find the store and its returns hatch.", parcel.name))
		end)
	end
	for _, hatch in mall.hatches do
		on(hatch.prompt, function(player: Player)
			if not active(player) or not open(r, "returns") or hatch.done then
				return
			end
			local carried = r.carrying[player]
			if not carried then
				toast(player, "Nothing to return. The parcels are on the cart in the atrium.")
			elseif carried.store == hatch.store then
				r.carrying[player] = nil
				player:SetAttribute("Carrying", "")
				hatch.done = true
				hatch.prompt.Enabled = false
				hatch.light.Color = Color3.fromRGB(110, 255, 150)
				r.returned += 1
				credit(r, player, 1)
				state:SetAttribute("Returns", r.returned)
				toast(nil, string.format("%s returned a parcel to %s. (%d of %d)", player.DisplayName, hatch.store, r.returned, #mall.hatches))
				if r.returned >= #mall.hatches then
					awardStamp(r, "returns", "Stamp: returns. \"No receipt needed. We remember what you bought.\"")
				end
			else
				dropItem(player)
				for _, manager in r.managers do
					manager.alert(hatch.part.Position)
				end
				toast(nil, string.format("%s did not sell the %s. It went back to where it came from, and a manager was paged.", hatch.store, carried.name), "bad")
			end
		end)
	end

	-- The arcade (Chloe's): tokens from the dispenser, then a timing game on each cabinet.
	local dispenser = mall.dispenser
	if dispenser then
		on(dispenser, function(player: Player)
			if not active(player) or not open(r, "arcade") then
				return
			end
			local have = r.arcadeTokens[player] or 0
			if have >= Config.ARCADE.carry then
				toast(player, string.format("You can only carry %d arcade tokens.", Config.ARCADE.carry))
				return
			end
			r.arcadeTokens[player] = have + 1
			player:SetAttribute("ArcadeTokens", have + 1)
			toast(player, "An arcade token, still warm. The cabinets are in ARCADE (OUT OF ORDER).")
		end)
	end
	for _, cabinet in mall.cabinets do
		on(cabinet.prompt, function(player: Player)
			if not active(player) or not open(r, "arcade") or cabinet.done or r.arcadeGames[player] then
				return
			end
			for _, game in r.arcadeGames do
				if game.cabinet == cabinet then
					toast(player, "Somebody is already playing that one.")
					return
				end
			end
			local have = r.arcadeTokens[player] or 0
			if have < 1 then
				toast(player, "INSERT TOKEN. The token dispenser is out in the corridors.")
				return
			end
			r.arcadeTokens[player] = have - 1
			player:SetAttribute("ArcadeTokens", have - 1)
			local now = workspace:GetServerTimeNow()
			local index = table.find(mall.cabinets, cabinet) or 1
			local game = Config.ARCADE.games[(index - 1) % #Config.ARCADE.games + 1]
			r.arcadeGames[player] = { cabinet = cabinet, game = game, hits = 0, started = now, lastHit = 0 }
			sendArcade(player, game, 0)
		end)
	end

	-- Loose change: walk over a coin to pocket it.
	for _, coin in mall.coins do
		coin.Touched:Connect(function(hit: BasePart)
			local character = hit.Parent
			local player = if character and character:IsA("Model") then Players:GetPlayerFromCharacter(character) else nil
			local root = if player then rootOf(player) else nil
			if player and root and coin.Parent and active(player) and (root.Position - coin.Position).Magnitude < 9 then
				coin:Destroy()
				local got = pay(player, Config.REWARD.coin, "LOOSE CHANGE")
				toast(player, string.format("Loose change. (+%d Mall Tokens)", got))
			end
		end)
	end

	-- The dream map: whoever picks the piece up, everyone in the dream collects it.
	local torn = mall.mapSheet
	if torn then
		on(torn.prompt, function(player: Player)
			if not active(player) or not torn.part.Parent then
				return
			end
			torn.part:Destroy()
			toast(nil, string.format("%s found a piece of a map. %s: \"%s\"", player.DisplayName, torn.piece.name, torn.piece.text), "tip")
			for other, value in status do
				if value == "Active" then
					local new, complete = Data.mapPiece(other, torn.piece.id)
					if new then
						local got = pay(other, Config.REWARD.mapPiece, "MAP PIECE")
						local have = other:GetAttribute("MapCount")
						toast(other, string.format("New piece for your dream map: %d of %d. Press M to look. (+%d Mall Tokens)", if type(have) == "number" then have else 0, #Config.MapPieces, got), "good")
					end
					if complete then
						Data.badge(other, "Cartographer")
						local bonus = pay(other, Config.REWARD.mapSet, "THE WHOLE MAP")
						toast(nil, string.format("%s has mapped the whole dream. (+%d Mall Tokens)", other.DisplayName, bonus), "good")
					end
				end
			end
		end)
	end

	-- Staff memos: whoever reads one, everyone in the dream collects it.
	for _, sheet in mall.memos do
		on(sheet.prompt, function(player: Player)
			if not active(player) or not sheet.part.Parent then
				return
			end
			sheet.part:Destroy()
			toast(nil, string.format("%s found a staff memo: \"%s\"", player.DisplayName, sheet.memo.text), "tip")
			for other, value in status do
				if value == "Active" then
					local new, complete = Data.memo(other, sheet.memo.id)
					if new then
						local got = pay(other, Config.REWARD.memo, "STAFF MEMO")
						local have = other:GetAttribute("Memos")
						toast(other, string.format("New memo for your collection: %d of %d. (+%d Mall Tokens)", if type(have) == "number" then have else 0, #Config.Memos, got), "good")
					end
					if complete then
						Data.badge(other, "Archivist")
						local bonus = pay(other, Config.REWARD.memoSet, "EVERY MEMO")
						toast(nil, string.format("%s has read every staff memo. (+%d Mall Tokens)", other.DisplayName, bonus), "good")
					end
				end
			end
		end)
	end

	-- Vending machines: boosts for Mall Tokens. Nothing is charged unless the boost is given.
	for _, machine in mall.vending do
		on(machine.prompt, function(player: Player)
			if not active(player) then
				return
			end
			local item = machine.item
			local level = player:GetAttribute("Battery")
			if item.id == "battery" and type(level) == "number" and level >= 99 then
				toast(player, "Your flashlight is already full.")
				return
			elseif item.id == "coffee" and coffeeUntil[player] then
				toast(player, "You are still buzzing from the last one.")
				return
			elseif item.id == "soda" then
				local fizz = player:GetAttribute("SodaEndsAt")
				if type(fizz) == "number" and fizz > workspace:GetServerTimeNow() then
					toast(player, "The last one has not worn off yet.")
					return
				end
			end
			if not Data.spend(player, item.cost, "vend_" .. item.id) then
				toast(player, string.format("%s costs %d Mall Tokens. You do not have enough.", item.name, item.cost))
				return
			end
			if item.id == "battery" then
				player:SetAttribute("Battery", 100)
				toast(player, "Fresh batteries. Flashlight is full.", "good")
			elseif item.id == "coffee" then
				local ends = workspace:GetServerTimeNow() + Config.COFFEE_SECONDS
				coffeeUntil[player] = ends
				player:SetAttribute("CoffeeEndsAt", ends)
				refreshSpeed(player)
				toast(player, string.format("Night shift coffee. You run faster for %d seconds.", Config.COFFEE_SECONDS), "good")
			elseif item.id == "soda" then
				-- The client does the rest: glowing outlines through walls, and a blur.
				player:SetAttribute("SodaEndsAt", workspace:GetServerTimeNow() + Config.SODA_SECONDS)
				toast(player, string.format("It tastes of a colour. For %d seconds you can see what you are looking for through the walls.", Config.SODA_SECONDS), "good")
			elseif item.id == "toy" then
				toast(nil, string.format("%s wound up a toy. In %d seconds the Night Manager will come to look at it.", player.DisplayName, Config.TOY_DELAY), "pa")
				task.delay(Config.TOY_DELAY, function()
					if round == r and not r.over then
						for _, manager in r.managers do
							manager.alert(machine.part.Position)
						end
					end
				end)
			end
		end)
	end

	-- Lost and Found
	on(mall.lostPrompt, function(player: Player)
		if not active(player) then
			return
		end
		local carried = r.carrying[player]
		if carried then
			if carried.name == r.wanted and not r.bonusDone then
				r.bonusDone = true
				credit(r, player, 1)
				r.carrying[player] = nil
				player:SetAttribute("Carrying", "")
				state:SetAttribute("Wanted", "")
				for other, value in status do
					if value == "Active" then
						pay(other, Config.REWARD.lostItem * r.rewardScale, "LOST PROPERTY")
						local line = Data.collect(other, "lost", carried.name)
						if line then
							toast(other, line, "good")
						end
					end
				end
				toast(nil, string.format("%s returned the %s. Lost & Found pays everyone a finder's fee.", player.DisplayName, carried.name), "good")
				progressTask(player, "lostitem")
			else
				dropItem(player)
				for _, manager in r.managers do
					manager.alert(mall.lostOutside)
				end
				toast(nil, string.format("Lost & Found did not want the %s. It was put back, and the desk bell rang.", carried.name), "bad")
			end
		end
		local freed = 0
		local medic = Data.job(player) == "job_medic"
		for other, value in status do
			if value == "Lost" and other.Character then
				setStatus(other, "Active")
				r.immuneUntil[other] = os.clock() + Config.MANAGER.reviveImmunity * (if medic then Config.JOB.medicSafe else 1)
				teleport(other, mall.lostOutside, 4)
				freed += 1
			end
		end
		if freed > 0 and medic then
			pay(player, Config.JOB.medicFee * freed, "RESCUE FEE")
		end
		if freed > 0 then
			credit(r, player, freed * Config.AWARD.rescue)
			Data.badge(player, "Rescuer")
			progressTask(player, "rescue")
			toast(nil, string.format("%s claimed %d lost shopper%s.", player.DisplayName, freed, if freed == 1 then "" else "s"), "good")
		elseif not carried then
			toast(player, "Nobody is waiting in Lost & Found.")
		end
	end)

	-- Exit
	mall.exitTrigger.Touched:Connect(function(hit: BasePart)
		if round ~= r or r.over or not r.exitOpen then
			return
		end
		local model = hit:FindFirstAncestorOfClass("Model")
		local player = if model then Players:GetPlayerFromCharacter(model) else nil
		local root = if player then rootOf(player) else nil
		if player and root and status[player] == "Active" and (root.Position - mall.exitTrigger.Position).Magnitude < 30 then
			escape(player, r)
		end
	end)

	applyGates(r, Layout.pickClosedGates(mall.layout, rng :: any, Config.CLOSED_GATES - 1), true)

	-- The night shift: one of the players who signed up works this dream instead of shopping in it.
	local assistant: Player? = nil
	if Config.NIGHTSHIFT.enabled and #Players:GetPlayers() >= Config.NIGHTSHIFT.minPlayers then
		local keen: { Player } = {}
		for _, player in Players:GetPlayers() do
			if nightShift[player] and status[player] == "Lobby" then
				table.insert(keen, player)
			end
		end
		if #keen > 0 then
			local pick = keen[rng:NextInteger(1, #keen)]
			if Data.spend(pick, Config.NIGHTSHIFT.cost, "NightShift") then
				assistant = pick
			end
		end
	end
	if assistant then
		r.assistant = assistant
		r.assistantBody = assistant.Character
		r.shiftStart = os.clock()
		r.rewardScale *= Config.NIGHTSHIFT.hazardPay
		nightShift[assistant] = nil
		assistant:SetAttribute("NightShift", false)
		setStatus(assistant, "Manager")
		local x, z = Layout.center(6, 6)
		teleport(assistant, Vector3.new(x, 0, z), 2)
		costume(assistant)
		refreshSpeed(assistant)
		toast(assistant, string.format("You are the Assistant Night Manager. Walk into shoppers to help them to Lost & Found. You can move in %d seconds.", Config.NIGHTSHIFT.headStart), "pa")
	end
	for _, player in Players:GetPlayers() do
		if status[player] == "Lobby" and Config.SITOUT.enabled and player:GetAttribute("SitOut") == true then
			toast(player, "You are sitting this one out. Walk through the doors if you change your mind.")
		elseif status[player] == "Lobby" then
			enterDream(player, r)
			if assistant then
				toast(player, string.format("%s is on shift as Assistant Night Manager. Hazard pay: +%d%% Mall Tokens.", assistant.DisplayName, math.floor((Config.NIGHTSHIFT.hazardPay - 1) * 100 + 0.5)), "bad")
			end
		end
	end
	return r
end

-------------------------------------------------------------------------------
-- Running and finishing a round
-------------------------------------------------------------------------------
-- Returns the reason the round ended, or nil while it is still going.
local function update(r: Round, dt: number): string?
	local now = workspace:GetServerTimeNow()
	payday()
	state:SetAttribute("ManagerPos", r.managers[1].position())
	local second = r.managers[2]
	-- The Assistant Night Manager, when a player is working the shift.
	local assistant = r.assistant
	local assistantRoot = if assistant then rootOf(assistant) else nil
	if assistant and (not assistant.Parent or status[assistant] ~= "Manager" or not assistantRoot) then
		r.assistant = nil
		assistant = nil
	elseif assistant and assistant.Character ~= r.assistantBody then
		-- They reset their character and are back in the lot: the shift is over.
		stripCostume(assistant)
		setStatus(assistant, "Lobby")
		r.assistant = nil
		assistant = nil
	end
	if assistant and assistantRoot then
		refreshSpeed(assistant)
		if os.clock() - r.shiftStart >= Config.NIGHTSHIFT.headStart then
			for other, value in status do
				if value == "Active" and other:GetAttribute("Hidden") ~= true and canTarget(other) then
					local theirs = rootOf(other)
					if theirs and (theirs.Position - assistantRoot.Position).Magnitude <= Config.MANAGER.catchRadius then
						onCaught(other)
						if status[other] ~= "Active" then
							pay(assistant, Config.NIGHTSHIFT.catchTokens, "SHOPPER HELPED")
						end
					end
				end
			end
		end
	end
	state:SetAttribute("ManagerPos2", if second then second.position() elseif assistant and assistantRoot then assistantRoot.Position else nil)
	creep(r, dt)
	watch(r, dt)

	-- Sprinting: running drains stamina, resting refills it. Coffee costs none.
	for _, player in Players:GetPlayers() do
		local level = stamina[player] or 1
		local before = level
		if running(player) and not coffeeUntil[player] then
			local wind = if Data.job(player) == "job_runner" then Config.JOB.stamina else 1
			level = math.max(0, level - dt / (Config.SPRINT.seconds * wind))
			ranAt[player] = now
			train(player, "run")
			if level <= 0 then
				winded[player] = true
			end
		elseif level < 1 and now - (ranAt[player] or 0) >= Config.SPRINT.rest then
			level = math.min(1, level + dt / Config.SPRINT.recover)
			if winded[player] and level >= Config.SPRINT.again then
				winded[player] = nil
			end
		end
		if level ~= before then
			stamina[player] = level
			player:SetAttribute("Stamina", math.floor(level * 100 + 0.5))
		end
		if status[player] ~= "Active" and sprintHeld[player] then
			sprintHeld[player] = nil
		end
		-- Walk speed follows whether they are running right now.
		local fast = running(player)
		if (player:GetAttribute("Running") == true) ~= fast then
			player:SetAttribute("Running", fast)
			refreshSpeed(player)
		end
	end

	-- The Back Rooms: every so often the lights cut out for a few seconds.
	if r.outageEnds > 0 and now >= r.outageEnds then
		backLights(r, true)
		r.outageEnds = 0
		r.outageAt = now + rng:NextNumber(Config.BACKROOMS.outage.every[1], Config.BACKROOMS.outage.every[2])
	elseif r.outageEnds == 0 and now >= r.outageAt then
		backLights(r, false)
		r.outageEnds = now + Config.BACKROOMS.outage.seconds
		toast(nil, "The lights have gone out. They come back. They always come back.", "pa")
	end

	-- Flash flood: rain through the atrium roof, puddles in the corridors, wet players slowed.
	if Config.FLOOD.enabled and r.floodEnds == 0 and now >= r.nextFlood then
		startFlood(r, now)
	elseif r.floodEnds > 0 and now >= r.floodEnds then
		endFlood(r, now, true)
	end
	local half = Config.FLOOD.size / 2
	for _, player in Players:GetPlayers() do
		local root = if status[player] == "Active" then rootOf(player) else nil
		local inPuddle = false
		if root then
			for _, puddle in r.puddles do
				local offset = root.Position - puddle.Position
				if math.abs(offset.X) <= half and math.abs(offset.Z) <= half then
					inPuddle = true
					break
				end
			end
		end
		setWet(player, inPuddle)
	end

	-- Arcade games end when their player is caught or leaves, or lets the clock run out.
	for player, game in r.arcadeGames do
		if status[player] ~= "Active" then
			r.arcadeGames[player] = nil
			if player.Parent then
				net:FireClient(player, "ArcadeEnd", false)
			end
		elseif now - game.started > Config.ARCADE.seconds then
			endArcade(r, player, false)
		end
	end

	-- Coffee wears off, and ends at once for anyone no longer in play.
	for player, ends in coffeeUntil do
		if now >= ends or status[player] ~= "Active" then
			endCoffee(player, status[player] == "Active")
		end
	end

	-- Guide markers: where each unfinished stamp is handed in (never where its
	-- hidden pieces are), and the exit once it is open. The client decides
	-- whether to show them; new players get them by default.
	for i, kind in r.objectives do
		local where: Vector3? = nil
		if not r.stamps[i] then
			if kind == "groceries" then
				local till = r.mall.registers[1].Parent
				where = if till and till:IsA("BasePart") then till.Position else nil
			elseif kind == "security" then
				local desk = r.mall.stampDesk.Parent
				where = if r.unlocked and desk and desk:IsA("BasePart") then desk.Position else r.mall.keypadPos
			elseif kind == "fuses" then
				local box = r.mall.breaker.Parent
				where = if box and box:IsA("BasePart") then box.Position else nil
			elseif kind == "phones" then
				local ringing = r.ringing
				where = if ringing then ringing.part.Position else nil
			elseif kind == "timeclock" then
				for _, clock in r.mall.timeclocks do
					if not r.punched[clock] then
						where = clock.part.Position
						break
					end
				end
			elseif kind == "arcade" then
				-- The dispenser until somebody holds a token or is playing, then the next cabinet.
				local ready = next(r.arcadeGames) ~= nil
				for _, held in r.arcadeTokens do
					ready = ready or held > 0
				end
				state:SetAttribute("ArcadeNeedsToken", not ready)
				if not ready then
					where = r.mall.dispenserPos
				else
					for _, cabinet in r.mall.cabinets do
						if not cabinet.done then
							where = cabinet.part.Position
							break
						end
					end
				end
			elseif kind == "photos" then
				for _, booth in r.mall.booths do
					if booth.sign and not r.photos[booth] then
						where = booth.outside.Position
						break
					end
				end
			elseif kind == "returns" then
				-- The cart, while a parcel is still waiting on it. Finding the stores is the puzzle.
				for _, parcel in r.mall.parcels do
					if parcel.prompt.Enabled then
						where = r.mall.cartPos
						break
					end
				end
			end
		end
		state:SetAttribute("Guide" .. tostring(i), where)
	end
	state:SetAttribute("GuideExit", if r.exitOpen then r.mall.exitTrigger.Position else nil)

	-- The form: a lost shopper whose wait is over walks out of Lost & Found. One
	-- who got out another way keeps the form for next time.
	local formsPending = false
	for player, at in r.releaseAt do
		if status[player] ~= "Lost" then
			r.releaseAt[player] = nil
			player:SetAttribute("ReleaseAt", 0)
		elseif now >= at and player.Character then
			r.releaseAt[player] = nil
			r.formsUsed[player] = (r.formsUsed[player] or 0) + 1
			player:SetAttribute("ReleaseAt", 0)
			setStatus(player, "Active")
			r.immuneUntil[player] = os.clock() + Config.MANAGER.reviveImmunity
			teleport(player, r.mall.spawn, 6)
			toast(nil, player.DisplayName .. "'s form came through. Lost & Found let them go.", "good")
		else
			formsPending = true
		end
	end

	local activeCount, lostCount = 0, 0
	for player, value in status do
		if value == "Active" then
			activeCount += 1
			if player:GetAttribute("FlashOn") then
				local level = player:GetAttribute("Battery")
				local current = if type(level) == "number" then level else 0
				local thrift = if Data.job(player) == "job_electrician" then Config.JOB.battery else 1
				current = math.max(0, current - dt * 100 / Config.BATTERY_SECONDS * r.drainScale * thrift)
				player:SetAttribute("Battery", current)
				if current <= 0 then
					setFlash(player, false)
					toast(player, "Your flashlight died. Find a battery.", "bad")
				end
			end
		elseif value == "Lost" then
			lostCount += 1
		end
	end

	if now >= r.endsAt then
		return "closed"
	end
	if activeCount == 0 then
		if lostCount == 0 then
			-- Nobody is inside. If nobody has come in yet, hold the doors for a bit.
			if next(r.entered) == nil and now - r.startedAt < 30 then
				return nil
			end
			return if r.anyEscaped then "escaped" else "empty"
		end
		if formsPending then
			-- Somebody will be let out shortly: the dream waits for them.
			if r.emptySince then
				r.emptySince = nil
				state:SetAttribute("GraceEndsAt", 0)
			end
		else
			local since = r.emptySince or now
			r.emptySince = since
			state:SetAttribute("GraceEndsAt", since + Config.EMPTY_GRACE)
			if now - since >= Config.EMPTY_GRACE then
				return if r.anyEscaped then "escaped" else "lost"
			end
		end
	else
		if r.emptySince then
			r.emptySince = nil
			state:SetAttribute("GraceEndsAt", 0)
		end
	end

	if now >= r.nextShift then
		r.nextShift = now + rng:NextNumber(Config.SHIFT_MIN, Config.SHIFT_MAX) * r.shiftScale
		shift(r)
	end

	-- Pay phones: one rings at a time, and the ringing carries.
	if open(r, "phones") and #r.mall.phones > 0 then
		local ringing = r.ringing
		if ringing and now >= r.ringEnds then
			r.ringing = nil
			setLamp(ringing, nil)
			ringing.light:SetAttribute("Ringing", false)
			r.nextRing = now + 8
			state:SetAttribute("PhoneHint", "")
			toast(nil, "The phone stopped ringing. Another will.", "pa")
		elseif not ringing and now >= r.nextRing then
			local phone = r.mall.phones[rng:NextInteger(1, #r.mall.phones)]
			r.ringing = phone
			r.ringEnds = now + Config.PHONE_RING_SECONDS
			setLamp(phone, Color3.fromRGB(255, 205, 70))
			phone.light:SetAttribute("Ringing", true)
			state:SetAttribute("PhoneHint", phone.hint)
			for _, manager in r.managers do
				manager.alert(phone.part.Position)
			end
			toast(nil, "A pay phone is ringing near " .. phone.hint .. ".", "pa")
		end
	end

	-- Time clocks: out of time means starting over.
	if r.punchEnds > 0 and now > r.punchEnds and open(r, "timeclock") then
		r.punched = {}
		r.punchEnds = 0
		state:SetAttribute("Punches", 0)
		state:SetAttribute("PunchEndsAt", 0)
		for _, clock in r.mall.timeclocks do
			setLamp(clock, nil)
		end
		toast(nil, "Too slow. The time clocks have reset.", "bad")
	end
	if now >= r.nextAnnouncement then
		r.nextAnnouncement = now + rng:NextNumber(45, 80)
		toast(nil, Config.Announcements[rng:NextInteger(1, #Config.Announcements)], "pa")
	end
	return nil
end

local function finish(r: Round, reason: string)
	r.over = true
	local message = "The dream ends."
	if reason == "error" then
		message = "The dream fell apart. Everyone is back in the lot."
	elseif reason == "closed" then
		message = "The mall is closed. Everyone still inside stays inside."
	elseif reason == "lost" then
		message = "Everyone is in Lost & Found. Nobody came to claim you."
	elseif reason == "escaped" then
		message = "The dream ends. Some of you woke up."
	end
	state:SetAttribute("Phase", "Results")
	state:SetAttribute("Flood", false)
	for _, player in Players:GetPlayers() do
		setWet(player, false)
		sprintHeld[player] = nil
		winded[player] = nil
		stamina[player] = nil
		player:SetAttribute("Stamina", 100)
		player:SetAttribute("Running", false)
		player:SetAttribute("ReleaseAt", 0)
		refreshSpeed(player)
	end
	for player in coffeeUntil do
		endCoffee(player, false)
	end
	state:SetAttribute("GraceEndsAt", 0)
	toast(nil, message, if reason == "escaped" then "good" else "bad")

	-- Somebody woke up: the next dream is one level further down. Nobody did:
	-- back to the ground floor.
	-- Past the last floor there is only the ground floor again.
	depth = if r.anyEscaped and r.depth < Config.DEPTH.max then r.depth + 1 else 0
	local coming = nextDepth()
	state:SetAttribute("Depth", coming)
	if coming > r.depth then
		toast(nil, "Next dream: " .. Config.levelName(coming) .. ".", "pa")
	elseif coming < r.depth then
		toast(nil, "Next dream: back on the " .. string.lower(Config.levelName(coming)) .. ".", "pa")
	end
	-- Nobody woke up below the ground floor: the level can be bought back until the next dream starts.
	if Config.ELEVATOR.enabled and not r.anyEscaped and r.depth > 0 and Config.FORCE_DEPTH < 0 and reason ~= "error" then
		offerElevator(r.depth)
		toast(nil, string.format("The elevator is on its way back up. Anyone can hold it at %s for %d Mall Tokens, in the shop.", Config.levelName(r.depth), r.depth * Config.ELEVATOR.perLevel), "pa")
	end

	-- Employee of the Night: whoever did the most jobs themselves, when at least
	-- two shoppers came into the dream. A tie names everyone on the top score.
	if Config.AWARD.enabled then
		local shoppers = 0
		for _ in r.entered do
			shoppers += 1
		end
		local top = 0
		for _, jobs in r.deeds do
			top = math.max(top, jobs)
		end
		if shoppers >= Config.AWARD.minShoppers and top >= Config.AWARD.minJobs then
			local names: { string } = {}
			local paid = 0
			for _, player in Players:GetPlayers() do
				if r.deeds[player] == top then
					table.insert(names, player.DisplayName)
					paid = Data.reward(player, Config.AWARD.tokens, "EmployeeOfTheNight")
					local earned = Data.award(player)
					if earned then
						toast(player, earned, "good")
					end
				end
			end
			if #names > 0 then
				toast(nil, string.format("Employee of the Night: %s, with %d jobs done. (+%d Mall Tokens)", table.concat(names, " and "), top, paid), "good")
			end
		end
	end

	local stampCount = 0
	for _, done in r.stamps do
		if done then
			stampCount += 1
		end
	end
	for _, player in Players:GetPlayers() do
		local value = status[player]
		if value == "Active" or value == "Lost" or value == "Escaped" then
			-- One event per player per dream, valued by how many stamps the team got.
			Analytics.event(player, "DreamEnded_" .. value, stampCount)
		end
		if value == "Manager" then
			stripCostume(player)
			net:FireClient(player, "Fade", "Your shift is over. You clock out.")
			sendReceipt(player, r, "Manager")
		end
		if value == "Active" or value == "Lost" then
			leaveBooth(player)
			dropItem(player)
			setFlash(player, false)
			pay(player, Config.REWARD.consolation, "FOR YOUR TROUBLE")
			net:FireClient(player, "Fade", "You wake up in your car. Mostly.")
			sendReceipt(player, r, value)
		end
	end
	task.wait(0.8)
	for _, player in Players:GetPlayers() do
		local value = status[player]
		if value == "Active" or value == "Lost" or value == "Manager" then
			teleport(player, lobby.spawn, 6)
		end
		setStatus(player, "Lobby")
	end
	task.wait(1.5)
	for _, manager in r.managers do
		manager.destroy()
	end
	state:SetAttribute("ManagerPos2", nil)
	r.mall.folder:Destroy()
	round = nil
	table.clear(tallies)
	for _, player in Players:GetPlayers() do
		task.spawn(Data.save, player)
	end
end

-------------------------------------------------------------------------------
-- Players
-------------------------------------------------------------------------------
local function refreshLook(player: Player)
	local light = flashlightOf(player)
	if light then
		light.Color = Data.beamColor(player)
	end
	local character = player.Character
	local trail = if character then character:FindFirstChild("CosmeticTrail", true) else nil
	if trail and trail:IsA("Trail") then
		local color = Data.trailColor(player)
		trail.Enabled = color ~= nil
		if color then
			trail.Color = ColorSequence.new(color)
		end
	end
	local label = if character then character:FindFirstChild("TitleText", true) else nil
	if label and label:IsA("TextLabel") then
		label.Text = Data.titleText(player)
		label.TextColor3 = if Data.ownsPass(player, "VIP") then Color3.fromRGB(255, 205, 90) else Color3.fromRGB(230, 230, 230)
	end
end
Data.onChanged(refreshLook)

local function onCharacter(player: Player, character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	local head = character:WaitForChild("Head", 10)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not (root and root:IsA("BasePart") and head and head:IsA("BasePart") and humanoid and humanoid:IsA("Humanoid")) then
		return
	end

	-- Flashlight, held a little in front of the chest so the body does not shadow it.
	local mount = Instance.new("Attachment")
	mount.Name = "FlashlightMount"
	mount.Position = Vector3.new(0, 1.2, -1.4)
	mount.Parent = root
	local light = Instance.new("SpotLight")
	light.Name = "Flashlight"
	light.Face = Enum.NormalId.Front
	light.Angle = 70
	light.Range = 60
	light.Brightness = 3
	light.Shadows = true
	light.Enabled = false
	light.Parent = mount
	player:SetAttribute("FlashOn", false)
	player:SetAttribute("Hidden", false)

	-- Cosmetic trail, visible to other players. Off unless one is equipped.
	local trailTop = Instance.new("Attachment")
	trailTop.Name = "TrailTop"
	trailTop.Position = Vector3.new(0, 0.9, 0.5)
	trailTop.Parent = root
	local trailBottom = Instance.new("Attachment")
	trailBottom.Name = "TrailBottom"
	trailBottom.Position = Vector3.new(0, -0.9, 0.5)
	trailBottom.Parent = root
	local trail = Instance.new("Trail")
	trail.Name = "CosmeticTrail"
	trail.Attachment0 = trailTop
	trail.Attachment1 = trailBottom
	trail.Lifetime = 0.7
	trail.LightEmission = 1
	trail.Transparency = NumberSequence.new(0.25, 1)
	trail.Enabled = false
	trail.Parent = root

	-- Title over the head.
	local board = Instance.new("BillboardGui")
	board.Name = "Title"
	board.Size = UDim2.fromScale(7, 0.9)
	board.StudsOffset = Vector3.new(0, 2.4, 0)
	board.MaxDistance = 60
	board.Adornee = head
	board.Parent = head
	local label = Instance.new("TextLabel")
	label.Name = "TitleText"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Font = Enum.Font.GothamMedium
	label.TextStrokeTransparency = 0.5
	label.Text = ""
	label.Parent = board
	refreshLook(player)

	-- Safety net: a character that is not in a dream but appeared far from the
	-- parking lot (it loaded before the spawn pad did) is put there.
	local where = status[player]
	if (where == nil or where == "Lobby") and (root.Position - lobby.spawn).Magnitude > 400 then
		teleport(player, lobby.spawn, 6)
	end

	humanoid.Died:Connect(function()
		local r = round
		if r and not r.over and status[player] == "Active" then
			loseShopper(player, r, false)
		end
	end)

	-- Anyone who respawns while lost goes back to Lost & Found.
	task.wait(0.2)
	local r = round
	if r and not r.over and status[player] == "Lost" then
		teleport(player, r.mall.lostInside, 5)
	end
end

local function onPlayer(player: Player)
	setStatus(player, "Lobby")
	player:SetAttribute("Battery", 100)
	player.CharacterAdded:Connect(function(character: Model)
		onCharacter(player, character)
	end)
	local existing = player.Character
	if existing then
		task.spawn(onCharacter, player, existing)
	end
	local daily = Data.load(player)
	refreshLook(player)
	player:SetAttribute("Host", isHost(player))
	-- The owner of the game is told how the feedback stands.
	if Config.FEEDBACK.enabled and game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId then
		task.spawn(function()
			local line = Data.feedbackLine()
			task.wait(9)
			if line and player.Parent then
				toast(player, line, "tip")
			end
		end)
	end
	if daily then
		task.delay(4, function()
			if player.Parent then
				toast(player, daily, "good")
			end
		end)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayer, player)
end

Players.PlayerRemoving:Connect(function(player: Player)
	tallies[player] = nil
	bigWins[player] = nil
	feedbackGiven[player] = nil
	lastCall[player] = nil
	callHinted[player] = nil
	nightShift[player] = nil
	leaveBooth(player)
	dropItem(player)
	local r = round
	if r then
		r.entered[player] = nil
		r.sleeperUsed[player] = nil
		r.immuneUntil[player] = nil
		r.codeCooldown[player] = nil
	end
	status[player] = nil
	lastAction[player] = nil
	lastScare[player] = nil
	scaredAt[player] = nil
	coffeeUntil[player] = nil
	wet[player] = nil
	sprintHeld[player] = nil
	stamina[player] = nil
	winded[player] = nil
	ranAt[player] = nil
	Data.unload(player)
end)

-- Walking into the mall doors joins a dream that is already running.
lobby.doors.Triggered:Connect(function(player: Player)
	local r = round
	local root = rootOf(player)
	local doorPart = lobby.doors.Parent
	if not (root and doorPart and doorPart:IsA("BasePart") and (root.Position - doorPart.Position).Magnitude <= lobby.doors.MaxActivationDistance + 8) then
		return
	end
	if not r or r.over then
		toast(player, "The doors are locked. Wait for the next dream.")
		return
	end
	if status[player] ~= "Lobby" then
		return
	end
	if r.entered[player] then
		toast(player, "You already left this dream. Wait for the next one.")
		return
	end
	if r.endsAt - workspace:GetServerTimeNow() < Config.LATE_JOIN_CUTOFF then
		toast(player, "The mall is about to close. Wait for the next dream.")
		return
	end
	enterDream(player, r)
end)

-------------------------------------------------------------------------------
-- Requests from clients. Everything is validated; nothing here trusts the client.
-------------------------------------------------------------------------------
-------------------------------------------------------------------------------
-- Studio test tools. The client shows a TEST panel when the game runs in
-- Roblox Studio, and these only ever work there: in a published game the
-- server ignores them, whatever a client sends.
-------------------------------------------------------------------------------
state:SetAttribute("Studio", RunService:IsStudio())
local skipIntermission = false
local PUZZLE_SETS: { { string } } = { {}, { "groceries", "security", "fuses" }, { "phones", "timeclock", "returns" }, { "arcade", "returns", "phones" }, { "photos", "fuses", "timeclock" } }
local puzzleSet = 1
local function testTool(player: Player, tool: string)
	if not RunService:IsStudio() then
		return
	end
	local r = round
	local inDream = r ~= nil and not r.over
	if tool == "skip" then
		skipIntermission = true
		toast(player, "TEST: the doors open now.")
	elseif tool == "tokens" then
		toast(player, string.format("TEST: +%d Mall Tokens.", Data.reward(player, 500)))
	elseif tool == "deeper" then
		depth = (depth + 1) % (Config.DEPTH.max + 1)
		state:SetAttribute("Depth", nextDepth())
		toast(player, "TEST: the next dream is on the " .. string.lower(Config.levelName(depth)) .. ".")
	elseif tool == "modifier" then
		local ids = { "" }
		for _, m in Config.Modifiers do
			table.insert(ids, m.id)
		end
		local at = table.find(ids, Config.FORCE_MODIFIER) or 1
		Config.FORCE_MODIFIER = ids[at % #ids + 1]
		toast(player, "TEST: next dream's modifier is " .. (if Config.FORCE_MODIFIER == "" then "random" else Config.FORCE_MODIFIER) .. ".")
	elseif tool == "puzzles" then
		puzzleSet = puzzleSet % #PUZZLE_SETS + 1
		Config.FORCE_OBJECTIVES = PUZZLE_SETS[puzzleSet]
		toast(player, "TEST: next dream's puzzles are " .. (if puzzleSet == 1 then "random" else table.concat(PUZZLE_SETS[puzzleSet], ", ")) .. ".")
	elseif not (r and inDream) then
		toast(player, "TEST: that one only works inside a dream.")
	elseif tool == "stamp" then
		for i, kind in r.objectives do
			if not r.stamps[i] then
				awardStamp(r, kind, "TEST: stamped " .. kind .. ".")
				break
			end
		end
	elseif tool == "manager" then
		local root = rootOf(player)
		if root then
			for _, manager in r.managers do
				manager.alert(root.Position)
			end
			toast(player, "TEST: the Night Manager is on its way to you.")
		end
	elseif tool == "caught" then
		if status[player] == "Active" then
			onCaught(player)
		end
	elseif tool == "flood" then
		r.nextFlood = 0
		toast(player, "TEST: the roof starts leaking.")
	elseif tool == "close" then
		r.endsAt = math.min(r.endsAt, workspace:GetServerTimeNow() + 10)
		state:SetAttribute("EndsAt", r.endsAt)
		toast(player, "TEST: the mall closes in 10 seconds.")
	end
end

net.OnServerEvent:Connect(function(player: Player, kind: unknown, arg: unknown)
	if type(kind) ~= "string" then
		return
	end
	local now = os.clock()
	if now - (lastAction[player] or 0) < 0.12 then
		return
	end
	lastAction[player] = now

	if kind == "Flash" then
		local light = flashlightOf(player)
		if not light or player:GetAttribute("Hidden") or status[player] == "Manager" then
			return
		end
		local turnOn = not light.Enabled
		local level = player:GetAttribute("Battery")
		if turnOn and status[player] == "Active" and type(level) == "number" and level <= 0 then
			toast(player, "The battery is dead. Find another.", "bad")
			return
		end
		setFlash(player, turnOn)
		if turnOn and status[player] == "Active" then
			train(player, "light")
		end
	elseif kind == "Revive" then
		useRevive(player)
	elseif kind == "ReviveTokens" then
		toast(player, Data.buyReviveWithTokens(player))
	elseif kind == "Scare" then
		sendScare(player)
	elseif kind == "Call" then
		callOut(player)
	elseif kind == "WakeAll" then
		wakeEveryone(player, false)
	elseif kind == "HoldElevator" then
		holdElevator(player)
	elseif kind == "NewsSeen" then
		Data.readNews(player)
	elseif kind == "SitOut" then
		-- Asked for out in the lot; it holds until they ask to join in again.
		if Config.SITOUT.enabled and status[player] == "Lobby" then
			local out = player:GetAttribute("SitOut") ~= true
			player:SetAttribute("SitOut", out)
			toast(player, if out then "You will stay out here when the doors open. Walk through them if you change your mind." else "You are back in: you go in with everyone else when the doors open.")
		end
	elseif kind == "HostSpecial" then
		-- The host steps through the specials: the usual draw, then each in turn.
		local host = isHost(player)
		player:SetAttribute("Host", host)
		if host then
			local ids = { "" }
			for _, m in Config.Modifiers do
				table.insert(ids, m.id)
			end
			hostSpecial = ids[(table.find(ids, hostSpecial) or 1) % #ids + 1]
			local name = "the usual draw"
			for _, m in Config.Modifiers do
				if m.id == hostSpecial then
					name = if m.name == "" then "Regular Hours" else m.name
				end
			end
			state:SetAttribute("HostSpecial", if hostSpecial == "" then "" else name)
			toast(nil, string.format("The host has set tonight's special: %s. It starts with the next dream.", name), "pa")
		end
	elseif kind == "Feedback" then
		-- One answer per player per dream.
		if Config.FEEDBACK.enabled and feedbackGiven[player] ~= dreamsRun and Data.feedback(arg) then
			feedbackGiven[player] = dreamsRun
			Analytics.event(player, "Feedback_" .. tostring(arg), depth)
		end
	elseif kind == "Scratched" then
		local won = bigWins[player]
		bigWins[player] = nil
		if won then
			toast(nil, string.format("%s scratched a card: %s!", player.DisplayName, won), "good")
		end
	elseif kind == "NightShift" then
		signUp(player)
	elseif kind == "ScareBuy" then
		toast(player, Data.buyScare(player))
	elseif kind == "ScareToggle" then
		toast(player, Data.toggleScares(player))
	elseif kind == "Map" and type(arg) == "boolean" then
		holdMap(player, arg)
	elseif kind == "Sprint" and type(arg) == "boolean" then
		-- Holding or letting go of the run key. The dream's update loop does the rest.
		sprintHeld[player] = if arg and status[player] == "Active" then true else nil
	elseif kind == "ArcadeHit" and type(arg) == "boolean" then
		arcadeHit(player, arg)
	elseif kind == "Debug" and type(arg) == "string" then
		testTool(player, arg)
	elseif type(arg) == "string" and #arg <= 40 then
		if kind == "Code" then
			submitCode(player, arg)
		elseif kind == "Buy" then
			toast(player, Data.buyCosmetic(player, arg))
		elseif kind == "Deal" then
			toast(player, Data.buyDeal(player, arg))
		elseif kind == "Equip" then
			-- A job is chosen for the whole dream, out in the lot.
			if string.sub(arg, 1, 4) == "job_" and (status[player] == "Active" or status[player] == "Lost") then
				toast(player, "Jobs are picked in the parking lot, before the doors open.")
			else
				Data.equip(player, arg)
			end
		elseif kind == "Promo" then
			toast(player, Data.redeem(player, arg))
		elseif kind == "Product" then
			local problem = Data.promptProduct(player, arg)
			if problem then
				toast(player, problem)
			end
		elseif kind == "Pass" then
			local problem = Data.promptPass(player, arg)
			if problem then
				toast(player, problem)
			end
		end
	end
end)

-- Keep the "most escapes" board on the front of the mall up to date.
task.spawn(function()
	while true do
		lobby.board.Text = Data.topEscapes()
		lobby.weekBoard.Text = Data.topDepths()
		task.wait(Config.LEADERBOARD_REFRESH)
	end
end)

-------------------------------------------------------------------------------
-- The loop: intermission in the parking lot, then a dream, forever.
-------------------------------------------------------------------------------
-- A script error must not stop the mall: it is logged (and shown on the HUD in
-- Studio), the dream is closed down, and the loop carries on.
local function report(problem: unknown): string
	local text = "[Evermall] " .. tostring(problem) .. "\n" .. debug.traceback()
	warn(text)
	state:SetAttribute("LastError", string.sub(tostring(problem), 1, 240))
	return text
end
-- Close a dream down by hand when finish() itself failed.
local function abandon(r: Round)
	r.over = true
	round = nil
	table.clear(tallies)
	for _, manager in r.managers do
		pcall(manager.destroy)
	end
	pcall(function()
		r.mall.folder:Destroy()
	end)
	for _, player in Players:GetPlayers() do
		setStatus(player, "Lobby")
		pcall(function()
			player:LoadCharacterAsync()
		end)
	end
end

while true do
	state:SetAttribute("Phase", "Intermission")
	lobby.doors.Enabled = false
	lobby.status.Text = "WAITING FOR SHOPPERS"
	while #Players:GetPlayers() == 0 do
		task.wait(1)
	end

	local opensAt = workspace:GetServerTimeNow() + Config.INTERMISSION
	state:SetAttribute("EndsAt", opensAt)
	while workspace:GetServerTimeNow() < opensAt and not skipIntermission do
		state:SetAttribute("Depth", nextDepth())
		lobby.status.Text = string.format("%sDOORS OPEN IN %d", if nextDepth() > 0 then Config.levelName(nextDepth()) .. " · " else "", math.max(0, math.ceil(opensAt - workspace:GetServerTimeNow())))
		payday()
		task.wait(0.5)
	end

	skipIntermission = false

	-- If everybody out here has asked to sit out, there is nobody to open for.
	if Config.SITOUT.enabled and #Players:GetPlayers() > 0 then
		local going = 0
		for _, player in Players:GetPlayers() do
			if player:GetAttribute("SitOut") ~= true then
				going += 1
			end
		end
		if going == 0 then
			lobby.status.Text = "EVERYONE IS SITTING OUT"
			task.wait(2)
			continue
		end
	end

	if #Players:GetPlayers() > 0 then
		local started, r = xpcall(startRound, report)
		if not started or type(r) ~= "table" then
			-- The dream could not be built. Clear up whatever was made and try again.
			local broken = round
			if broken then
				abandon(broken)
			end
			lobby.status.Text = "CLOSED FOR REPAIRS"
			task.wait(6)
			continue
		end
		lobby.status.Text = "DREAM IN PROGRESS · WALK IN TO JOIN"
		lobby.doors.Enabled = true
		local reason: string? = nil
		while reason == nil do
			task.wait(0.25)
			local fine, result = xpcall(update, report, r, 0.25)
			if not fine then
				reason = "error"
			elseif type(result) == "string" then
				reason = result
			end
		end
		lobby.doors.Enabled = false
		lobby.status.Text = "CLOSED FOR CLEANING"
		local ending: string = reason or "empty"
		if not xpcall(finish, report, r, ending) then
			abandon(r)
		end
		task.wait(6)
	end
end

--!strict
-- Saved player data and everything that touches Robux: game passes, developer
-- products, Mall Tokens and cosmetics. All purchases are validated here, on the
-- server. The client only ever asks.

local BadgeService = game:GetService("BadgeService")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Analytics = require(script.Parent:WaitForChild("Analytics"))

local Data = {}

export type Profile = {
	tokens: number,
	revives: number,
	owned: { [string]: boolean },
	beam: string,
	title: string,
	trail: string,
	job: string, -- the job in use, one of Config.Jobs
	collected: { [string]: { [string]: boolean } }, -- collection id -> entries filled in
	endings: number, -- times woken up from the last floor
	weekId: number, -- the week the two below belong to
	weekBest: number, -- deepest level woken up from that week
	weekWakes: number, -- wake-ups from that level that week
	escapes: number,
	dreams: number,
	deepest: number,
	lastDay: number,
	streak: number,
	receipts: { string },
	codes: { [string]: boolean },
	memos: { [string]: boolean },
	maps: { [string]: boolean },
	scares: number, -- jump scares in the pocket
	seasonId: number, -- the Rewards Club season these points belong to
	seasonPoints: number, -- Club Points earned this season
	seasonGold: boolean, -- bought this season's Gold Card
	wakeAll: number, -- Wake Everyone charges not yet used
	starter: boolean, -- bought the Welcome Pack
	noScares: boolean, -- true once the player has switched scares from teammates off
	funnel: number, -- highest onboarding step already reported
	trained: { [string]: boolean }, -- staff training steps done (see Config.TRAINING)
	news: number, -- the last what's-new notice this player has put away (see Config.NEWS)
	awards: number, -- times named Employee of the Night
	payDay: number, -- the UTC day the two below belong to
	paySeconds: number, -- time in the game that day
	payClaimed: number, -- pay packets handed over that day
	dealDay: number, -- the UTC day this player last bought the daily deal (see Config.DEAL)
	taskDay: number,
	taskProgress: { [string]: number },
	taskClaimed: { [string]: boolean },
}

local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DATASTORE)
	end)
	if ok then
		store = result
	else
		warn("[Evermall] DataStore unavailable, progress will not save this session:", result)
	end
end

local board: OrderedDataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetOrderedDataStore(Config.LEADERBOARD_STORE)
	end)
	if ok then
		board = result
	end
end

-- One board per week for the deepest wake-ups (Config.DEPTH_BOARD_STORE).
local weekBoards: { [number]: OrderedDataStore } = {}
local function weekBoard(week: number): OrderedDataStore?
	local found = weekBoards[week]
	if found then
		return found
	end
	local ok, result = pcall(function()
		return DataStoreService:GetOrderedDataStore(Config.DEPTH_BOARD_STORE .. "_" .. tostring(week))
	end)
	if ok then
		weekBoards[week] = result
		return result
	end
	return nil
end

local profiles: { [Player]: Profile } = {}
local groupMember: { [Player]: boolean } = {}
local loadedFromStore: { [Player]: boolean } = {}
local passCache: { [Player]: { [string]: boolean } } = {}
local onChanged: { (player: Player) -> () } = {}
local onPurchase: { (player: Player, key: string) -> () } = {}

local function defaultProfile(): Profile
	return {
		tokens = 0,
		revives = Config.STARTING_REVIVES,
		owned = { beam_classic = true, title_shopper = true, trail_none = true, job_shopper = true },
		job = "job_shopper",
		collected = {},
		endings = 0,
		weekId = 0,
		weekBest = 0,
		weekWakes = 0,
		beam = "beam_classic",
		title = "title_shopper",
		trail = "trail_none",
		escapes = 0,
		dreams = 0,
		deepest = 0,
		lastDay = 0,
		streak = 0,
		receipts = {},
		codes = {},
		memos = {},
		maps = {},
		scares = 0,
		seasonId = Config.SEASON.id,
		seasonPoints = 0,
		seasonGold = false,
		wakeAll = 0,
		starter = false,
		noScares = false,
		funnel = 0,
		trained = {},
		news = 0,
		awards = 0,
		payDay = 0,
		paySeconds = 0,
		payClaimed = 0,
		dealDay = 0,
		taskDay = 0,
		taskProgress = {},
		taskClaimed = {},
	}
end

local function sanitize(raw: any): Profile
	local p = defaultProfile()
	if type(raw) ~= "table" then
		return p
	end
	if type(raw.taskProgress) == "table" then
		for id, value in raw.taskProgress do
			if type(id) == "string" and type(value) == "number" then
				p.taskProgress[id] = value
			end
		end
	end
	if type(raw.taskClaimed) == "table" then
		for id, done in raw.taskClaimed do
			if type(id) == "string" and done == true then
				p.taskClaimed[id] = true
			end
		end
	end
	for _, field in { "tokens", "revives", "escapes", "dreams", "deepest", "lastDay", "streak", "funnel", "taskDay", "scares", "seasonId", "seasonPoints", "wakeAll", "endings", "weekId", "weekBest", "weekWakes", "payDay", "paySeconds", "payClaimed", "news", "awards", "dealDay" } do
		if type(raw[field]) == "number" then
			(p :: any)[field] = math.max(0, math.floor(raw[field]))
		end
	end
	if type(raw.noScares) == "boolean" then
		p.noScares = raw.noScares
	end
	p.seasonGold = raw.seasonGold == true
	p.starter = raw.starter == true
	if type(raw.seasonId) ~= "number" then
		p.seasonId = Config.SEASON.id -- a profile from before the Rewards Club joins the current season
	end
	if type(raw.owned) == "table" then
		for id, has in raw.owned do
			if type(id) == "string" and has == true then
				p.owned[id] = true
			end
		end
	end
	if type(raw.beam) == "string" then
		p.beam = raw.beam
	end
	if type(raw.title) == "string" then
		p.title = raw.title
	end
	if type(raw.trail) == "string" then
		p.trail = raw.trail
	end
	if type(raw.job) == "string" and p.owned[raw.job] then
		p.job = raw.job
	end
	if type(raw.collected) == "table" then
		for id, set in raw.collected do
			if type(id) == "string" and type(set) == "table" then
				local kept: { [string]: boolean } = {}
				for entry, has in set do
					if type(entry) == "string" and has == true then
						kept[entry] = true
					end
				end
				p.collected[id] = kept
			end
		end
	end
	if type(raw.trained) == "table" then
		for id, done in raw.trained do
			if type(id) == "string" and done == true then
				p.trained[id] = true
			end
		end
	end
	if type(raw.codes) == "table" then
		for code, used in raw.codes do
			if type(code) == "string" and used == true then
				p.codes[code] = true
			end
		end
	end
	if type(raw.maps) == "table" then
		for id, found in raw.maps do
			if type(id) == "string" and found == true then
				p.maps[id] = true
			end
		end
	end
	if type(raw.memos) == "table" then
		for id, found in raw.memos do
			if type(id) == "string" and found == true then
				p.memos[id] = true
			end
		end
	end
	if type(raw.receipts) == "table" then
		for _, id in raw.receipts do
			if type(id) == "string" then
				table.insert(p.receipts, id)
			end
		end
	end
	return p
end

-- The three tasks for a given day. Seeded by the day, so every server agrees.
function Data.todaysTasks(day: number): { Config.DailyTask }
	local pool = table.clone(Config.DailyTasks)
	local picked: { Config.DailyTask } = {}
	local seed = day % 2147483647 + 1
	for _ = 1, math.min(3, #pool) do
		seed = (seed * 48271) % 2147483647
		local job = table.remove(pool, seed % #pool + 1)
		if job then
			table.insert(picked, job)
		end
	end
	return picked
end

function Data.get(player: Player): Profile?
	return profiles[player]
end

function Data.onChanged(callback: (player: Player) -> ())
	table.insert(onChanged, callback)
end

function Data.ownsPass(player: Player, key: string): boolean
	local cache = passCache[player]
	return cache ~= nil and cache[key] == true
end

-- Fill in one entry of a collection. Pays the entry's tokens the first time,
-- and the set's reward when that entry completes it. Returns a line for the
-- player when the entry was new to them.
function Data.collect(player: Player, id: string, entry: string): string?
	local profile = profiles[player]
	if not profile or not Config.COLLECTIONS_ENABLED then
		return nil
	end
	for _, collection in Config.Collections do
		if collection.id == id and table.find(collection.entries, entry) then
			local set = profile.collected[id] or {}
			if set[entry] then
				return nil
			end
			set[entry] = true
			profile.collected[id] = set
			local have = 0
			for _, name in collection.entries do
				if set[name] then
					have += 1
				end
			end
			profile.tokens += collection.each
			Analytics.earned(player, collection.each, profile.tokens, "Collection", id)
			local line = string.format("%s: %s (%d of %d). +%d Mall Tokens.", collection.name, entry, have, #collection.entries, collection.each)
			if have == #collection.entries then
				profile.tokens += collection.tokens
				profile.owned[collection.item] = true
				Analytics.earned(player, collection.tokens, profile.tokens, "Collection", id .. " complete")
				line = string.format("%s complete: %d Mall Tokens and %s.", collection.name, collection.tokens + collection.each, Config.cosmeticName(collection.item))
			end
			Data.sync(player)
			return line
		end
	end
	return nil
end

-- A scratch card. `draws` are numbers from 0 up to 1, one per draw; the best
-- prize among them is handed over. Returns what the card says and how good it
-- is (1 is the best prize on the list).
function Data.scratch(player: Player, draws: { number }): (string?, number)
	local profile = profiles[player]
	local prizes = Config.SCRATCH.prizes
	if not profile or #draws == 0 then
		return nil, #prizes
	end
	local best = #prizes
	for _, draw in draws do
		local upTo = 0
		for i, prize in prizes do
			upTo += prize.odds
			if draw * 1000 < upTo then
				best = math.min(best, i)
				break
			end
		end
	end
	local prize = prizes[best]
	local text = prize.text
	local tokens = prize.tokens
	if prize.item then
		if profile.owned[prize.item] then
			text = string.format("%d MALL TOKENS", tokens)
		else
			profile.owned[prize.item] = true
			tokens = 0
		end
	end
	if prize.scares > 0 and not Config.SCARE.enabled then
		-- Scares are switched off: the card pays the next prize down instead.
		local instead = prizes[best + 1] or prize
		text = instead.text
		tokens = instead.tokens
	else
		profile.scares += prize.scares
	end
	profile.revives += prize.revives
	if tokens > 0 then
		-- Paid exactly as printed: no membership or friends multiplier on a card.
		profile.tokens += tokens
		Analytics.earned(player, tokens, profile.tokens, "ScratchCard", prize.id)
	end
	Data.sync(player)
	return text, best
end

-- One-tap feedback: a count per answer, kept in a store of its own. It is read
-- the first time it is needed, and each answer is added to the stored count
-- in the background, so servers add to one another's totals.
local feedbackStore: DataStore? = nil
local feedbackCounts: { [string]: number } = {}
local feedbackRead = false
local function readFeedback()
	if feedbackRead then
		return
	end
	feedbackRead = true
	local ok, result = pcall(function()
		feedbackStore = DataStoreService:GetDataStore(Config.FEEDBACK.store)
		return (feedbackStore :: DataStore):GetAsync("counts")
	end)
	if ok and type(result) == "table" then
		for _, choice in Config.FEEDBACK.choices do
			local n = result[choice.id]
			feedbackCounts[choice.id] = (feedbackCounts[choice.id] or 0) + (if type(n) == "number" then n else 0)
		end
	end
end
-- Count an answer. False when `id` is not one of the answers.
function Data.feedback(id: any): boolean
	local known = false
	for _, choice in Config.FEEDBACK.choices do
		known = known or choice.id == id
	end
	if not known then
		return false
	end
	feedbackCounts[id] = (feedbackCounts[id] or 0) + 1
	task.spawn(function()
		readFeedback()
		local target = feedbackStore
		if target then
			pcall(function()
				target:UpdateAsync("counts", function(old: any)
					local counts = if type(old) == "table" then old else {}
					counts[id] = (if type(counts[id]) == "number" then counts[id] else 0) + 1
					return counts
				end)
			end)
		end
	end)
	return true
end
-- The count so far as one line, or nil while there are no answers.
function Data.feedbackLine(): string?
	readFeedback()
	local parts: { string } = {}
	local total = 0
	for _, choice in Config.FEEDBACK.choices do
		local n = feedbackCounts[choice.id] or 0
		total += n
		table.insert(parts, string.format("%s %d", choice.text, n))
	end
	return if total > 0 then "Tester feedback so far: " .. table.concat(parts, "  ·  ") else nil
end

-- Named Employee of the Night. Returns a line to show when that earned the title.
function Data.award(player: Player): string?
	local profile = profiles[player]
	if not profile then
		return nil
	end
	profile.awards += 1
	local line: string? = nil
	for _, title in Config.Titles do
		if title.id == Config.AWARD.title and profile.awards >= title.need and not profile.owned[title.id] then
			profile.owned[title.id] = true
			line = string.format("Employee of the Night %d times: the %s title is yours.", profile.awards, title.name)
		end
	end
	Data.sync(player)
	return line
end

-- The player has put the what's-new notice away.
function Data.readNews(player: Player)
	local profile = profiles[player]
	if profile and profile.news ~= Config.NEWS.id then
		profile.news = Config.NEWS.id
		Data.sync(player)
	end
end

-- Staff training: tick a step off. Returns the step when it was still to do
-- (the caller pays it), and whether that was the last one.
function Data.train(player: Player, id: string): (Config.TrainingStep?, boolean)
	local profile = profiles[player]
	if not profile or not Config.TRAINING.enabled or profile.trained[id] then
		return nil, false
	end
	local found: Config.TrainingStep? = nil
	local left = 0
	for _, step in Config.TRAINING.steps do
		if step.id == id then
			found = step
		elseif not profile.trained[step.id] then
			left += 1
		end
	end
	if not found then
		return nil, false
	end
	profile.trained[id] = true
	if left == 0 then
		profile.owned[Config.TRAINING.title] = true
	end
	Data.sync(player)
	return found, left == 0
end

-- Payday. Time in the game is banked into today's total whenever it is looked
-- at; `clockedIn` is when that last happened for each player.
local clockedIn: { [Player]: number } = {}
-- Returns the next pay packet, if there is one left today, and whether the day turned.
local function bankPay(player: Player, profile: Profile): (Config.PayPacket?, boolean)
	if not Config.PAYDAY.enabled then
		return nil, false
	end
	local now = os.clock()
	local today = math.floor(os.time() / 86400)
	local turned = profile.payDay ~= today
	if turned then
		profile.payDay = today
		profile.paySeconds = 0
		profile.payClaimed = 0
	else
		profile.paySeconds += math.max(0, now - (clockedIn[player] or now))
	end
	clockedIn[player] = now
	return Config.PAYDAY.packets[profile.payClaimed + 1], turned
end
-- Called every couple of seconds for every player. Hands over a pay packet once
-- its minutes are up and returns the line to show.
function Data.payday(player: Player): string?
	local profile = profiles[player]
	if not profile then
		return nil
	end
	local packet, turned = bankPay(player, profile)
	if not packet or profile.paySeconds < packet.minutes * 60 then
		if turned then
			Data.sync(player)
		end
		return nil
	end
	profile.payClaimed += 1
	profile.revives += packet.revives
	local got = Data.reward(player, packet.tokens, Enum.AnalyticsEconomyTransactionType.TimedReward.Name)
	local after = Config.PAYDAY.packets[profile.payClaimed + 1]
	return string.format(
		"Payday: %d minutes on the clock today. +%d Mall Tokens%s. %s",
		packet.minutes,
		got,
		if packet.revives > 0 then " and a Wake-Up Token" else "",
		if after then string.format("Next pay packet at %d minutes.", after.minutes) else "That is all of today's pay."
	)
end

-- The job in use, or the plain one while jobs are switched off.
function Data.job(player: Player): string
	local profile = profiles[player]
	return if profile and Config.JOB.enabled then profile.job else "job_shopper"
end

function Data.beamColor(player: Player): Color3
	local profile = profiles[player]
	if profile then
		for _, beam in Config.Beams do
			if beam.id == profile.beam then
				return beam.color
			end
		end
	end
	return Config.Beams[1].color
end

-- The equipped trail's colour, or nil when the player has no trail on.
function Data.trailColor(player: Player): Color3?
	local profile = profiles[player]
	if profile and profile.trail ~= "trail_none" then
		for _, trail in Config.Trails do
			if trail.id == profile.trail then
				return trail.color
			end
		end
	end
	return nil
end

function Data.titleText(player: Player): string
	local profile = profiles[player]
	if profile then
		for _, title in Config.Titles do
			if title.id == profile.title then
				return title.name
			end
		end
	end
	return Config.Titles[1].name
end

-- Publish the profile to the client through attributes, and to the leaderboard.
-- The Rewards Club. A profile left over from an earlier season starts again at
-- tier 0 without its Gold Card the first time it is looked at.
local function seasonProfile(profile: Profile): Profile
	if profile.seasonId ~= Config.SEASON.id then
		profile.seasonId = Config.SEASON.id
		profile.seasonPoints = 0
		profile.seasonGold = false
	end
	return profile
end
local function seasonTier(profile: Profile): number
	return math.min(Config.SEASON.tiers, math.floor(profile.seasonPoints / Config.SEASON.perTier))
end
function Data.season(player: Player): { tier: number, into: number, gold: boolean }
	local profile = profiles[player]
	if not profile then
		return { tier = 0, into = 0, gold = false }
	end
	seasonProfile(profile)
	local tier = seasonTier(profile)
	local into = if tier >= Config.SEASON.tiers then 0 else profile.seasonPoints - tier * Config.SEASON.perTier
	return { tier = tier, into = into, gold = profile.seasonGold }
end
local function grantSeason(player: Player, profile: Profile, tier: number, gold: boolean)
	local reward = Config.seasonReward(tier, gold)
	profile.tokens += reward.tokens
	profile.revives += reward.revives
	profile.scares += reward.scares
	if reward.item then
		profile.owned[reward.item] = true
	end
	Analytics.earned(player, reward.tokens, profile.tokens, "Season", string.format("%s tier %d", if gold then "gold" else "free", tier))
end
-- Add Club Points. Returns one line per reward paid, for the player to be told.
function Data.seasonPoints(player: Player, amount: number): { string }
	local told: { string } = {}
	local profile = profiles[player]
	if not Config.SEASON.enabled or not profile or amount <= 0 then
		return told
	end
	seasonProfile(profile)
	local before = seasonTier(profile)
	profile.seasonPoints = math.min(Config.SEASON.tiers * Config.SEASON.perTier, profile.seasonPoints + amount)
	for tier = before + 1, seasonTier(profile) do
		grantSeason(player, profile, tier, false)
		table.insert(told, string.format("Rewards Club tier %d: %s.", tier, Config.seasonRewardText(Config.seasonReward(tier, false))))
		if profile.seasonGold then
			grantSeason(player, profile, tier, true)
			table.insert(told, string.format("Gold row, tier %d: %s.", tier, Config.seasonRewardText(Config.seasonReward(tier, true))))
		end
	end
	if #told > 0 then
		Analytics.event(player, "SeasonTier", seasonTier(profile))
	end
	Data.sync(player)
	return told
end

function Data.sync(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	player:SetAttribute("Tokens", profile.tokens)
	player:SetAttribute("Revives", profile.revives)
	player:SetAttribute("Scares", profile.scares)
	local club = Data.season(player)
	player:SetAttribute("SeasonTier", club.tier)
	player:SetAttribute("SeasonInto", club.into)
	player:SetAttribute("SeasonGold", club.gold)
	player:SetAttribute("WakeAll", profile.wakeAll)
	player:SetAttribute("Starter", profile.starter)
	player:SetAttribute("ScaresOff", profile.noScares)
	player:SetAttribute("Escapes", profile.escapes)
	player:SetAttribute("Dreams", profile.dreams)
	player:SetAttribute("Deepest", profile.deepest)
	local memoCount = 0
	for _, memo in Config.Memos do
		if profile.memos[memo.id] then
			memoCount += 1
		end
	end
	player:SetAttribute("Memos", memoCount)
	local found: { string } = {}
	for _, piece in Config.MapPieces do
		if profile.maps[piece.id] then
			table.insert(found, piece.id)
		end
	end
	player:SetAttribute("MapCount", #found)
	player:SetAttribute("Maps", table.concat(found, ","))
	player:SetAttribute("Beam", profile.beam)
	player:SetAttribute("Title", profile.title)
	player:SetAttribute("Trail", profile.trail)
	player:SetAttribute("Job", profile.job)
	player:SetAttribute("Endings", profile.endings)
	player:SetAttribute("News", profile.news)
	player:SetAttribute("Awards", profile.awards)
	-- Staff training: the steps done, in order, joined by ",".
	local trained: { string } = {}
	for _, step in Config.TRAINING.steps do
		if profile.trained[step.id] then
			table.insert(trained, step.id)
		end
	end
	player:SetAttribute("Training", table.concat(trained, ","))
	-- Payday: packets handed over today, and the server time the next one is due
	-- (0 when there is none). Rewritten only when it moves, to keep it quiet.
	local packet = bankPay(player, profile)
	player:SetAttribute("PayClaimed", profile.payClaimed)
	player:SetAttribute("DealDay", profile.dealDay)
	local payAt = if packet then workspace:GetServerTimeNow() + packet.minutes * 60 - profile.paySeconds else 0
	local shown = player:GetAttribute("PayAt")
	if type(shown) ~= "number" or math.abs(shown - payAt) > 0.5 then
		player:SetAttribute("PayAt", payAt)
	end
	-- Collections as "id=entry|entry;id=entry", in each set's own order.
	local sets: { string } = {}
	for _, collection in Config.Collections do
		local set = profile.collected[collection.id]
		local names: { string } = {}
		for _, entry in collection.entries do
			if set and set[entry] then
				table.insert(names, entry)
			end
		end
		table.insert(sets, collection.id .. "=" .. table.concat(names, "|"))
	end
	player:SetAttribute("Collected", table.concat(sets, ";"))
	player:SetAttribute("Owned", HttpService:JSONEncode(profile.owned))
	player:SetAttribute("VIP", Data.ownsPass(player, "VIP"))
	player:SetAttribute("LightSleeper", Data.ownsPass(player, "LightSleeper"))
	player:SetAttribute("Member", groupMember[player] == true)

	-- Today's shift tasks as "text|progress|goal|reward|done" joined by ";".
	local today = math.floor(os.time() / 86400)
	local lines: { string } = {}
	for _, job in Data.todaysTasks(today) do
		local current = profile.taskDay == today
		local progress = if current then profile.taskProgress[job.id] or 0 else 0
		local done = current and profile.taskClaimed[job.id] == true
		table.insert(lines, string.format("%s|%d|%d|%d|%s", job.text, progress, job.goal, job.reward, if done then "1" else "0"))
	end
	player:SetAttribute("Tasks", table.concat(lines, ";"))

	local stats = player:FindFirstChild("leaderstats")
	if stats then
		local escapes = stats:FindFirstChild("Escapes")
		if escapes and escapes:IsA("IntValue") then
			escapes.Value = profile.escapes
		end
		local tokens = stats:FindFirstChild("Tokens")
		if tokens and tokens:IsA("IntValue") then
			tokens.Value = profile.tokens
		end
	end
	for _, callback in onChanged do
		task.spawn(callback, player)
	end
end

-- Returns true only when the profile reached the data store.
function Data.save(player: Player): boolean
	local profile = profiles[player]
	local ds = store
	if not profile or not ds or not loadedFromStore[player] then
		return false
	end
	bankPay(player, profile)
	local ok, err = pcall(function()
		ds:SetAsync("u_" .. tostring(player.UserId), profile)
	end)
	if not ok then
		warn("[Evermall] save failed for", player.Name, err)
	end
	local scores = board
	if scores and profile.escapes > 0 then
		pcall(function()
			scores:SetAsync(tostring(player.UserId), profile.escapes)
		end)
	end
	local week = Config.weekly().week
	local weekly = if profile.weekId == week and profile.weekWakes > 0 then weekBoard(week) else nil
	if weekly then
		pcall(function()
			weekly:SetAsync(tostring(player.UserId), profile.weekBest * 1000 + math.min(profile.weekWakes, 999))
		end)
	end
	return ok
end

-- Award a badge if its ID has been filled in. Roblox ignores repeats.
function Data.badge(player: Player, key: string)
	local id = Config.Badges[key]
	if not id or id <= 0 then
		return
	end
	task.spawn(function()
		pcall(function()
			BadgeService:AwardBadgeAsync(player.UserId, id)
		end)
	end)
end

-- The lines for the "most escapes" board. Yields.
function Data.topEscapes(): string
	local scores = board
	if not scores then
		return "Publish the game to start the board."
	end
	local ok, entries = pcall(function()
		return scores:GetSortedAsync(false, 8):GetCurrentPage()
	end)
	if not ok or type(entries) ~= "table" then
		return "The board is being updated."
	end
	local lines: { string } = {}
	for rank, entry in entries :: { any } do
		local name = "Shopper"
		local id = tonumber(entry.key)
		if id then
			local found, result = pcall(function()
				return Players:GetNameFromUserIdAsync(id)
			end)
			if found and type(result) == "string" then
				name = result
			end
		end
		table.insert(lines, string.format("%d.  %s  ·  %d", rank, name, entry.value))
	end
	if #lines == 0 then
		return "Nobody has woken up yet."
	end
	return table.concat(lines, "\n")
end

-- Count progress on a daily task. Returns a message when that completes it.
function Data.task(player: Player, id: string, amount: number): string?
	local profile = profiles[player]
	if not profile then
		return nil
	end
	local today = math.floor(os.time() / 86400)
	if profile.taskDay ~= today then
		profile.taskDay = today
		profile.taskProgress = {}
		profile.taskClaimed = {}
	end
	for _, job in Data.todaysTasks(today) do
		if job.id == id and not profile.taskClaimed[id] then
			local progress = math.min(job.goal, (profile.taskProgress[id] or 0) + amount)
			profile.taskProgress[id] = progress
			local message: string? = nil
			if progress >= job.goal then
				profile.taskClaimed[id] = true
				profile.tokens += job.reward
				Analytics.earned(player, job.reward, profile.tokens, "DailyTask", id)
				message = string.format("Shift task done: %s (+%d Mall Tokens)", job.text, job.reward)
			end
			Data.sync(player)
			return message
		end
	end
	return nil
end

-- Redeem a promo code from Config.Codes, once per player.
function Data.redeem(player: Player, raw: string): string
	local profile = profiles[player]
	if not profile then
		return "Your data is still loading."
	end
	local code = string.upper((string.gsub(raw, "%s", "")))
	local reward = Config.Codes[code]
	if not reward then
		return "That code is not valid."
	end
	if profile.codes[code] then
		return "You have already used that code."
	end
	profile.codes[code] = true
	profile.tokens += reward.tokens
	profile.revives += reward.revives
	Analytics.earned(player, reward.tokens, profile.tokens, "PromoCode", code)
	Data.sync(player)
	return string.format("Code accepted: +%d Mall Tokens, +%d Wake-Up Tokens.", reward.tokens, reward.revives)
end

-- Report an onboarding step the first time this player reaches it.
function Data.funnel(player: Player, step: number, name: string)
	local profile = profiles[player]
	if profile and profile.funnel < step then
		profile.funnel = step
		Analytics.onboarding(player, step, name)
	end
end

-- What a reward of `base` Mall Tokens pays this player once the VIP, Premium
-- and friends multipliers are applied. With `asMember` it answers "what would a
-- Lifetime Member have been paid", which the receipt prints for non-members.
function Data.quote(player: Player, base: number, asMember: boolean?): number
	local amount = base
	if asMember or Data.ownsPass(player, "VIP") then
		amount *= Config.REWARD.vipMultiplier
	end
	if player.MembershipType == Enum.MembershipType.Premium then
		amount *= Config.REWARD.premiumMultiplier
	end
	if Config.FRIENDS.enabled and player:GetAttribute("WithFriends") == true then
		amount *= Config.FRIENDS.bonus
	end
	return math.floor(amount + 0.5)
end

-- Mall Tokens earned through play get the VIP and Premium multipliers.
function Data.reward(player: Player, base: number, kind: string?): number
	local profile = profiles[player]
	if not profile then
		return 0
	end
	local amount = Data.quote(player, base)
	profile.tokens += amount
	Analytics.earned(player, amount, profile.tokens, kind or Enum.AnalyticsEconomyTransactionType.Gameplay.Name)
	Data.sync(player)
	return amount
end

local function refreshPasses(player: Player)
	local cache: { [string]: boolean } = {}
	for key, pass in Config.Passes do
		if pass.id > 0 then
			local ok, owns = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.id)
			end)
			cache[key] = ok and owns == true
		end
	end
	passCache[player] = cache
end

local function unlockEarned(player: Player, profile: Profile)
	for _, title in Config.Titles do
		if title.cost == -2 and profile.escapes >= title.need then
			profile.owned[title.id] = true
		end
	end
	if Data.ownsPass(player, "VIP") then
		for _, beam in Config.Beams do
			if beam.cost == -1 then
				profile.owned[beam.id] = true
			end
		end
		for _, title in Config.Titles do
			if title.cost == -1 then
				profile.owned[title.id] = true
			end
		end
		for _, trail in Config.Trails do
			if trail.cost == -1 then
				profile.owned[trail.id] = true
			end
		end
	end
end

function Data.recordEscape(player: Player)
	local profile = profiles[player]
	if profile then
		profile.escapes += 1
		unlockEarned(player, profile)
		Data.sync(player)
	end
end

-- Add a staff memo to the player's collection. Returns whether it was new to
-- them, and whether it completed the set.
function Data.memo(player: Player, id: string): (boolean, boolean)
	local profile = profiles[player]
	if not profile or profile.memos[id] then
		return false, false
	end
	profile.memos[id] = true
	local complete = true
	for _, memo in Config.Memos do
		if not profile.memos[memo.id] then
			complete = false
			break
		end
	end
	Data.sync(player)
	return true, complete
end

-- Add a piece of the dream map to the player's collection. Returns whether it
-- was new to them, and whether it completed the map.
function Data.mapPiece(player: Player, id: string): (boolean, boolean)
	local profile = profiles[player]
	if not profile or profile.maps[id] then
		return false, false
	end
	profile.maps[id] = true
	local complete = true
	for _, piece in Config.MapPieces do
		if not profile.maps[piece.id] then
			complete = false
			break
		end
	end
	Data.sync(player)
	return true, complete
end

-- Remember the deepest level this player has woken up from.
function Data.recordDepth(player: Player, level: number)
	local profile = profiles[player]
	if not profile then
		return
	end
	-- This week's best, for the board: the deepest level, then how many times.
	local week = Config.weekly().week
	if profile.weekId ~= week then
		profile.weekId = week
		profile.weekBest = 0
		profile.weekWakes = 0
	end
	if level > profile.weekBest or profile.weekWakes == 0 then
		profile.weekBest = level
		profile.weekWakes = 1
	elseif level == profile.weekBest then
		profile.weekWakes += 1
	end
	if level > profile.deepest then
		profile.deepest = level
	end
	Data.sync(player)
end

-- The ending: the title for waking up from the last floor.
function Data.ending(player: Player)
	local profile = profiles[player]
	if profile then
		profile.endings += 1
		profile.owned[Config.ENDING.title] = true
		Data.sync(player)
	end
end

function Data.topDepths(): string
	local scores = weekBoard(Config.weekly().week)
	if not scores then
		return "Publish the game to start the board."
	end
	local ok, entries = pcall(function()
		return scores:GetSortedAsync(false, 8):GetCurrentPage()
	end)
	if not ok or type(entries) ~= "table" then
		return "The board is being updated."
	end
	local lines: { string } = {}
	for rank, entry in entries :: { any } do
		local name = "Shopper"
		local id = tonumber(entry.key)
		if id then
			local found, result = pcall(function()
				return Players:GetNameFromUserIdAsync(id)
			end)
			if found and type(result) == "string" then
				name = result
			end
		end
		local level = math.floor(entry.value / 1000)
		local wakes = entry.value % 1000
		table.insert(lines, string.format("%d.  %s  ·  %s  x%d", rank, name, if level <= 0 then "GROUND" else "B" .. tostring(level), wakes))
	end
	if #lines == 0 then
		return "Nobody has woken up this week."
	end
	return table.concat(lines, "\n")
end

-- Returns a message for the player if they earned a daily reward.
function Data.load(player: Player): string?
	local profile = defaultProfile()
	local ds = store
	local loaded = false
	if ds then
		-- In Studio an unpublished place has no data store, so one try is enough there.
		local tries = if RunService:IsStudio() then 1 else 3
		for attempt = 1, tries do
			local ok, raw = pcall(function()
				return ds:GetAsync("u_" .. tostring(player.UserId))
			end)
			if ok then
				profile = sanitize(raw)
				loaded = true
				break
			end
			if attempt < tries then
				task.wait(attempt)
			end
		end
		if not loaded then
			warn("[Evermall] could not load data for", player.Name, "- playing without saving")
		end
	end
	if not player:IsDescendantOf(Players) then
		return nil
	end
	if profile.dreams == 0 then
		-- Never been inside: the whole mall is news, so there is no notice to show.
		profile.news = Config.NEWS.id
	end
	profiles[player] = profile
	loadedFromStore[player] = loaded
	refreshPasses(player)
	if Config.GROUP_ID > 0 then
		local ok, member = pcall(function()
			return player:IsInGroupAsync(Config.GROUP_ID)
		end)
		groupMember[player] = ok and member == true
	end
	unlockEarned(player, profile)

	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local escapes = Instance.new("IntValue")
	escapes.Name = "Escapes"
	escapes.Parent = stats
	local tokens = Instance.new("IntValue")
	tokens.Name = "Tokens"
	tokens.Parent = stats
	stats.Parent = player

	-- Daily reward with a streak.
	local message: string? = nil
	local today = math.floor(os.time() / 86400)
	if today > profile.lastDay then
		profile.streak = if today == profile.lastDay + 1 then profile.streak + 1 else 1
		profile.lastDay = today
		local base = Config.REWARD.dailyBase + Config.REWARD.dailyStreakBonus * math.min(profile.streak - 1, 6)
		local got = Data.reward(player, base, Enum.AnalyticsEconomyTransactionType.TimedReward.Name)
		message = string.format("Welcome back. Day %d: +%d Mall Tokens.", profile.streak, got)
		if groupMember[player] then
			profile.revives += Config.GROUP_DAILY_REVIVES
			message ..= " Group member bonus: +1 Wake-Up Token."
		end
	end
	Data.sync(player)
	Data.funnel(player, 1, "Joined")
	return message
end

function Data.unload(player: Player)
	Data.save(player)
	profiles[player] = nil
	loadedFromStore[player] = nil
	passCache[player] = nil
	groupMember[player] = nil
	clockedIn[player] = nil
end

-- Spend Mall Tokens on a cosmetic. Returns a message to show the player.
function Data.buyCosmetic(player: Player, id: string): string
	local profile = profiles[player]
	if not profile then
		return "Your data is still loading."
	end
	if profile.owned[id] then
		return "You already own that."
	end
	local cost: number? = nil
	for _, list in { Config.Beams, Config.Titles, Config.Trails } :: { any } do
		for _, entry in list do
			if entry.id == id then
				if not Config.onSale(entry) then
					return "That one is not on sale this week."
				end
				cost = entry.cost
			end
		end
	end
	for _, job in Config.Jobs do
		if job.id == id and Config.JOB.enabled then
			cost = job.cost
		end
	end
	if not cost then
		return "That is not for sale."
	elseif cost == -1 then
		return "That comes with the Lifetime Member pass."
	elseif cost == -2 then
		return "That one is earned by escaping."
	elseif cost == -3 then
		return "That one is a Rewards Club reward."
	elseif cost == -4 then
		return "That one comes in the Welcome Pack."
	elseif cost == -5 then
		return "That one is the reward for finishing a collection."
	elseif cost == -6 then
		return "That one is for waking up from the last floor."
	elseif cost == -7 then
		return "That one is for finishing staff training."
	elseif cost == -8 then
		return "That one is a scratch card prize."
	elseif cost == -9 then
		return "That one is for being Employee of the Night."
	elseif profile.tokens < cost then
		return "Not enough Mall Tokens."
	end
	profile.tokens -= cost
	profile.owned[id] = true
	Analytics.spent(player, cost, profile.tokens, id)
	Data.sync(player)
	return "Purchased."
end

function Data.equip(player: Player, id: string): boolean
	local profile = profiles[player]
	if not profile or not profile.owned[id] then
		return false
	end
	if string.sub(id, 1, 5) == "beam_" then
		profile.beam = id
	elseif string.sub(id, 1, 6) == "title_" then
		profile.title = id
	elseif string.sub(id, 1, 6) == "trail_" then
		profile.trail = id
	elseif string.sub(id, 1, 4) == "job_" then
		profile.job = id
	else
		return false
	end
	Data.sync(player)
	return true
end

function Data.buyReviveWithTokens(player: Player): string
	local profile = profiles[player]
	if not profile then
		return "Your data is still loading."
	end
	if profile.tokens < Config.REVIVE_TOKEN_COST then
		return "Not enough Mall Tokens."
	end
	profile.tokens -= Config.REVIVE_TOKEN_COST
	profile.revives += 1
	Analytics.spent(player, Config.REVIVE_TOKEN_COST, profile.tokens, "wakeup_token")
	Data.sync(player)
	return "Wake-Up Token added."
end

-- The daily deal: today's offer for this player, at its marked-down price, once.
-- `id` is the deal the player was shown; if that is no longer theirs (the day
-- turned, or they own it now) nothing is charged.
function Data.buyDeal(player: Player, id: string): string
	local profile = profiles[player]
	if not profile then
		return "Your data is still loading."
	elseif not Config.DEAL.enabled then
		return "That is not for sale."
	end
	local deal = Config.deal(profile.owned, profile.dealDay)
	if deal.sold then
		return "You have had today's deal. There is a new one tomorrow."
	elseif deal.id ~= id then
		return "That deal has ended. Today's is in the shop."
	elseif profile.tokens < deal.cost then
		return "Not enough Mall Tokens."
	end
	profile.tokens -= deal.cost
	if id == Config.DEAL.fallback then
		profile.revives += 1
	else
		profile.owned[id] = true
	end
	profile.dealDay = deal.day
	Analytics.spent(player, deal.cost, profile.tokens, "deal_" .. id)
	Data.sync(player)
	return string.format("Today's deal is yours: %s.", deal.name)
end

-- Jump scares: bought with Mall Tokens, one at a time.
function Data.buyScare(player: Player): string
	local profile = profiles[player]
	if not profile then
		return "Your data is still loading."
	end
	if profile.tokens < Config.SCARE.cost then
		return "Not enough Mall Tokens."
	end
	profile.tokens -= Config.SCARE.cost
	profile.scares += 1
	Analytics.spent(player, Config.SCARE.cost, profile.tokens, "jump_scare")
	Data.sync(player)
	return "Jump scare added. Use it on a teammate inside a dream."
end

function Data.spendScare(player: Player): boolean
	local profile = profiles[player]
	if not profile or profile.scares < 1 then
		return false
	end
	profile.scares -= 1
	Data.sync(player)
	return true
end

-- False once a player has switched scares from teammates off for themselves.
function Data.acceptsScares(player: Player): boolean
	local profile = profiles[player]
	return profile ~= nil and not profile.noScares
end

function Data.toggleScares(player: Player): string
	local profile = profiles[player]
	if not profile then
		return "Your data is still loading."
	end
	profile.noScares = not profile.noScares
	Data.sync(player)
	return if profile.noScares then "Jump scares from teammates are off for you." else "Jump scares from teammates are back on for you."
end

-- Take Mall Tokens for something bought in play. False if the player cannot afford it.
function Data.spend(player: Player, amount: number, sku: string): boolean
	local profile = profiles[player]
	if not profile or amount <= 0 or profile.tokens < amount then
		return false
	end
	profile.tokens -= amount
	Analytics.spent(player, amount, profile.tokens, sku)
	Data.sync(player)
	return true
end

-- Wake Everyone charges: bought with Robux, spent when the team is woken.
function Data.spendWakeAll(player: Player): boolean
	local profile = profiles[player]
	if not profile or profile.wakeAll <= 0 then
		return false
	end
	profile.wakeAll -= 1
	Data.sync(player)
	return true
end
-- Called after a developer product has been granted, with its key in Config.Products.
function Data.onPurchase(callback: (player: Player, key: string) -> ())
	table.insert(onPurchase, callback)
end

function Data.spendRevive(player: Player): boolean
	local profile = profiles[player]
	if not profile or profile.revives < 1 then
		return false
	end
	profile.revives -= 1
	Data.sync(player)
	return true
end

function Data.promptProduct(player: Player, key: string): string?
	local product = Config.Products[key]
	if not product then
		return "Unknown product."
	end
	if product.id <= 0 then
		return "Coming soon: this product has no ID yet (see Config)."
	end
	local profile = profiles[player]
	if not profile then
		return "Your data is still loading."
	end
	if product.once and profile.starter then
		return "You already have the " .. product.name .. "."
	end
	if product.gold and seasonProfile(profile).seasonGold then
		return "You already hold this season's Gold Card."
	end
	MarketplaceService:PromptProductPurchase(player, product.id)
	return nil
end

function Data.promptPass(player: Player, key: string): string?
	local pass = Config.Passes[key]
	if not pass then
		return "Unknown pass."
	end
	if pass.id <= 0 then
		return "Coming soon: this pass has no ID yet (see Config)."
	end
	if Data.ownsPass(player, key) then
		return "You already own that pass."
	end
	MarketplaceService:PromptGamePassPurchase(player, pass.id)
	return nil
end

function Data.init()
	-- Developer products. Roblox calls this for every purchase and will call it
	-- again later if we do not answer PurchaseGranted, so it must be idempotent.
	MarketplaceService.ProcessReceipt = function(info: { [string]: any }): Enum.ProductPurchaseDecision
		local player = Players:GetPlayerByUserId(info.PlayerId)
		local profile = if player then profiles[player] else nil
		if not player or not profile then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		-- Granted is only reported once the purchase is in the data store. If
		-- the save fails the player keeps what they bought for this session and
		-- Roblox asks again later; the receipt list stops that paying twice.
		local purchaseId = tostring(info.PurchaseId)
		if table.find(profile.receipts, purchaseId) then
			return if Data.save(player)
				then Enum.ProductPurchaseDecision.PurchaseGranted
				else Enum.ProductPurchaseDecision.NotProcessedYet
		end
		for key, product in Config.Products do
			if product.id > 0 and product.id == info.ProductId then
				profile.tokens += product.tokens
				profile.revives += product.revives
				profile.scares += product.scares or 0
				profile.wakeAll += product.wakeAll or 0
				if product.item then
					profile.owned[product.item] = true
				end
				if product.once then
					profile.starter = true
				end
				if product.tokens > 0 then
					Analytics.earned(player, product.tokens, profile.tokens, Enum.AnalyticsEconomyTransactionType.IAP.Name, key)
				end
				if product.gold and not seasonProfile(profile).seasonGold then
					-- The Gold row pays for every tier already climbed this season.
					profile.seasonGold = true
					for tier = 1, seasonTier(profile) do
						grantSeason(player, profile, tier, true)
					end
				end
				table.insert(profile.receipts, purchaseId)
				while #profile.receipts > 40 do
					table.remove(profile.receipts, 1)
				end
				Data.sync(player)
				for _, callback in onPurchase do
					task.spawn(callback, player, key)
				end
				return if Data.save(player)
					then Enum.ProductPurchaseDecision.PurchaseGranted
					else Enum.ProductPurchaseDecision.NotProcessedYet
			end
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
		if not purchased then
			return
		end
		for key, pass in Config.Passes do
			if pass.id == passId then
				local cache = passCache[player] or {}
				cache[key] = true
				passCache[player] = cache
				local profile = profiles[player]
				if profile then
					unlockEarned(player, profile)
				end
				Data.sync(player)
			end
		end
	end)

	-- Autosave, and save everyone when the server shuts down.
	task.spawn(function()
		while true do
			task.wait(120)
			for _, player in Players:GetPlayers() do
				Data.save(player)
			end
		end
	end)
	game:BindToClose(function()
		for _, player in Players:GetPlayers() do
			Data.save(player)
		end
	end)
end

return Data

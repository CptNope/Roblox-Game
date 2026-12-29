--!strict
-- EVERMALL: every tunable number, name and price lives here.
-- MONETIZATION SETUP: after publishing, create the passes and products in
-- Creator Hub > your experience > Monetization, then paste each ID below.
-- An id of 0 means "not set up yet": the shop shows the item as coming soon.

local Config = {}

Config.GAME_NAME = "EVERMALL"
Config.SUPERMARKET_NAME = "PLEASANT GOODS"
Config.DATASTORE = "Evermall_v1"

-- Round pacing (seconds)
Config.INTERMISSION = 25
Config.ROUND_LENGTH = 12 * 60
Config.LATE_JOIN_CUTOFF = 120 -- no joining a dream with less than this left
Config.EMPTY_GRACE = 15 -- time everyone-lost players get to use a wake-up token
Config.SHIFT_MIN = 75 -- the mall rearranges itself every SHIFT_MIN..SHIFT_MAX
Config.SHIFT_MAX = 110
Config.CLOSED_GATES = 4

-- World
Config.WALL_HEIGHT = 16
-- Ceiling lights cast shadows, so their light stops at walls. Looks right, costs
-- frame rate: set false if the game runs badly on phones.
Config.LIGHT_SHADOWS = true
Config.LOBBY_CENTER = Vector3.new(140, 0, -1200)

-- "Tonight's special": one of these is drawn for each dream (the first dream on
-- a server is always regular hours). weight is how often it comes up.
export type Modifier = { id: string, name: string, desc: string, weight: number }
local modifiers: { Modifier } = {
	{ id = "none", name = "", desc = "", weight = 3 },
	{ id = "blackout", name = "Power Saving", desc = "The corridor lights are off. Batteries last longer.", weight = 1 },
	{ id = "doubleshift", name = "Double Shift", desc = "Two Night Managers are on the floor.", weight = 1 },
	{ id = "clearance", name = "Clearance Event", desc = "The mall closes early and everything pays double.", weight = 1 },
	{ id = "stocktake", name = "Stock Take", desc = "The shutters move twice as often.", weight = 1 },
	{ id = "backrooms", name = "Back Rooms", desc = "Wrong door. Every corridor looks the same. Staff rates apply.", weight = 1 },
}
Config.Modifiers = modifiers
-- The Back Rooms (Chloe's): a special that turns the whole level into the
-- mall's staff corridors. Every wall is the same yellowed wallpaper, every
-- floor the same damp carpet, and every ceiling light is on and the same
-- colour (the neon trim round the doors and the atrium too), so there is
-- nothing to tell one corridor from the next but the store signs. It pays `pay` times the usual Mall Tokens. With `enabled` false it
-- never comes up by itself (Config.FORCE_MODIFIER still runs it).
Config.BACKROOMS = {
	enabled = true,
	pay = 1.25,
	wall = Color3.fromRGB(214, 196, 112),
	trim = Color3.fromRGB(186, 166, 88),
	carpet = Color3.fromRGB(156, 138, 88),
	ceiling = Color3.fromRGB(216, 208, 170),
	light = Color3.fromRGB(255, 240, 180),
	-- Its own hazard: every so often the lights cut out, all but the atrium's,
	-- for `seconds`. The first comes `first` seconds into the dream, the rest
	-- `every` seconds apart. A level that needs no flashlight suddenly does.
	outage = { enabled = true, first = { 35, 60 }, every = { 50, 90 }, seconds = 8 },
	-- Writing on the walls: `count` walls carry one of these, in marker pen, on
	-- both sides. Somebody was down here before the shoppers were.
	scrawls = {
		count = 10,
		ink = Color3.fromRGB(58, 44, 30),
		lines = {
			"STAFF ONLY\nyou are staff now",
			"THIS IS NOT\nTHE WAY BACK",
			"BREAK ROOM THIS WAY\nthere is no break room",
			"DAY 1 OF 1",
			"it hums when\nit is thinking",
			"DO NOT FOLLOW\nTHE CARPET",
			"CLOCK OUT\nplease let us clock out",
			"SAME WALL\nAS BEFORE",
			"the signs are lying\nexcept this one",
			"HE COUNTS THE LIGHTS",
		},
	},
}
Config.FORCE_MODIFIER = "" -- put a modifier id here to run it every dream (events, testing)

-- Stamp puzzles. Each dream draws three of these, so the loyalty card changes.
--   groceries  riddle shopping list at Pleasant Goods
--   security   sale-tag door code
--   fuses      three fuses for the main breaker
--   phones     answer three ringing pay phones (each ring draws the Night Manager)
--   timeclock  punch all four staff time clocks inside one countdown
--   returns    carry three parcels from the atrium cart back to the stores named on them
--   arcade     take tokens from the dispenser and beat all three cabinets in the arcade (Chloe's)
Config.Objectives = { "groceries", "security", "fuses", "phones", "timeclock", "returns", "arcade" }
-- The arcade cabinets: a marker sweeps along a bar and the player stops it
-- inside the lit zone, `hits` times in a row. A miss ends the game, costs the
-- token and pages the Night Manager. The game's sound covers footsteps.
-- Each cabinet runs a different game:
--   sweep  stop the marker inside the lit zone
--   claw   the same idea as a claw machine: drop the claw over the prize (faster, smaller target, fewer needed)
--   react  wait for the lamp to turn green, then press before it goes out; pressing early is a miss
export type ArcadeGame = { kind: string, name: string, need: number, period: number, zone: number, window: number }
local arcadeGames: { ArcadeGame } = {
	{ kind = "sweep", name = "HIGH SCORE", need = 3, period = 1.3, zone = 0.2, window = 0 },
	{ kind = "claw", name = "CLAW MACHINE", need = 2, period = 1.0, zone = 0.16, window = 0 },
	{ kind = "react", name = "QUICK DRAW", need = 3, period = 0, zone = 0, window = 0.7 },
}
Config.ARCADE = {
	games = arcadeGames, -- cabinet 1, 2 and 3
	seconds = 25, -- a game left alone this long is lost
	carry = 2, -- tokens a player can hold
}
local forcedObjectives: { string } = {} -- list three ids here to pin them (events, testing)
Config.FORCE_OBJECTIVES = forcedObjectives
Config.PHONE_RING_SECONDS = 60
Config.PHONES_TO_ANSWER = 3
Config.TIMECLOCK_SECONDS = 75

-- Flashlight
Config.BATTERY_SECONDS = 200 -- a full battery lasts this long switched on
Config.BATTERY_PICKUP = 50

-- Going deeper. Every dream somebody wakes up from sends this server's next
-- dream one level further down; a dream nobody wakes from goes back to the
-- ground floor. Deeper levels pay more and are harder.
Config.DEPTH = {
	max = 5, -- B5 is the deepest level, and the last: waking up from it is the ending (Config.ENDING)
	finaleAt = 5, -- from this level down two Night Managers are always on the floor
	-- Ceiling-light colour on B1 to B5: sickly green, sodium amber, emergency red, cold blue, bone white.
	tints = { Color3.fromRGB(190, 255, 215), Color3.fromRGB(255, 200, 120), Color3.fromRGB(255, 120, 110), Color3.fromRGB(140, 150, 255), Color3.fromRGB(235, 235, 255) },
	rewardPerLevel = 0.25, -- +25% Mall Tokens per level
	speedPerLevel = 0.02, -- the Night Manager patrols and chases 2% faster per level (still slower than a player)
	shiftPerLevel = 0.1, -- the mall rearranges 10% sooner per level
	dimPerLevel = 0.08, -- the lights are 8% dimmer per level
	badgeAt = 2, -- waking up from this level or deeper earns the Basement badge
	restroomsAt = 1, -- from this level down one store is the restrooms (Chloe's)
	wingsAt = 2, -- from this level down two corridors turn into a hospital ward and a school hallway (Chloe's)
	terminalAt = 3, -- from this level down a third is an overgrown airport gate (Chloe's)
}
Config.FORCE_DEPTH = -1 -- 0 to 5 pins every dream to that level (events, testing); -1 is normal play
-- THE NIGHT SHIFT. A player can sign up in the lot to spend the next dream as
-- the Assistant Night Manager: a second pair of hands for the Night Manager,
-- played by a person. They walk into shoppers to "help them to Lost & Found".
-- One per dream, drawn from whoever signed up; the fee is taken only from the
-- one who gets the shift. Shoppers are told, and are paid more for the trouble.
Config.NIGHTSHIFT = {
	enabled = true,
	cost = 150, -- Mall Tokens, charged when the doors open on a dream they are picked for
	minPlayers = 2, -- there has to be somebody to help
	speed = 15, -- shoppers walk at 16 and run at 20
	headStart = 10, -- seconds the shoppers get before the assistant can move
	catchTokens = 25, -- paid to the assistant per shopper helped to Lost & Found
	hazardPay = 1.25, -- shoppers' Mall Tokens are multiplied by this while an assistant is on shift
}

-- THE ENDING. Five dreams in a row that somebody wakes up from bring a server
-- to level B5. Everyone who wakes up from that one has finished the game: they
-- are paid, get a title that cannot be had any other way (and the LastFloor
-- badge once it exists), and the server's next dream is back on the ground floor.
Config.ENDING = {
	enabled = true,
	tokens = 500,
	title = "title_lastfloor",
	badge = "LastFloor",
	line = "You wake up in your own bed. Properly, this time.",
}
-- The board on the front of the mall for the deepest level woken up from this
-- week (UTC). Each week has its own store, named with the week number.
Config.DEPTH_BOARD_STORE = "Evermall_Depth_v1"
function Config.levelName(depth: number): string
	return if depth <= 0 then "GROUND FLOOR" else "LEVEL B" .. tostring(depth)
end

-- Flash flood (Chloe's): every so often rain comes through the atrium's glass
-- roof and leaves puddles in the corridors for a while. Walking through one is
-- slow; store floors stay dry.
Config.FLOOD = {
	enabled = true,
	first = { 100, 160 }, -- seconds into the dream before the first one
	every = { 150, 240 }, -- seconds between floods after that
	seconds = 45, -- how long the puddles stay
	puddles = 7, -- one in the atrium, the rest in other corridor cells
	size = 20, -- studs across
	slow = 0.6, -- walk speed in a puddle, as a fraction of normal
}

-- The Night Manager
Config.MANAGER = {
	patrolSpeed = 9,
	chaseSpeed = 14.5, -- players walk at 16
	exitSpeed = 16.5, -- once the exit opens
	sightLit = 75, -- how far it sees a player whose flashlight is on
	sightDark = 40,
	loseAfter = 6, -- seconds without line of sight before it gives up
	catchRadius = 4.5,
	reviveImmunity = 6,
	secondAt = 4, -- a second Night Manager walks the floor when this many players start a dream
}

-- Mannequins creep toward a shopper in their store while nobody is looking at
-- them. One that reaches you drains your flashlight and calls the Night Manager.
Config.MANNEQUIN = {
	enabled = true,
	speed = 5, -- studs per second, only while unwatched
	range = 26, -- how close to the middle of its store a shopper must be to draw it
	touch = 3.5,
	cooldown = 20, -- seconds a mannequin rests after reaching someone
}

-- Daily shift tasks: three are drawn each day (the same three for everyone) and
-- pay Mall Tokens the moment they are completed.
export type DailyTask = { id: string, text: string, goal: number, reward: number }
local dailyTasks: { DailyTask } = {
	{ id = "stamps", text = "Collect 3 stamps", goal = 3, reward = 40 },
	{ id = "escape", text = "Wake up once", goal = 1, reward = 60 },
	{ id = "dreams", text = "Enter 2 dreams", goal = 2, reward = 25 },
	{ id = "rescue", text = "Claim a teammate from Lost & Found", goal = 1, reward = 50 },
	{ id = "lostitem", text = "Return the lost property", goal = 1, reward = 40 },
	{ id = "phones", text = "Answer a ringing pay phone", goal = 1, reward = 30 },
}
Config.DailyTasks = dailyTasks

-- Mall Tokens (soft currency)
Config.REWARD = {
	stamp = 15,
	escape = 60,
	lostItem = 40, -- bonus job: return the reported item to Lost & Found
	consolation = 5,
	memo = 20, -- a staff memo this player has not found before
	memoSet = 300, -- finding the last one
	mapPiece = 25, -- a piece of the dream map this player has not found before
	mapSet = 400, -- finding the last one
	coin = 5, -- loose change on the floor
	dailyBase = 25,
	dailyStreakBonus = 10, -- per streak day, up to 6
	vipMultiplier = 2,
	premiumMultiplier = 1.1,
}
Config.STARTING_REVIVES = 2

-- GROWTH LEVERS (all optional, all off until filled in)
-- Your Roblox group ID. Members get a free Wake-Up Token with every daily reward,
-- which gives players a reason to join the group and see your announcements.
Config.GROUP_ID = 0
Config.GROUP_DAILY_REVIVES = 1

-- Promo codes, redeemed once per player in the shop. Post new ones on Discord,
-- TikTok or in the game description to bring people back. Use capitals.
export type Code = { tokens: number, revives: number }
local codes: { [string]: Code } = {
	WELCOME = { tokens = 100, revives = 1 },
	MALLWORLD = { tokens = 150, revives = 0 },
}
Config.Codes = codes

-- Badges. Create each in Creator Hub > Engagement > Badges and paste its ID.
local badges: { [string]: number } = {
	FirstDream = 2968284675216640, -- entered the mall for the first time
	FullCard = 1128313141418883, -- was inside when the third stamp was collected
	FirstEscape = 1344018645959089, -- woke up
	Sleepwalker = 1853322518055405, -- woke up 10 times
	Rescuer = 992424473116811, -- claimed someone from Lost & Found
	CustomerService = 3872735587002055, -- was helped by the Night Manager
	Basement = 3459397922979224, -- woke up from level B2 or deeper
	Archivist = 1555623751119121, -- found every staff memo
	Cartographer = 3994500618648241, -- found every piece of the dream map
	LastFloor = 0, -- woke up from level B5. Not created yet: make it in Creator Hub and paste its ID
}
Config.Badges = badges

-- Global "most escapes" board on the front of the mall.
Config.LEADERBOARD_STORE = "Evermall_Escapes_v1"
Config.LEADERBOARD_REFRESH = 90
Config.REVIVE_TOKEN_COST = 150 -- Mall Tokens for one wake-up token

-- Calling out. Q (or the CALL thumb button) puts an OVER HERE marker over the
-- caller that teammates can see through walls, and tells them who called.
-- Shouting in a mall at night has a price: a Night Manager within earshot
-- comes to look. It only shows when someone else is in the dream to hear it.
Config.CALL = {
	enabled = true,
	cooldown = 8, -- seconds between calls from one player
	seconds = 6, -- how long the marker stays up
	reach = 600, -- studs from which teammates can see the marker
	hearing = 50, -- a Night Manager this close comes to look; 0 = he never does
}

-- The receipt. When a dream ends for a player (they wake up, or the mall
-- closes) a till receipt lists what the dream paid them, line by line. Anyone
-- who does not own the Lifetime Member pass also sees what a member would have
-- been paid for the same dream, with a button to the shop.
Config.RECEIPT = {
	enabled = true,
	delay = 3, -- seconds after the dream ends, so it appears once the fade has lifted
	seconds = 16, -- then it puts itself away
}

-- Friends. A dream shared with someone on your Roblox friends list pays a
-- little more for both of you, and the lot has an INVITE button that opens
-- Roblox's own invite window. Co-op games grow through friends bringing friends.
Config.FRIENDS = {
	enabled = true,
	bonus = 1.15, -- Mall Tokens earned in a dream shared with a friend are multiplied by this
}

-- Jump scares (Chloe's idea): bought with Mall Tokens, sent to the nearest
-- teammate in the same dream. It is a face on their screen and a sting of
-- sound, nothing more: it does not slow them, light them up or call the Night
-- Manager. Nobody can be scared twice inside `immunity` seconds, and anyone can
-- switch scares off for themselves in the shop, in which case nothing is spent.
Config.SCARE = {
	enabled = true,
	cost = 60, -- Mall Tokens each
	cooldown = 45, -- seconds before the same player can send another
	immunity = 90, -- seconds a player who was just scared is left alone
	seconds = 1.3, -- how long the face stays up
}

-- Staff memos: collectibles. Two lie on corridor floors in every dream, picked
-- at random, and everyone in the dream gets credit when one is found. A
-- player's collection is saved; finding them all pays Config.REWARD.memoSet.
-- Add lines to grow the set (keep the ids, they are what is saved).
export type Memo = { id: string, text: string }
local memos: { Memo } = {
	{ id = "m01", text = "Staff are reminded that the mall has always had seven exits. Do not count them." },
	{ id = "m02", text = "If a mannequin is facing you, it was already facing you." },
	{ id = "m03", text = "The food court has moved. Please stop asking where." },
	{ id = "m04", text = "Lost children go to Lost & Found. Lost adults stay there." },
	{ id = "m05", text = "The Night Manager is not a member of staff. Staff are asked not to check." },
	{ id = "m06", text = "Closing time is twelve minutes after you arrive. It always has been." },
	{ id = "m07", text = "Do not answer the pay phones. (Revised: answer the pay phones.)" },
	{ id = "m08", text = "Level 2 is closed for refurbishment. There is no Level 2." },
	{ id = "m09", text = "The fountain was removed in 1994. Please do not throw coins into it." },
	{ id = "m10", text = "Loyalty cards are non-transferable. So are cardholders." },
	{ id = "m11", text = "All sales are final. All customers are final." },
	{ id = "m12", text = "You are dreaming. This is not company policy. Go back to sleep." },
}
Config.Memos = memos
Config.MEMOS_PER_DREAM = 2

-- The dream map (Chloe's idea, our own map): nine torn pieces, one lying in a
-- store in every dream. Found pieces fill in the map on the HUD (M). The list
-- is in reading order for a three-by-three map with the mall in the middle.
export type MapPiece = { id: string, name: string, text: string }
local mapPieces: { MapPiece } = {
	{ id = "airport", name = "THE AIRPORT", text = "All flights are delayed until you wake up." },
	{ id = "hospital", name = "THE HOSPITAL", text = "Behind the mall. Visiting hours ended before you arrived." },
	{ id = "wave", name = "THE WAVE", text = "It has been about to arrive for years. The rain is the edge of it." },
	{ id = "garage", name = "THE PARKING GARAGE", text = "Every level is level 3. Your car is on level 3." },
	{ id = "mall", name = "THE MALL", text = "You are here. You have always been here." },
	{ id = "school", name = "THE SCHOOL", text = "Beside the mall. There is a test today. You did not study." },
	{ id = "highway", name = "THE SKY HIGHWAY", text = "It leaves the ground, then it is a roller coaster. Keep driving." },
	{ id = "park", name = "THE AMUSEMENT PARK", text = "Open all night. Nobody is in line. The rides are running." },
	{ id = "restrooms", name = "THE RESTROOMS", text = "No doors. Everyone has been here. Nobody mentions it." },
}
Config.MapPieces = mapPieces

-- Loose change (Chloe's): coins on corridor floors, worth a few Mall Tokens each to whoever walks over them.
Config.COINS = 10

-- Vending machines stand in the corridors of every dream and sell one boost
-- each for Mall Tokens. They give tokens something to be spent on in play.
--   coffee   run faster for a while
--   battery  flashlight back to full
--   toy      a wind-up toy that brings the Night Manager to the machine a few seconds later
--   soda     puzzle pieces and batteries show through walls, through a blur
export type Vend = { id: string, name: string, pitch: string, cost: number, color: Color3 }
local vending: { Vend } = {
	{ id = "coffee", name = "NIGHT SHIFT COFFEE", pitch = "run faster", cost = 40, color = Color3.fromRGB(255, 170, 90) },
	{ id = "battery", name = "BATTERIES", pitch = "flashlight to full", cost = 25, color = Color3.fromRGB(110, 255, 150) },
	{ id = "toy", name = "WIND-UP TOYS", pitch = "something to chase", cost = 30, color = Color3.fromRGB(255, 120, 170) },
	-- Chloe's: puzzle pieces and batteries glow through walls for a while, and everything goes blurry.
	{ id = "soda", name = "DREAM SODA (EXPIRED)", pitch = "see through walls", cost = 35, color = Color3.fromRGB(150, 120, 255) },
}
Config.Vending = vending
Config.WALK_SPEED = 16 -- Roblox's default
Config.COFFEE_SPEED = 20
-- Sprinting (Chloe's notes assume it): hold Shift, or the RUN button, to run
-- while stamina lasts. Coffee runs at the same speed without using stamina.
Config.SPRINT = {
	speed = 20,
	seconds = 4, -- a full bar lasts this long
	recover = 8, -- seconds to refill an empty bar
	rest = 1, -- seconds after running before it starts to refill
	again = 0.3, -- after running the bar empty, it must refill this far before running again
}
Config.COFFEE_SECONDS = 25
Config.TOY_DELAY = 5 -- seconds before the toy goes off
Config.SODA_SECONDS = 15
Config.SODA_BLUR = 10 -- blur size while the soda lasts (0 to 56)
-- Parts with these names glow through walls for a player who drank Dream Soda.
Config.Findable = { "Fuse", "Battery", "SaleTag", "Phone", "TimeClock", "LostItem", "Breaker", "Parcel", "ReturnsHatch", "Memo", "ArcadeGame", "TokenDispenser" }

export type Pass = { id: number, name: string, desc: string, suggestedRobux: number }
-- Optional product fields: scares (jump scares), item (a cosmetic id), once
-- (can be bought one time per player), gold (opens this season's Gold row),
-- wakeAll (Wake Everyone charges), desc (the line under its name in the shop).
export type Product = {
	id: number,
	name: string,
	revives: number,
	tokens: number,
	suggestedRobux: number,
	scares: number?,
	item: string?,
	once: boolean?,
	gold: boolean?,
	wakeAll: number?,
	desc: string?,
}

-- Robux: game passes
local passes: { [string]: Pass } = {
	VIP = {
		id = 2133548171,
		name = "Lifetime Member",
		desc = "2x Mall Tokens forever, gold title, Rose and Gold beams.",
		suggestedRobux = 299,
	},
	LightSleeper = {
		id = 2133916859,
		name = "Light Sleeper",
		desc = "One free wake-up in every dream.",
		suggestedRobux = 199,
	},
}

Config.Passes = passes

-- Robux: developer products (can be bought again and again)
local products: { [string]: Product } = {
	Revive1 = { id = 3753135854, name = "1 Wake-Up Token", revives = 1, tokens = 0, suggestedRobux = 25 },
	Revive5 = { id = 3753136180, name = "5 Wake-Up Tokens", revives = 5, tokens = 0, suggestedRobux = 99 },
	Tokens250 = { id = 3753136513, name = "250 Mall Tokens", revives = 0, tokens = 250, suggestedRobux = 49 },
	Tokens1000 = { id = 3753136798, name = "1,000 Mall Tokens", revives = 0, tokens = 1000, suggestedRobux = 149 },
	Tokens3000 = { id = 3753137100, name = "3,000 Mall Tokens", revives = 0, tokens = 3000, suggestedRobux = 399 },
	-- The three below have no ID yet: create each in Creator Hub > Monetization >
	-- Developer Products and paste its ID. Until then the shop shows SOON.
	-- Brings back every player held at Lost & Found, the buyer included. Used at
	-- once if anyone is there, otherwise kept for later.
	WakeEveryone = { id = 0, name = "Wake Everyone", revives = 0, tokens = 0, suggestedRobux = 59, wakeAll = 1, desc = "Robux  ·  brings back everyone at Lost & Found" },
	-- One per player, offered on the receipt after a dream.
	StarterPack = { id = 0, name = "Welcome Pack", revives = 3, tokens = 500, suggestedRobux = 79, scares = 2, item = "beam_welcome", once = true, desc = "500 Mall Tokens, 3 Wake-Ups, 2 Jump Scares, Welcome beam" },
	-- Opens the Gold row of the current Rewards Club season, tiers already passed included.
	GoldCard = { id = 0, name = "Gold Card", revives = 0, tokens = 0, suggestedRobux = 199, gold = true, desc = "Robux  ·  this season's Gold row, passed tiers included" },
}
Config.Products = products
Config.ProductOrder = { "Revive1", "Revive5", "Tokens250", "Tokens1000", "Tokens3000" }
Config.PassOrder = { "VIP", "LightSleeper" }

-- Cosmetics bought with Mall Tokens. cost = -1 means VIP only, cost = -2 means
-- earned, cost = -3 means a Rewards Club reward, cost = -4 means it comes in a
-- pack, cost = -5 means it is the reward for finishing a collection. An entry
-- with `week = n` is on sale only in the nth week of Config.WEEKLY's rotation.
Config.Beams = {
	{ id = "beam_classic", name = "Classic", cost = 0, color = Color3.fromRGB(255, 244, 214) },
	{ id = "beam_ice", name = "Ice", cost = 100, color = Color3.fromRGB(170, 215, 255) },
	{ id = "beam_mint", name = "Mint", cost = 150, color = Color3.fromRGB(160, 255, 200) },
	{ id = "beam_sodium", name = "Sodium", cost = 150, color = Color3.fromRGB(255, 170, 70) },
	{ id = "beam_violet", name = "Violet", cost = 250, color = Color3.fromRGB(190, 140, 255) },
	{ id = "beam_arcade", name = "Arcade Magenta", cost = 350, color = Color3.fromRGB(255, 70, 210) },
	{ id = "beam_freezer", name = "Freezer Aisle", cost = 350, color = Color3.fromRGB(120, 240, 255) },
	{ id = "beam_emergency", name = "Emergency Red", cost = 500, color = Color3.fromRGB(255, 70, 60) },
	{ id = "beam_rose", name = "Rose", cost = -1, color = Color3.fromRGB(255, 130, 170) },
	{ id = "beam_gold", name = "Gold", cost = -1, color = Color3.fromRGB(255, 205, 90) },
	{ id = "beam_club", name = "Club Teal", cost = -3, color = Color3.fromRGB(70, 214, 200) },
	{ id = "beam_champagne", name = "Champagne", cost = -3, color = Color3.fromRGB(255, 232, 170) },
	{ id = "beam_welcome", name = "Welcome", cost = -4, color = Color3.fromRGB(190, 255, 120) },
	{ id = "beam_special", name = "Tonight's Special", cost = -5, color = Color3.fromRGB(255, 150, 60) },
	{ id = "beam_week_neon", name = "Open Late", cost = 450, color = Color3.fromRGB(255, 60, 140), week = 1 },
	{ id = "beam_week_pool", name = "Fountain Blue", cost = 450, color = Color3.fromRGB(60, 150, 255), week = 3 },
}
-- Trails follow the player and are visible to everyone in the mall.
Config.Trails = {
	{ id = "trail_none", name = "No Trail", cost = 0, color = Color3.fromRGB(255, 255, 255) },
	{ id = "trail_ember", name = "Ember Trail", cost = 300, color = Color3.fromRGB(255, 120, 50) },
	{ id = "trail_frost", name = "Frost Trail", cost = 300, color = Color3.fromRGB(150, 220, 255) },
	{ id = "trail_static", name = "Static Trail", cost = 450, color = Color3.fromRGB(200, 255, 170) },
	{ id = "trail_neon", name = "Neon Sign Trail", cost = 600, color = Color3.fromRGB(255, 120, 170) },
	{ id = "trail_exit", name = "Exit Sign Trail", cost = 800, color = Color3.fromRGB(120, 255, 150) },
	{ id = "trail_gilded", name = "Gilded Trail", cost = -1, color = Color3.fromRGB(255, 205, 90) },
	{ id = "trail_season1", name = "Grand Reopening Trail", cost = -3, color = Color3.fromRGB(255, 120, 170) },
	{ id = "trail_ribbon", name = "Ribbon-Cutting Trail", cost = -3, color = Color3.fromRGB(255, 70, 60) },
	{ id = "trail_elevator", name = "Elevator Trail", cost = -5, color = Color3.fromRGB(230, 230, 240) },
	{ id = "trail_week_receipt", name = "Receipt Tape Trail", cost = 700, color = Color3.fromRGB(244, 241, 232), week = 2 },
	{ id = "trail_lucky", name = "Lucky Ticket Trail", cost = -8, color = Color3.fromRGB(255, 205, 60) }, -- scratch card prize
}
Config.Titles = {
	{ id = "title_shopper", name = "Shopper", cost = 0, need = 0 },
	{ id = "title_regular", name = "Regular", cost = 200, need = 0 },
	{ id = "title_nightowl", name = "Night Owl", cost = 400, need = 0 },
	{ id = "title_mallrat", name = "Mallrat", cost = 600, need = 0 },
	{ id = "title_keyholder", name = "Keyholder", cost = 900, need = 0 },
	{ id = "title_closer", name = "Closing Shift", cost = 1200, need = 0 },
	{ id = "title_woke", name = "Woke Up Once", cost = -2, need = 1 }, -- earned: 1 escape
	{ id = "title_employee", name = "Employee of the Month", cost = -2, need = 25 }, -- earned: 25 escapes
	{ id = "title_sleepwalker", name = "Sleepwalker", cost = -2, need = 10 }, -- earned: 10 escapes
	{ id = "title_member", name = "Lifetime Member", cost = -1, need = 0 },
	{ id = "title_club", name = "Club Member", cost = -3, need = 0 },
	{ id = "title_goldcard", name = "Gold Card Holder", cost = -3, need = 0 },
	{ id = "title_opening", name = "Opening Night Legend", cost = -3, need = 0 },
	{ id = "title_clerk", name = "Lost & Found Clerk", cost = -5, need = 0 },
	{ id = "title_lastfloor", name = "Went All The Way Down", cost = -6, need = 0 }, -- the ending
	{ id = "title_trained", name = "Passed Orientation", cost = -7, need = 0 }, -- staff training
	{ id = "title_ofyear", name = "Employee of the Year", cost = -9, need = 5 }, -- Employee of the Night that many times
	{ id = "title_week_latenight", name = "Late Night Shopper", cost = 500, need = 0, week = 4 },
}


-- JOBS. One perk each, bought with Mall Tokens and picked out in the parking
-- lot (not inside a dream). They give a team something to split up: one
-- listens, one runs the errands, one keeps the lights on, one does the rescues.
Config.JOB = {
	enabled = true,
	stamina = 1.5, -- Runner: a full stamina bar lasts this many times longer
	battery = 0.7, -- Electrician: the flashlight drains at this fraction of the usual rate
	cameraSlow = 2, -- Electrician: security cameras need this many times longer to report them
	hearing = 1.4, -- Lookout: the heartbeat starts this many times further from the Night Manager
	medicSafe = 2, -- Medic: shoppers they claim are left alone this many times longer
	medicFee = 20, -- Medic: Mall Tokens per shopper claimed
}
Config.Jobs = {
	{ id = "job_shopper", name = "Shopper", cost = 0, perk = "No perk. Everyone starts here." },
	{ id = "job_runner", name = "Runner", cost = 300, perk = "Your stamina lasts half as long again." },
	{ id = "job_electrician", name = "Electrician", cost = 300, perk = "Battery drains 30% slower. Cameras need twice as long." },
	{ id = "job_lookout", name = "Lookout", cost = 400, perk = "You hear the Night Manager from 40% further off." },
	{ id = "job_medic", name = "Medic", cost = 400, perk = "Shoppers you claim are safe twice as long. Each pays you 20." },
}

function Config.cosmeticName(id: string): string
	for _, list in { Config.Beams, Config.Trails, Config.Titles, Config.Jobs } :: { any } do
		for _, entry in list do
			if entry.id == id then
				return entry.name
			end
		end
	end
	return id
end

-- THE REWARDS CLUB: a season of tiers climbed by playing. Club Points come from
-- the same things that pay Mall Tokens inside a dream. Every tier pays the free
-- row to everyone, at once and without a button to press; the Gold row pays
-- too for players who bought this season's Gold Card, including the tiers they
-- had already passed when they bought it. Nothing here is random.
-- To start a new season, raise `id` by one and change the name and rewards:
-- every player's tier and Gold Card start again, what they earned stays theirs.
Config.SEASON = {
	enabled = true,
	id = 1,
	name = "GRAND REOPENING",
	tiers = 30,
	perTier = 100, -- Club Points per tier (three stamps and waking up is 55)
	tokensFree = 40, -- every tier, free row
	tokensGold = 100, -- every tier, Gold row
	-- Club Points by receipt line.
	points = {
		["LOYALTY STAMP"] = 10,
		["WOKE UP"] = 25,
		["LOST PROPERTY"] = 10,
		["STAFF MEMO"] = 5,
		["MAP PIECE"] = 5,
		["FOR YOUR TROUBLE"] = 5,
	} :: { [string]: number },
}
export type SeasonReward = { tokens: number, revives: number, scares: number, item: string? }
-- What certain tiers add on top of the tokens every tier pays.
local seasonFree: { [number]: { revives: number?, scares: number?, item: string?, tokens: number? } } = {
	[5] = { revives = 1 },
	[10] = { item = "title_club" },
	[15] = { scares = 2 },
	[20] = { item = "beam_club" },
	[25] = { revives = 2 },
	[30] = { item = "trail_season1" },
}
local seasonGold: { [number]: { revives: number?, scares: number?, item: string?, tokens: number? } } = {
	[5] = { scares = 2 },
	[10] = { item = "beam_champagne" },
	[15] = { revives = 3 },
	[20] = { item = "trail_ribbon" },
	[25] = { item = "title_goldcard" },
	[30] = { item = "title_opening", tokens = 500 },
}
function Config.seasonReward(tier: number, gold: boolean): SeasonReward
	local extra = (if gold then seasonGold else seasonFree)[tier]
	local base = if gold then Config.SEASON.tokensGold else Config.SEASON.tokensFree
	return {
		tokens = base + (if extra and extra.tokens then extra.tokens else 0),
		revives = if extra and extra.revives then extra.revives else 0,
		scares = if extra and extra.scares then extra.scares else 0,
		item = if extra then extra.item else nil,
	}
end
function Config.seasonRewardText(reward: SeasonReward): string
	local parts = { string.format("%d Mall Tokens", reward.tokens) }
	if reward.revives > 0 then
		table.insert(parts, string.format("%d Wake-Up Token%s", reward.revives, if reward.revives == 1 then "" else "s"))
	end
	if reward.scares > 0 then
		table.insert(parts, string.format("%d Jump Scare%s", reward.scares, if reward.scares == 1 then "" else "s"))
	end
	if reward.item then
		table.insert(parts, Config.cosmeticName(reward.item))
	end
	return table.concat(parts, " + ")
end

-- SOUND. A slot left at 0 falls back to the handful of sounds that ship inside
-- Roblox itself (clicks, a ping, a bass note): flashlight and keypad clicks, a
-- stamp chime, a heartbeat as the Night Manager closes in, and pay phones you
-- can find by ear. The IDs filled in below are free Creator Store audio from
-- the two libraries Roblox licenses for every experience (credit in LAUNCH.md).
-- Only put audio here that you have the rights to.
local sounds: { [string]: number } = {
	Ambience = 9112823813, -- "Light Bulb Buzz 2 (SFX)", Pro Sound Effects: the hum of the tubes, looping
	Muzak = 1837070127, -- "Prima Bossa Nova", APM Music: plays from the atrium sign, slowed, fading with distance
	Shift = 0, -- lights flicker, shutters move
	Stamp = 0, -- objective complete
	Caught = 9047014318, -- "Beautiful Horror - Stinger 1", APM Music
	Heartbeat = 9043365727, -- "HEARTBEAT 01 96BPM", APM Music: loops while the Night Manager is near, faster as he closes in
	Keys = 9113849375, -- "Coins Or Keys Jingle 3 (SFX)", Pro Sound Effects: the ring of keys on the Night Manager's belt
}
Config.Sounds = sounds
-- How loud, and how the mall's music carries. All of it is by ear: change freely.
Config.SOUND = {
	ambienceVolume = 0.2,
	heartbeatVolume = 0.9, -- at its loudest, with the Night Manager on top of you
	muzakVolume = 0.4,
	muzakSpeed = 0.86, -- a little slow and flat, like a tape that has played too long
	muzakNear = 18, -- studs from the atrium sign at full volume
	muzakFar = 130, -- silent beyond this
	-- The Night Manager's keys: heard from where he is, so he can be placed by
	-- ear before he is seen. Quiet while he stands still, quicker when he runs.
	keysVolume = 0.7,
	keysStill = 0.08, -- fraction of keysVolume while he is not walking
	keysChaseSpeed = 1.3, -- playback speed while he is after someone
	keysNear = 10, -- studs at full volume
	keysFar = 85, -- silent beyond this (he sees a lit flashlight from 75)
}

-- How the place looks. All of it is dressing: none of these change the rules.
Config.LOOK = {
	-- What is not lit is deep violet, not black, and far corridors fade into the
	-- same colour. Raise `ambient` if players cannot find their way; lower it
	-- and the flashlight matters more.
	ambient = Color3.fromRGB(64, 52, 92),
	fogColor = Color3.fromRGB(44, 28, 66),
	fogStart = 30,
	fogEnd = 220,
	-- Neon glows: a lower threshold means more of the picture blooms.
	bloom = { intensity = 0.7, size = 30, threshold = 1.15 },
	-- Grade: a little more contrast, colour left in so pink and teal read.
	grade = { saturation = 0.04, contrast = 0.16, brightness = -0.02, tint = Color3.fromRGB(226, 240, 238) },
	corridorAccent = Color3.fromRGB(70, 214, 200), -- teal trim in the corridors
	atriumAccent = Color3.fromRGB(255, 120, 170), -- pink round the atrium
	coveTransparency = 0.15,
	signs = 5, -- signs that should not be there, on the ground floor
	signsPerLevel = 3, -- more of them on every level down
	upsideDownPerLevel = 0.08, -- chance per level that one hangs upside down
	faultyTubes = 0.18, -- share of lit ceiling tubes that stutter
	dust = 0.6, -- share of the other lit tubes with dust drifting under them
	-- Phones and tablets: ceiling lights stop casting shadows and the dust is off.
	touchShadows = false,
	touchDust = false,
}

-- Signs that should not be there (Chloe's idea). `depth` is the shallowest level
-- a line appears on; `style` picks the colours and lettering from SignStyles.
-- Keep them from reading as instructions: nothing here should contradict a puzzle.
export type Sign = { text: string, style: string, depth: number }
export type SignStyle = { board: Color3, ink: Color3, glow: Color3, font: Enum.Font }
local function style(board: { number }, ink: { number }, glow: { number }, font: Enum.Font): SignStyle
	return {
		board = Color3.fromRGB(board[1], board[2], board[3]),
		ink = Color3.fromRGB(ink[1], ink[2], ink[3]),
		glow = Color3.fromRGB(glow[1], glow[2], glow[3]),
		font = font,
	}
end
Config.SignStyles = {
	pink = style({ 24, 14, 22 }, { 255, 130, 180 }, { 255, 90, 160 }, Enum.Font.GothamBlack),
	teal = style({ 12, 24, 26 }, { 110, 240, 225 }, { 60, 220, 205 }, Enum.Font.GothamBold),
	amber = style({ 250, 200, 40 }, { 20, 18, 12 }, { 255, 190, 40 }, Enum.Font.GothamBlack),
	red = style({ 40, 8, 10 }, { 255, 90, 80 }, { 255, 50, 50 }, Enum.Font.GothamBlack),
	office = style({ 232, 228, 214 }, { 30, 30, 36 }, { 235, 230, 215 }, Enum.Font.SourceSansBold),
	terminal = style({ 4, 10, 6 }, { 90, 255, 130 }, { 50, 220, 100 }, Enum.Font.Code),
} :: { [string]: SignStyle }
Config.Signs = {
	{ text = "SALE ENDS\nNEVER", style = "pink", depth = 0 },
	{ text = "YOU ARE HERE.\nYOU HAVE ALWAYS BEEN HERE.", style = "teal", depth = 0 },
	{ text = "PLEASE DO NOT\nCOUNT THE EXITS", style = "amber", depth = 0 },
	{ text = "THANK YOU FOR SHOPPING.\nPLEASE KEEP SHOPPING.", style = "pink", depth = 0 },
	{ text = "THIS SIGN WAS NOT HERE YESTERDAY", style = "office", depth = 0 },
	{ text = "CAUTION\nWET FLOOR  ·  DRY CEILING", style = "amber", depth = 0 },
	{ text = "CLOSING TIME\nIS A RUMOUR", style = "teal", depth = 0 },
	{ text = "SMILE.\nTHE CEILING IS WATCHING.", style = "office", depth = 0 },
	{ text = "STAFF MUST WASH HANDS\nBEFORE RETURNING TO THE DREAM", style = "office", depth = 0 },
	{ text = "LOST SHOPPERS ARE KEPT SAFE.\nKEPT.", style = "red", depth = 0 },
	{ text = "MANAGEMENT IS\nRIGHT BEHIND YOU\non this.", style = "pink", depth = 1 },
	{ text = "THE ESCALATOR\nONLY GOES DOWN", style = "amber", depth = 1 },
	{ text = "HE ONLY WANTS TO HELP", style = "red", depth = 1 },
	{ text = "THE PHONES KNOW YOUR NAME", style = "teal", depth = 1 },
	{ text = "IF YOU CAN READ THIS YOU ARE STILL ASLEEP", style = "terminal", depth = 1 },
	{ text = "REMEMBER WHERE YOU PARKED.\nYOU DID NOT DRIVE HERE.", style = "teal", depth = 2 },
	{ text = "YOUR RECEIPT IS LONGER\nTHAN YOU REMEMBER", style = "office", depth = 2 },
	{ text = "WHO IS HOLDING\nYOUR PLACE IN LINE", style = "pink", depth = 2 },
	{ text = "THERE IS NO LEVEL B6", style = "terminal", depth = 2 },
	{ text = "NO REFUNDS\nON TIME", style = "red", depth = 3 },
	{ text = "IT IS STILL TUESDAY", style = "office", depth = 3 },
	{ text = "WAKE UP", style = "terminal", depth = 3 },
} :: { Sign }
-- The scrolling ticker by the atrium.
Config.Ticker = {
	"WELCOME TO EVERMALL",
	"TODAY'S HOURS: OPEN",
	"TOMORROW'S HOURS: OPEN",
	"A SHOPPER IN A GREY COAT HAS LOST THEMSELVES. PLEASE COLLECT THEM AT LOST & FOUND",
	"THE FOOD COURT IS RESTING",
	"ALL SALES FINAL. ALL EXITS PROVISIONAL",
	"THE NIGHT MANAGER IS HAPPY TO HELP",
}

-- Store themes: name on the sign, colors, and which fixtures the store gets.
export type Theme = { name: string, wall: Color3, accent: Color3, floor: Color3, kind: string }
local function theme(name: string, kind: string, wall: { number }, accent: { number }, floor: { number }): Theme
	return {
		name = name,
		kind = kind,
		wall = Color3.fromRGB(wall[1], wall[2], wall[3]),
		accent = Color3.fromRGB(accent[1], accent[2], accent[3]),
		floor = Color3.fromRGB(floor[1], floor[2], floor[3]),
	}
end
-- The restrooms: not in the normal rotation. From level B1 down one store
-- becomes this, a block of stalls with no doors (Config.DEPTH.restroomsAt).
Config.Restroom = theme("RESTROOMS", "restroom", { 150, 158, 140 }, { 170, 215, 150 }, { 96, 104, 92 })

Config.Themes = {
	theme("LEFT SHOES ONLY", "tables", { 196, 180, 160 }, { 200, 90, 70 }, { 120, 100, 90 }),
	theme("CLOCKS, ALL WRONG", "clocks", { 70, 80, 95 }, { 240, 220, 150 }, { 60, 60, 70 }),
	theme("TOYS YOU ALMOST REMEMBER", "tables", { 235, 200, 90 }, { 90, 160, 230 }, { 200, 80, 80 }),
	theme("THE LAMP ROOM", "lamps", { 120, 90, 70 }, { 255, 200, 120 }, { 80, 60, 50 }),
	theme("MATTRESS HORIZON", "beds", { 170, 190, 210 }, { 240, 240, 250 }, { 110, 120, 140 }),
	theme("PORTRAITS WHILE YOU SLEEP", "mannequins", { 90, 70, 90 }, { 220, 180, 220 }, { 60, 50, 60 }),
	theme("VHS & FEELINGS", "tables", { 40, 50, 110 }, { 250, 220, 60 }, { 30, 30, 60 }),
	theme("ARCADE (OUT OF ORDER)", "arcade", { 30, 30, 40 }, { 255, 60, 200 }, { 20, 20, 30 }),
	theme("SOFT PRETZEL?", "tables", { 210, 170, 110 }, { 150, 90, 50 }, { 150, 120, 90 }),
	theme("FORMALWEAR FOR NO OCCASION", "mannequins", { 60, 60, 65 }, { 200, 200, 210 }, { 40, 40, 45 }),
	theme("KEYS CUT, DOORS NOT INCLUDED", "tables", { 150, 150, 140 }, { 220, 190, 80 }, { 90, 90, 85 }),
	theme("AQUARIUM SUPPLY (NO FISH)", "lamps", { 40, 90, 110 }, { 90, 220, 230 }, { 30, 60, 80 }),
	theme("GREETING CARDS FOR STRANGERS", "tables", { 230, 190, 200 }, { 230, 110, 140 }, { 160, 130, 140 }),
	theme("TRAVEL AGENCY: NOWHERE", "clocks", { 200, 210, 190 }, { 70, 130, 110 }, { 120, 130, 115 }),
	theme("PERFUME OF RAIN", "tables", { 180, 170, 200 }, { 140, 120, 220 }, { 110, 100, 130 }),
	theme("THE CARPET STORE", "beds", { 140, 70, 60 }, { 200, 150, 90 }, { 110, 50, 45 }),
	theme("PHONE BOOTHS", "booths", { 170, 60, 55 }, { 240, 230, 210 }, { 70, 70, 75 }),
	theme("SEASONAL (WHICH?)", "mannequins", { 90, 130, 90 }, { 230, 120, 60 }, { 60, 80, 60 }),
}

-- The shopping-list puzzle: every dream stocks all of these and asks for three.
-- `riddle` goes on the shopping list; `label` is the small print a player reads
-- when they pick the product up.
Config.Groceries = {
	{ name = "Canned Echoes", riddle = "You can still hear it after it is gone.", label = "Contents may repeat." },
	{ name = "Family-Size Silence", riddle = "The quietest thing in the store, in bulk.", label = "Serves a household. Do not shake." },
	{ name = "Boneless Water", riddle = "A drink with nothing hard in it. Extra nothing.", label = "Now with 0% skeleton." },
	{ name = "Tuesday, Frozen", riddle = "One day of the week, kept cold.", label = "Thaw before use. Do not refreeze the week." },
	{ name = "Whole Grain Static", riddle = "Breakfast that sounds like an untuned TV.", label = "Part of a balanced signal." },
	{ name = "Milk (Remembered)", riddle = "You drank this as a kid. You think.", label = "Best before you were born." },
	{ name = "Assorted Left Socks", riddle = "Half of every pair.", label = "Rights sold separately. They are not sold." },
	{ name = "Unscented Scent", riddle = "It smells exactly like nothing.", label = "Notes of nothing, with a hint of less." },
	{ name = "Spare Shadows, 3-Pack", riddle = "In case the lights take yours.", label = "One size fits whoever is behind you." },
	{ name = "Instant Hallway", riddle = "Just add water. Then keep walking.", label = "Makes forty feet. Door not included." },
	{ name = "Diet Gravity", riddle = "The same pull with none of the weight.", label = "You may float slightly. This is fine." },
	{ name = "Yesterday's Bread", riddle = "It was fresh once. Still on sale.", label = "Baked fresh, eventually." },
	-- Chloe's products.
	{ name = "Canned Daylight", riddle = "Open it in a dark room. Keeps for one afternoon.", label = "Do not open at night." },
	{ name = "Diet Nostalgia", riddle = "All of the longing, none of the memories.", label = "Tastes like somewhere you cannot go back to." },
	{ name = "Box of Extra Tuesdays", riddle = "For weeks that came up one day short. Sold by the box.", label = "Twelve count. No refunds on Tuesdays." },
	{ name = "Tattooed Chicken", riddle = "Poultry with a past. It will not say where it got them.", label = "Each one unique. Each one regrets it." },
	{ name = "Emergency Clams", riddle = "Break glass. Then break shell.", label = "In case of clams, these are more clams." },
}

-- The bonus job: every dream scatters all of these in the corridors and Lost &
-- Found asks for one of them. Returning it pays every player still in the mall.
Config.LostItems = {
	{ name = "Red Umbrella", hint = "something to keep the rain off", color = Color3.fromRGB(215, 50, 50) },
	{ name = "One-Eyed Teddy Bear", hint = "a bear that has seen too much", color = Color3.fromRGB(150, 105, 70) },
	{ name = "Music Box", hint = "a tune kept in a box", color = Color3.fromRGB(215, 185, 95) },
	{ name = "Left Roller Skate", hint = "half a pair of wheels", color = Color3.fromRGB(90, 190, 225) },
	{ name = "Empty Birdcage", hint = "a home with nobody in it", color = Color3.fromRGB(205, 205, 215) },
}

Config.SaleColors = {
	{ name = "Red", color = Color3.fromRGB(225, 60, 60) },
	{ name = "Blue", color = Color3.fromRGB(70, 125, 235) },
	{ name = "Green", color = Color3.fromRGB(80, 205, 115) },
	{ name = "Yellow", color = Color3.fromRGB(245, 215, 70) },
}

Config.Announcements = {
	"Attention shoppers: the mall closed several years ago.",
	"Would the owner of a recurring dream please come to the atrium.",
	"A reminder that the food court has moved. It will move again.",
	"Shoppers are asked not to look for the stairs. There have never been stairs.",
	"Lost children may be collected from Lost and Found. So may lost adults.",
	"Pleasant Goods thanks you for shopping. Pleasant Goods has always thanked you.",
	"The Night Manager is on the floor and happy to help.",
	"If you recognise this hallway, please keep that to yourself.",
	"Shoppers are reminded not to turn their backs on the displays.",
}

-- COLLECTIONS. Sets a player fills in by playing; each new entry pays a little
-- and a finished set pays its reward once. Nothing is random or bought.
--   lost      an item the team returned to Lost & Found (everyone inside is credited)
--   floors    a level the player woke up from
--   specials  a "tonight's special" the player woke up from
export type Collection = { id: string, name: string, entries: { string }, each: number, tokens: number, item: string }
local lostNames: { string } = {}
for _, item in Config.LostItems do
	table.insert(lostNames, item.name)
end
local floorNames: { string } = {}
for depth = 0, Config.DEPTH.max do
	table.insert(floorNames, Config.levelName(depth))
end
local specialNames: { string } = {}
for _, m in Config.Modifiers do
	if m.name ~= "" then
		table.insert(specialNames, m.name)
	end
end
Config.Collections = {
	{ id = "lost", name = "Lost Property Catalogue", entries = lostNames, each = 15, tokens = 300, item = "title_clerk" },
	{ id = "floors", name = "Every Floor", entries = floorNames, each = 25, tokens = 400, item = "trail_elevator" },
	{ id = "specials", name = "Tonight's Specials", entries = specialNames, each = 20, tokens = 300, item = "beam_special" },
} :: { Collection }
Config.COLLECTIONS_ENABLED = true

-- THE WEEKLY ROTATION. Each week (UTC, counted from 1 January 1970) one of
-- tonight's specials is featured: it comes up more often, and a dream running
-- it earns extra Club Points. One cosmetic is also on sale that week only; it
-- comes round again when the rotation does, and the shop says how many days
-- are left. `shift` moves the rotation on by whole weeks (events, testing).
Config.WEEKLY = {
	enabled = true,
	specials = { "blackout", "doubleshift", "clearance", "stocktake" },
	weight = 3, -- the featured special's weight in the draw this week (usually 1)
	points = 1.5, -- Club Points multiplier in a dream running the featured special
	weeks = 4, -- length of the cosmetic rotation: entries carry week = 1..weeks
	shift = 0,
}
function Config.weekly(): { week: number, special: string, slot: number, daysLeft: number }
	local seconds = os.time() + Config.WEEKLY.shift * 604800
	local week = math.floor(seconds / 604800)
	return {
		week = week,
		special = Config.WEEKLY.specials[week % #Config.WEEKLY.specials + 1],
		slot = week % Config.WEEKLY.weeks + 1,
		daysLeft = math.max(1, math.ceil(((week + 1) * 604800 - seconds) / 86400)),
	}
end
-- Whether a cosmetic entry can be bought right now (weekly ones only in their week).
function Config.onSale(entry: { week: number? }): boolean
	return entry.week == nil or (Config.WEEKLY.enabled and entry.week == Config.weekly().slot)
end

-- THE DAILY DEAL. Each day (UTC) every shopper is offered one thing at a
-- discount, once: a beam, trail or title that is always in the shop and that
-- they do not own yet. The order moves on with the day, so two shoppers who
-- own the same things see the same deal. Someone who owns the lot is offered a
-- Wake-Up Token instead. Bought through the deal only: the server checks the
-- deal it is asked for is still today's, so nobody pays a price they were not
-- shown. `shift` moves the calendar on by whole days (events, testing).
Config.DEAL = {
	enabled = true,
	off = 40, -- per cent off
	fallback = "wakeup", -- the id of the Wake-Up Token deal
	shift = 0,
}
export type Deal = { day: number, id: string, name: string, was: number, cost: number, left: number, sold: boolean }
-- A price with the deal's discount taken off, to the nearest 5 Mall Tokens.
function Config.dealPrice(cost: number): number
	return math.max(5, math.floor(cost * (100 - Config.DEAL.off) / 500 + 0.5) * 5)
end
-- Today's deal for a shopper who owns `owned` and last bought a deal on day
-- `boughtDay`. `sold` is true (and `id` empty) once today's has been bought;
-- `left` is the number of seconds until the next one.
function Config.deal(owned: { [string]: boolean }, boughtDay: number?): Deal
	local seconds = os.time() + Config.DEAL.shift * 86400
	local day = math.floor(seconds / 86400)
	local deal: Deal = { day = day, id = "", name = "", was = 0, cost = 0, left = (day + 1) * 86400 - seconds, sold = boughtDay == day }
	if deal.sold then
		return deal
	end
	local pool: { { id: string, name: string, cost: number } } = {}
	for _, group in { { Config.Beams, "%s Beam" }, { Config.Trails, "%s" }, { Config.Titles, "%s Title" } } :: { any } do
		for _, entry in group[1] do
			if entry.cost > 0 and entry.week == nil then
				table.insert(pool, { id = entry.id, name = string.format(group[2], entry.name), cost = entry.cost })
			end
		end
	end
	-- Start somewhere different each day and take the first thing not owned yet.
	local start = (day * 2654435761) % 4294967296 % #pool
	for i = 0, #pool - 1 do
		local entry = pool[(start + i) % #pool + 1]
		if not owned[entry.id] then
			deal.id, deal.name, deal.was = entry.id, entry.name, entry.cost
			break
		end
	end
	if deal.id == "" then
		deal.id, deal.name, deal.was = Config.DEAL.fallback, "1 Wake-Up Token", Config.REVIVE_TOKEN_COST
	end
	deal.cost = Config.dealPrice(deal.was)
	return deal
end
-- "5 h 12 min", for the time a deal has left.
function Config.dealEnds(left: number): string
	local minutes = math.max(1, math.ceil(left / 60))
	return if minutes >= 60 then string.format("%d h %02d min", minutes // 60, minutes % 60) else string.format("%d min", minutes)
end

-- Sitting out: a player in the lot can ask to stay there when the doors open,
-- to shop, change jobs or wait for a friend. They can still walk in through
-- the doors while the dream is young, as anyone arriving late can. If
-- everybody is sitting out, no dream starts. Not saved: it ends when they
-- press JOIN IN or leave.
Config.SITOUT = { enabled = true }

-- PRIVATE SERVERS. The owner of a private server is its host, and picks
-- tonight's special for everyone on it from the shop: any of them, regular
-- hours, or back to the usual draw. It only applies while the host is on the
-- server. Private servers themselves are switched on, and priced, in Creator
-- Hub; this is what makes one worth having. `studio` lets the player in a
-- Studio playtest try the host's row. Set `advertise` once private servers are
-- on, and everyone else is shown a line about them in the shop.
Config.HOST = {
	enabled = true,
	studio = true,
	advertise = false,
}

-- One-tap feedback: every receipt asks how the dream was, with a button for
-- each answer and nothing to type. An answer is counted (in a data store of
-- its own, across servers) and sent to Roblox analytics as a custom event
-- named Feedback_<id>, valued with the level it was given on. The owner of the
-- game is shown the running count when they join. Meant for the playtest; it
-- can stay on after launch as a cheap read on difficulty.
Config.FEEDBACK = {
	enabled = true,
	store = "Evermall_Feedback_v1",
	choices = {
		{ id = "fun", text = "FUN" },
		{ id = "hard", text = "TOO HARD" },
		{ id = "easy", text = "TOO EASY" },
		{ id = "lost", text = "CONFUSING" },
	},
}

-- Employee of the Night: when a dream that two or more shoppers came into
-- ends, whoever did the most jobs themselves is named to the server and paid.
-- A job is a step somebody personally did: a fuse found, a phone answered, a
-- clock punched, a parcel returned, a cabinet beaten, a photo taken, a
-- checkout, the security desk, the breaker, the lost property handed in. A
-- rescue counts double. A tie names everyone on the top score.
Config.AWARD = {
	enabled = true,
	minShoppers = 2,
	minJobs = 2, -- the winner has to have done at least this many
	tokens = 25,
	rescue = 2, -- jobs a rescue counts as, per shopper claimed
	title = "title_ofyear", -- earned at the title's `need` awards
}

-- What's new: a short notice shown once, out in the lot, to players who have
-- been in the mall before. Raise `id` whenever the lines change and everyone
-- who has not seen that number gets the notice again. Brand-new players are
-- not shown it: the whole mall is new to them. Keep each line under 58
-- characters so it fits on one row.
Config.NEWS = {
	enabled = true,
	id = 3,
	title = "NEW AT EVERMALL",
	lines = {
		"Today's deal: one thing in the shop is 40% off, every day.",
		"Tell us how a dream went: one tap on your receipt.",
		"Security cameras from level B1. Keep out of the red light.",
		"New puzzle: sit in all three lit photo booths.",
		"Caught? Lost & Found lets you out once, after 40 seconds.",
		"Every wake-up receipt has a scratch card on it.",
		"New special: the Back Rooms. Wrong door, better pay.",
		"Night Shift: sign up in the shop and hunt the others.",
	},
}

-- The form: a shopper helped to Lost & Found is let out again by themselves
-- after `seconds`, `perDream` times in a dream. A teammate at the desk or a
-- Wake-Up Token is still the quick way out, and the only way after that. It is
-- there for small servers: without it a player on their own gets one life and
-- then watches the dream end. While a form is being processed the dream does
-- not end for want of shoppers.
Config.PAPERWORK = {
	enabled = true,
	seconds = 40,
	perDream = 1,
}

-- The photo puzzle, an eighth stamp puzzle kept out of Config.Objectives so it
-- can be switched off on its own: three lit photo booths stand in the
-- corridors, and the team has to have a picture taken in each. A booth hides
-- whoever is in it as usual, but the flash brings the Night Manager to it.
Config.PHOTOS = {
	enabled = true,
	booths = 3,
}

-- Security cameras: from level B1 down, a few corridor ceilings carry a camera
-- that sweeps a red light across the floor. A shopper who stays in the light
-- for `spotSeconds` is reported, and the Night Manager walks to that spot.
-- Hiding in a photo booth keeps a shopper off camera. The sweep is worked out
-- from the server clock on both sides (see Config.cameraYaw), so the light a
-- player sees is exactly where the server is looking.
Config.CAMERAS = {
	enabled = true,
	fromLevel = 1, -- none on the ground floor, where new players learn the mall
	count = 2, -- cameras on the first level that has them
	perLevel = 1, -- one more for every level below that
	range = 17, -- studs across the floor from under the camera
	halfAngle = 30, -- degrees either side of where it points
	lightAngle = 45, -- the red spotlight's cone: its pool on the floor is a little larger than what the camera counts
	sweep = 60, -- degrees it swings either side of its resting direction
	period = 12, -- seconds for a full swing there and back
	spotSeconds = 1, -- time in the light before a shopper is reported
	rest = 12, -- seconds a camera stays dark after reporting someone
}
-- Where a camera points (radians about the vertical) at server time `t`.
function Config.cameraYaw(base: number, phase: number, t: number): number
	return base + math.rad(Config.CAMERAS.sweep) * math.sin(t / Config.CAMERAS.period * 2 * math.pi + phase)
end
-- True when a camera pointing along `yaw` has the floor point `at` in its
-- light, from the floor point `base` under it. The server reports on this and
-- the client warns on it, so both use the one sum.
function Config.cameraSees(base: Vector3, yaw: number, at: Vector3): boolean
	local to = Vector3.new(at.X - base.X, 0, at.Z - base.Z)
	if to.Magnitude > Config.CAMERAS.range then
		return false
	end
	return to.Magnitude < 1 or to.Unit:Dot(Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))) >= math.cos(math.rad(Config.CAMERAS.halfAngle))
end
-- How long a camera needs to report a shopper doing `job`.
function Config.cameraSeconds(job: any): number
	return Config.CAMERAS.spotSeconds * (if job == "job_electrician" and Config.JOB.enabled then Config.JOB.cameraSlow else 1)
end
-- How many cameras a level has.
function Config.cameraCount(level: number): number
	if not Config.CAMERAS.enabled or level < Config.CAMERAS.fromLevel then
		return 0
	end
	return Config.CAMERAS.count + (level - Config.CAMERAS.fromLevel) * Config.CAMERAS.perLevel
end

-- Holding the elevator: when nobody wakes up from a dream below the ground
-- floor, the next dream is back on the ground floor. Until that dream starts,
-- any one player can pay Mall Tokens to have it start on the level just lost.
Config.ELEVATOR = {
	enabled = true,
	perLevel = 100, -- Mall Tokens for each level held: level B3 costs three times this
}

-- Scratch cards: one is stapled to the receipt every time a player wakes up.
-- The prize is drawn (and handed over) on the server as the receipt is sent;
-- scratching only reveals it. Cards are earned by playing and cannot be bought,
-- which keeps them clear of Roblox's rules for paid random items. Prizes are
-- listed best first; `odds` are out of 1000 and add up to 1000.
export type ScratchPrize = { id: string, odds: number, text: string, tokens: number, revives: number, scares: number, item: string? }
local scratchPrizes: { ScratchPrize } = {
	-- The trail once, then its token value for anyone who already has it.
	{ id = "trail", odds = 5, text = "THE LUCKY TICKET TRAIL", tokens = 500, revives = 0, scares = 0, item = "trail_lucky" },
	{ id = "jackpot", odds = 15, text = "250 MALL TOKENS", tokens = 250, revives = 0, scares = 0 },
	{ id = "wake", odds = 40, text = "1 WAKE-UP TOKEN", tokens = 0, revives = 1, scares = 0 },
	{ id = "scare", odds = 90, text = "1 JUMP SCARE", tokens = 0, revives = 0, scares = 1 },
	{ id = "fifty", odds = 250, text = "50 MALL TOKENS", tokens = 50, revives = 0, scares = 0 },
	{ id = "twenty", odds = 600, text = "20 MALL TOKENS", tokens = 20, revives = 0, scares = 0 },
}
Config.SCRATCH = {
	enabled = true,
	prizes = scratchPrizes,
	luckyFrom = 3, -- from this level down a card is drawn twice and the better prize kept
	announce = 2, -- the best this-many prizes are told to the whole server when scratched
	force = -1, -- 0 to 1 uses that draw for every card (events, testing); -1 is normal play
}

-- Staff training: a new shopper's first goals, each paid once, ever. The step
-- still to do shows under the clock inside a dream. `key` and `touch` are how
-- to do it with a keyboard and on a touch screen, where the two differ.
export type TrainingStep = { id: string, text: string, key: string?, touch: string?, done: string, tokens: number }
local trainingSteps: { TrainingStep } = {
	{ id = "light", text = "Switch your flashlight on", key = "F", touch = "the LIGHT button", done = "flashlight", tokens = 10 },
	{ id = "run", text = "Run for a moment", key = "hold Shift", touch = "the RUN button", done = "running", tokens = 10 },
	{ id = "hide", text = "Step into a photo booth to hide", done = "hiding", tokens = 15 },
	{ id = "stamp", text = "Earn a loyalty stamp with your team", done = "first stamp", tokens = 15 },
	{ id = "escape", text = "Wake up: leave by the exit once it opens", done = "waking up", tokens = 50 },
}
Config.TRAINING = {
	enabled = true,
	steps = trainingSteps,
	bonus = 100, -- Mall Tokens for finishing all of them
	title = "title_trained",
}

-- Payday: Mall Tokens for time spent in the game today, paid as the minutes
-- pass (the clock keeps running in the lot and in a dream, and carries over if
-- the player leaves and comes back the same UTC day). The 10-minute packet is
-- the big early one on purpose: Roblox counts a paying player towards Creator
-- Rewards only after ten minutes of play that day.
export type PayPacket = { minutes: number, tokens: number, revives: number }
local payPackets: { PayPacket } = {
	{ minutes = 5, tokens = 15, revives = 0 },
	{ minutes = 10, tokens = 50, revives = 0 },
	{ minutes = 20, tokens = 50, revives = 0 },
	{ minutes = 30, tokens = 75, revives = 1 },
}
Config.PAYDAY = {
	enabled = true,
	packets = payPackets,
}

return Config

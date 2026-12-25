-- Bot playthrough of EVERMALL under the mock engine (see mock_roblox.luau).
-- Part 1 checks the generated mall's geometry over many seeds.
-- Part 2 boots the real server script and plays whole rounds with bots.
-- `Mock` and `modules` are provided by tools/run_tests.py.

local checks = 0
local function expect(condition, message)
	checks += 1
	if not condition then
		Mock.fail(message)
	end
end

local cache = {}
require = function(inst)
	if cache[inst] == nil then
		local fn = modules[inst.Name]
		assert(fn, "no module named " .. tostring(inst.Name))
		cache[inst] = fn(inst)
	end
	return cache[inst]
end

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")

local function child(class, name, parent)
	local inst = Instance.new(class)
	inst.Name = name
	inst.Parent = parent
	return inst
end
local shared = child("Folder", "Shared", ReplicatedStorage)
child("ModuleScript", "Config", shared)
child("ModuleScript", "Layout", shared)
local evermall = child("Folder", "Evermall", ServerScriptService)
for _, name in { "Build", "Data", "Lobby", "Mall", "Manager" } do
	child("ModuleScript", name, evermall)
end
local mainScript = child("Script", "Main", evermall)

local Config = require(shared.Config)
local Layout = require(shared.Layout)
local Mall = require(evermall.Mall)

local CELL = Layout.CELL

-------------------------------------------------------------------------------
-- Part 1: geometry, over many seeds
-------------------------------------------------------------------------------
local PASSABLE_FILLERS = { Shutter = true, SecurityDoor = true, LostBars = true, ExitDoor = true }

-- Solid parts bucketed by cell so point tests are fast.
local function bucketSolids(folder)
	local buckets = {}
	for _, part in folder:GetDescendants() do
		if part:IsA("BasePart") and part.CanCollide and not PASSABLE_FILLERS[part.Name] then
			local half = part.Size / 2
			local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
			for _, sx in { -1, 1 } do
				for _, sy in { -1, 1 } do
					for _, sz in { -1, 1 } do
						local corner = part.CFrame * Vector3.new(half.X * sx, half.Y * sy, half.Z * sz)
						minX, maxX = math.min(minX, corner.X), math.max(maxX, corner.X)
						minZ, maxZ = math.min(minZ, corner.Z), math.max(maxZ, corner.Z)
					end
				end
			end
			local x0, z0 = Layout.cellAt(minX, minZ)
			local x1, z1 = Layout.cellAt(maxX, maxZ)
			for x = x0, x1 do
				for z = z0, z1 do
					local key = Layout.key(x, z)
					buckets[key] = buckets[key] or {}
					table.insert(buckets[key], part)
				end
			end
		end
	end
	return buckets
end

local function solidAt(buckets, point)
	local x, z = Layout.cellAt(point.X, point.Z)
	local list = buckets[Layout.key(x, z)]
	if list then
		for _, part in list do
			local p = part.CFrame:PointToObjectSpace(point)
			local half = part.Size / 2
			if math.abs(p.X) < half.X and math.abs(p.Y) < half.Y and math.abs(p.Z) < half.Z then
				return part
			end
		end
	end
	return nil
end

-- First solid part touching a walking corridor from a to b (3 studs wide, 9.5 high).
local function blocked(buckets, a, b)
	local delta = b - a
	local length = delta.Magnitude
	local dir = delta / length
	local side = Vector3.new(-dir.Z, 0, dir.X)
	for step = 0, math.floor(length) do
		local base = a + dir * step
		for _, lateral in { -1.5, 0, 1.5 } do
			for _, height in { 0.5, 2.5, 5, 7.5, 9.5 } do
				local hit = solidAt(buckets, base + side * lateral + Vector3.new(0, height, 0))
				if hit then
					return hit
				end
			end
		end
	end
	return nil
end

local function center(c)
	local wx, wz = Layout.center(c.x, c.z)
	return Vector3.new(wx, 0, wz)
end

local SEEDS = 40
local partTotal = 0
for seed = 1, SEEDS do
	local built = Mall.build(seed * 7919)
	local layout = built.layout
	local buckets = bucketSolids(built.folder)
	local tag = "seed " .. seed .. ": "

	local parts = 0
	for _, d in built.folder:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
		end
	end
	partTotal += parts

	expect(#built.products == #Config.Groceries, tag .. "every grocery is stocked")
	expect(#built.registers == 2, tag .. "two registers")
	expect(#built.fuses == 3, tag .. "three fuses, got " .. #built.fuses)
	expect(#built.batteries == 5, tag .. "five batteries, got " .. #built.batteries)
	expect(#built.booths >= 5, tag .. "at least five hiding booths, got " .. #built.booths)
	expect(#layout.gates == 12, tag .. "twelve shutters")
	expect(#layout.stores == 17, tag .. "seventeen themed stores, got " .. #layout.stores)
	expect(string.match(built.code, "^%d%d%d%d$") ~= nil, tag .. "four-digit code")

	-- Every opening a player may walk through is actually clear, both ways.
	local openings = 0
	for _, c in layout.cells do
		for _, d in Layout.DIRS do
			local n = layout.cells[Layout.key(c.x + d[1], c.z + d[2])]
			if n then
				local door = layout.doors[Layout.edge(c.x, c.z, n.x, n.z)]
				local open = door ~= nil or (c.kind == "corridor" and n.kind == "corridor") or (c.kind == "super" and n.kind == "super")
				local a, b = center(c), center(n)
				local mid = (a + b) / 2
				if open then
					openings += 1
					local hit = blocked(buckets, a, mid)
					expect(hit == nil, tag .. "path " .. c.key .. " -> " .. n.key .. " is blocked by " .. tostring(hit and hit.Name))
				else
					-- and every wall really is a wall
					local wall = solidAt(buckets, mid + Vector3.new(0, 4, 0))
					expect(wall ~= nil, tag .. "missing wall between " .. c.key .. " and " .. n.key)
				end
			else
				local mid = center(c) + Vector3.new(d[1] * CELL / 2, 4, d[2] * CELL / 2)
				expect(solidAt(buckets, mid) ~= nil, tag .. "mall is open to the void at " .. c.key)
			end
		end
	end

	-- Every room can be reached from the atrium once its door is open.
	for key, c in layout.cells do
		local reachable = false
		if c.kind == "security" or c.kind == "lost" or c.kind == "exit" then
			reachable = true -- gated on purpose, checked by the playthrough
		else
			reachable = Layout.path(layout, layout.atrium, key, {}) ~= nil
		end
		expect(reachable, tag .. "cell " .. key .. " (" .. c.kind .. ") cannot be reached")
	end

	-- Shutters never cut the corridors apart.
	local rng = Random.new(seed)
	for _ = 1, 10 do
		local closed = Layout.pickClosedGates(layout, rng, Config.CLOSED_GATES)
		local count = 0
		for _ in closed do
			count += 1
		end
		expect(count == Config.CLOSED_GATES, tag .. "closed " .. count .. " shutters")
		expect(Layout.corridorsConnected(layout, closed), tag .. "shutters split the mall")
		for _, store in layout.stores do
			expect(Layout.path(layout, layout.atrium, store.key, closed) ~= nil, tag .. "store cut off by shutters")
		end
	end

	-- Everything with a prompt can be stood next to: there is a free spot within
	-- reach that has a clear straight walk to the middle of its room.
	for _, d in built.folder:GetDescendants() do
		if d.ClassName == "ProximityPrompt" then
			local part = d.Parent
			local pos = part.Position
			local cx, cz = Layout.cellAt(pos.X, pos.Z)
			local cell = layout.cells[Layout.key(cx, cz)]
			expect(cell ~= nil, tag .. part.Name .. " prompt is outside the mall")
			local ok = false
			if cell then
				local middle = center(cell)
				for _, radius in { 3, 5, 7 } do
					for i = 0, 15 do
						local angle = i / 16 * math.pi * 2
						local spot = Vector3.new(pos.X + math.cos(angle) * radius, 3, pos.Z + math.sin(angle) * radius)
						local sx, sz = Layout.cellAt(spot.X, spot.Z)
						if not ok and sx == cx and sz == cz and (spot - pos).Magnitude <= d.MaxActivationDistance - 0.5 then
							if not solidAt(buckets, spot) and not blocked(buckets, Vector3.new(spot.X, 0, spot.Z), middle) then
								ok = true
							end
						end
					end
				end
			end
			expect(ok, tag .. part.Name .. " prompt cannot be reached")
		end
	end

	built.folder:Destroy()
end
print(string.format("geometry: %d seeds, about %d parts per mall, %d checks so far", SEEDS, partTotal // SEEDS, checks))

-------------------------------------------------------------------------------
-- Part 2: boot the real server and play
-------------------------------------------------------------------------------
task.spawn(modules.Main, mainScript)

local state = ReplicatedStorage:FindFirstChild("GameState")
local net = ReplicatedStorage:FindFirstChild("Net")
expect(state ~= nil and net ~= nil, "server created GameState and Net")
local lot = workspace:FindFirstChild("ParkingLot")
expect(lot ~= nil and lot:FindFirstChild("LobbySpawn") ~= nil, "lobby exists with a spawn")

local nextId = 100
local function addBot(name)
	nextId += 1
	local p = Instance.new("Player")
	p.Name = name
	p.DisplayName = name
	p.UserId = nextId
	p.MembershipType = Enum.MembershipType.None
	p.Parent = Players
	local function spawn()
		local old = p.Character
		if old then
			old:Destroy()
		end
		local m = Instance.new("Model")
		m.Name = name
		local root = child("Part", "HumanoidRootPart", m)
		root.Size = Vector3.new(2, 2, 1)
		root.CFrame = CFrame.new(Config.LOBBY_CENTER + Vector3.new(0, 3, -10))
		local head = child("Part", "Head", m)
		head.Size = Vector3.new(1.2, 1.2, 1.2)
		head.CFrame = root.CFrame * CFrame.new(0, 1.6, 0)
		child("Humanoid", "Humanoid", m)
		m.PrimaryPart = root
		m.Parent = workspace
		p.Character = m
		p.CharacterAdded:Fire(m)
	end
	Players.PlayerAdded:Fire(p)
	spawn()
	return p, spawn
end

local function rootOf(p)
	return p.Character:FindFirstChild("HumanoidRootPart")
end
local function cellOf(p)
	local pos = rootOf(p).Position
	return Layout.key(Layout.cellAt(pos.X, pos.Z))
end
local function place(p, pos)
	p.Character:PivotTo(CFrame.new(pos + Vector3.new(0, 3, 0)))
end
local function send(p, kind, arg)
	net.OnServerEvent:Fire(p, kind, arg)
	Mock.advance(0.2) -- respect the server's per-player rate limit
end
local function status(p)
	return p:GetAttribute("Status")
end
local function named(name)
	local out = {}
	local mall = workspace:FindFirstChild("Mall")
	if mall then
		for _, d in mall:GetDescendants() do
			if d.Name == name then
				table.insert(out, d)
			end
		end
	end
	return out
end
local function promptOf(part)
	return part:FindFirstChildOfClass("ProximityPrompt")
end
local function toasted(fragment, sinceIndex)
	for i = sinceIndex + 1, #Mock.sent do
		local args = Mock.sent[i].args
		if args[1] == "Toast" and string.find(args[2], fragment, 1, true) then
			return true
		end
	end
	return false
end
local function sawMessage(kind, sinceIndex)
	for i = sinceIndex + 1, #Mock.sent do
		if Mock.sent[i].args[1] == kind then
			return true
		end
	end
	return false
end
local function waitFor(limit, predicate)
	local waited = 0
	while waited < limit and #Mock.failures == 0 do
		if predicate() then
			return waited
		end
		Mock.advance(0.5)
		waited += 0.5
	end
	return nil
end
local function cellCenter(key)
	local x, z = string.match(key, "^(%-?%d+),(%-?%d+)$")
	local wx, wz = Layout.center(tonumber(x), tonumber(z))
	return Vector3.new(wx, 0, wz)
end

local alice, respawnAlice = addBot("Alice")
local bob = addBot("Bob")
expect(status(alice) == "Lobby", "new players start in the lobby")
expect(alice:GetAttribute("Tokens") ~= nil and alice:GetAttribute("Tokens") > 0, "daily reward granted on first join")
expect(alice:GetAttribute("Revives") == Config.STARTING_REVIVES, "starting wake-up tokens")
expect(alice.Character:FindFirstChild("Flashlight", true) ~= nil, "flashlight attached to the character")
expect(alice:FindFirstChild("leaderstats") ~= nil, "leaderboard stats exist")

------------------------------ Round 1: full solve ----------------------------
expect(waitFor(40, function()
	return state:GetAttribute("Phase") == "Dream"
end) ~= nil, "round 1 starts after the intermission")
Mock.advance(1.5)
expect(status(alice) == "Active" and status(bob) == "Active", "both bots are in the dream")
expect(cellOf(alice) == "4,4" and cellOf(bob) == "4,4", "bots were moved to the atrium, got " .. cellOf(alice))
expect(#named("Shutter") == 12, "shutters built")

-- Stamp 1: map the riddles on the HUD back to product names, like a player would.
local riddles = string.split(state:GetAttribute("List"), "\n")
expect(#riddles == 3, "three riddles on the shopping list")
local wanted, unwanted = {}, nil
for _, item in Config.Groceries do
	if table.find(riddles, item.riddle) then
		wanted[item.name] = true
	elseif not unwanted then
		unwanted = item.name
	end
end
local shelves = {}
for _, part in named("Grocery") do
	shelves[promptOf(part).ObjectText] = part
end
local mark = #Mock.sent
place(alice, cellCenter("4,1"))
promptOf(shelves[unwanted]).Triggered:Fire(alice)
for name in wanted do
	promptOf(shelves[name]).Triggered:Fire(alice)
end
expect(shelves[unwanted].Transparency == 1, "picked items leave the shelf")
local register = named("Register")[1]
promptOf(register).Triggered:Fire(alice)
expect(state:GetAttribute("Cart") == "", "a wrong cart is emptied")
expect(shelves[unwanted].Transparency == 0 and promptOf(shelves[unwanted]).Enabled, "wrong cart is restocked")
expect(toasted("restocked", mark), "players are told the cart was wrong")
expect(state:GetAttribute("Stamp1") ~= true, "no stamp for a wrong cart")
for name in wanted do
	promptOf(shelves[name]).Triggered:Fire(bob)
end
local tokensBefore = alice:GetAttribute("Tokens")
promptOf(register).Triggered:Fire(alice)
expect(state:GetAttribute("Stamp1") == true, "stamp 1 from a correct cart")
expect(alice:GetAttribute("Tokens") == tokensBefore + Config.REWARD.stamp, "stamp pays Mall Tokens")

-- Stamp 2: read the directory order and the sale tags.
local directory = named("Directory")[1]
local slots = {}
for _, d in directory:GetDescendants() do
	if d.ClassName == "TextLabel" and d.BackgroundColor3 and tonumber(d.Text) then
		slots[tonumber(d.Text)] = d.BackgroundColor3
	end
end
expect(#slots == 4, "directory shows four colours")
local code = ""
for slot = 1, 4 do
	for _, tagPart in named("SaleTag") do
		if tagPart.Color == slots[slot] then
			local label = tagPart:FindFirstChild("Text", true)
			code ..= string.match(label.Text, "%d")
		end
	end
end
expect(#code == 4, "sale tags give a four digit code, got '" .. code .. "'")
local keypadPart = named("Keypad")[1]
local door = named("SecurityDoor")[1]
mark = #Mock.sent
promptOf(keypadPart).Triggered:Fire(alice)
expect(sawMessage("Keypad", mark), "keypad opens for the player")
local wrong = if code == "0000" then "1111" else "0000"
place(alice, cellCenter("4,4"))
send(alice, "Code", code)
expect(door.CanCollide == true, "code is refused from across the mall")
place(alice, keypadPart.Position - Vector3.new(-3, keypadPart.Position.Y, 0))
mark = #Mock.sent
send(alice, "Code", wrong)
expect(door.CanCollide == true and toasted("Wrong code", mark), "wrong code keeps the door shut")
send(alice, "Code", code)
expect(door.CanCollide == true, "code entry has a cooldown")
Mock.advance(3)
send(alice, "Code", "12")
send(alice, "Code", code)
expect(door.CanCollide == false, "right code opens the security office")
local machine = named("StampMachine")[1]
promptOf(machine).Triggered:Fire(alice)
expect(state:GetAttribute("Stamp2") == true, "stamp 2 from the security desk")

-- Stamp 3: fuses.
local breaker = named("Breaker")[1]
promptOf(breaker).Triggered:Fire(alice)
expect(state:GetAttribute("Stamp3") ~= true, "breaker needs fuses")
for _, fuse in named("Fuse") do
	promptOf(fuse).Triggered:Fire(bob)
end
expect(state:GetAttribute("Fuses") == 3 and #named("Fuse") == 0, "three fuses collected")
expect(state:GetAttribute("ExitOpen") ~= true, "exit stays shut until the last stamp")
promptOf(breaker).Triggered:Fire(alice)
expect(state:GetAttribute("Stamp3") == true, "stamp 3 from the breaker")
expect(state:GetAttribute("ExitOpen") == true, "exit opens with three stamps")
expect(named("ExitDoor")[1].CanCollide == false, "exit door lets players through")

-- Battery pickup and flashlight.
bob:SetAttribute("Battery", 20)
promptOf(named("Battery")[1]).Triggered:Fire(bob)
expect(bob:GetAttribute("Battery") == 20 + Config.BATTERY_PICKUP, "battery pickup tops up")
send(bob, "Flash")
expect(bob:GetAttribute("FlashOn") == true, "flashlight switches on")

-- The Night Manager: Alice waits in the security office, Bob stands in the open.
place(alice, cellCenter("1,4"))
place(bob, cellCenter("4,2"))
local caughtAfter = waitFor(240, function()
	return status(bob) == "Lost"
end)
expect(caughtAfter ~= nil, "the Night Manager finds a lit player standing in a corridor")
Mock.advance(0.5)
expect(cellOf(bob) == "7,4", "caught players go to Lost & Found, got " .. cellOf(bob))
expect(status(alice) == "Active" and cellOf(alice) == "1,4", "a player in the locked office is left alone")
expect(bob:GetAttribute("Battery") < 70, "battery drains while the light is on")
print(string.format("  Night Manager caught Bob after %.0f s", caughtAfter or -1))

-- Rescue from Lost & Found.
promptOf(named("ClaimDesk")[1]).Triggered:Fire(alice)
Mock.advance(0.3)
expect(status(bob) == "Active" and cellOf(bob) == "6,4", "claiming frees the lost player into the corridor, got " .. cellOf(bob))

-- Hiding: the Night Manager walks the floor for two minutes and Bob stays safe.
local boothPart = named("BoothCurtain")[1]
place(bob, boothPart.Position - Vector3.new(0, boothPart.Position.Y, 0))
promptOf(boothPart).Triggered:Fire(bob)
expect(bob:GetAttribute("Hidden") == true and rootOf(bob).Anchored == true, "player hides in a booth")
Mock.advance(120)
expect(status(bob) == "Active", "a hidden player is not caught")
promptOf(boothPart).Triggered:Fire(bob)
expect(bob:GetAttribute("Hidden") == false and rootOf(bob).Anchored == false, "player steps out of the booth")

-- The mall shifts on its own.
expect(sawMessage("Shift", 0), "the mall has shifted at least once by now")
local down = 0
for _, shutter in named("Shutter") do
	if shutter.Position.Y < Config.WALL_HEIGHT then
		down += 1
	end
end
expect(down == Config.CLOSED_GATES, "after a shift " .. down .. " shutters are down")

-- Caught again, then a Wake-Up Token.
place(bob, cellCenter("4,2"))
send(bob, "Flash")
expect(waitFor(240, function()
	return status(bob) == "Lost"
end) ~= nil, "Bob is caught a second time")
local revives = bob:GetAttribute("Revives")
send(bob, "Revive")
Mock.advance(0.3)
expect(status(bob) == "Active" and bob:GetAttribute("Revives") == revives - 1, "a Wake-Up Token returns the player")
expect(cellOf(bob) == "4,4", "revived players return to the atrium")

-- Escape.
local exitLight = named("ExitLight")[1]
tokensBefore = alice:GetAttribute("Tokens")
exitLight.Touched:Fire(rootOf(alice))
expect(status(alice) == "Escaped", "touching the exit light wakes the player")
expect(alice:GetAttribute("Escapes") == 1 and alice:GetAttribute("Tokens") == tokensBefore + Config.REWARD.escape, "escape is recorded and paid")
exitLight.Touched:Fire(rootOf(bob))
expect(waitFor(30, function()
	return state:GetAttribute("Phase") == "Intermission"
end) ~= nil, "the round ends once everyone is out")
Mock.advance(1)
expect(workspace:FindFirstChild("Mall") == nil, "the old mall is removed")
expect(status(alice) == "Lobby" and status(bob) == "Lobby", "everyone is back in the lobby")
expect(rootOf(alice).Position.Z < -1000, "escaped players are back in the parking lot")
local owned = alice:GetAttribute("Owned")
expect(string.find(owned, "title_woke", 1, true) ~= nil, "first escape unlocks its title")

-- Shop: cosmetics with Mall Tokens.
local balance = alice:GetAttribute("Tokens")
send(alice, "Buy", "beam_ice")
expect(alice:GetAttribute("Tokens") == balance - 100, "buying a beam spends Mall Tokens")
send(alice, "Equip", "beam_ice")
expect(alice:GetAttribute("Beam") == "beam_ice", "beam can be equipped")
send(alice, "Buy", "beam_rose")
send(alice, "Equip", "beam_rose")
expect(alice:GetAttribute("Beam") == "beam_ice", "pass-only cosmetics cannot be bought with tokens")
send(alice, "Buy", "not_a_real_item")
send(alice, "Product", "Revive1") -- id 0: must not error

------------------------------ Round 2: everyone lost -------------------------
expect(waitFor(60, function()
	return state:GetAttribute("Phase") == "Dream"
end) ~= nil, "round 2 starts")
Mock.advance(1.5)
expect(status(alice) == "Active" and cellOf(alice) == "4,4", "round 2 drops players in the atrium")
expect(state:GetAttribute("Stamp1") == false and state:GetAttribute("ExitOpen") == false, "objectives reset")
send(alice, "Flash")
send(bob, "Flash")
mark = #Mock.sent
expect(waitFor(400, function()
	return status(alice) == "Lost" and status(bob) == "Lost"
end) ~= nil, "two players standing still in the atrium are both caught")
expect(waitFor(Config.EMPTY_GRACE + 10, function()
	return state:GetAttribute("Phase") ~= "Dream"
end) ~= nil, "the dream ends when nobody is left to help")
expect(toasted("Everyone is in Lost & Found", mark), "players are told why the dream ended")
expect(waitFor(20, function()
	return state:GetAttribute("Phase") == "Intermission"
end) ~= nil, "back to intermission after a lost round")

------------------------------ Round 3: closing time, late join, death --------
Config.ROUND_LENGTH = 200
expect(waitFor(60, function()
	return state:GetAttribute("Phase") == "Dream"
end) ~= nil, "round 3 starts")
Mock.advance(1.5)
place(bob, cellCenter("4,7")) -- the exit vestibule is out of the Night Manager's reach

local carol = addBot("Carol")
expect(status(carol) == "Lobby", "a late player waits in the lobby")
local lobbyDoors = promptOf(workspace.ParkingLot:FindFirstChild("Doors"))
expect(lobbyDoors.Enabled == true, "mall doors are open during a dream")
lobbyDoors.Triggered:Fire(carol)
Mock.advance(1.5)
expect(status(carol) == "Active" and cellOf(carol) == "4,4", "a late player can walk in")
place(carol, cellCenter("4,7"))

-- Alice resets her character mid-round.
alice.Character:FindFirstChild("Humanoid").Died:Fire()
expect(status(alice) == "Lost", "dying in the dream counts as being caught")
respawnAlice()
Mock.advance(1)
expect(cellOf(alice) == "7,4", "a respawned lost player goes to Lost & Found, got " .. cellOf(alice))

-- Carol leaves the game.
Players.PlayerRemoving:Fire(carol)
carol.Character:Destroy()
carol.Parent = nil

mark = #Mock.sent
expect(waitFor(260, function()
	return state:GetAttribute("Phase") ~= "Dream"
end) ~= nil, "the dream ends at closing time")
expect(toasted("The mall is closed", mark), "closing time is announced")
expect(waitFor(20, function()
	return state:GetAttribute("Phase") == "Intermission"
end) ~= nil, "back to intermission after closing time")
expect(status(bob) == "Lobby" and rootOf(bob).Position.Z < -1000, "players still inside are sent back to the lot")

-- Progress was written to the data store.
local saved = Mock.stores[Config.DATASTORE].data["u_" .. alice.UserId]
expect(saved ~= nil and saved.escapes == 1 and saved.owned.beam_ice == true, "progress is saved")

print(string.format("%d checks, %d failed, %.0f s of simulated play", checks, #Mock.failures, Mock.now()))
if #Mock.failures > 0 then
	error("playthrough failed")
end
print("PLAYTHROUGH OK")

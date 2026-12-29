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
child("ModuleScript", "HudLayout", shared)
local evermall = child("Folder", "Evermall", ServerScriptService)
for _, name in { "Analytics", "Build", "Data", "Decor", "Lobby", "Mall", "Manager" } do
	child("ModuleScript", name, evermall)
end
local mainScript = child("Script", "Main", evermall)
local clientScript = child("LocalScript", "Client", game:GetService("StarterPlayer"))

local Config = require(shared.Config)

-- The shipped Config carries the live pass, product and badge IDs. The
-- playthrough starts from a blank store (every ID 0) so it can check both the
-- unset behaviour and the IDs it sets itself. The live IDs are checked for
-- shape first: every pass and product must have one, and no two may match.
do
	local seen: { [number]: string } = {}
	local function claim(kind: string, key: string, id: number)
		if id == 0 then
			return
		end
		assert(id > 0 and id % 1 == 0 and id < 2 ^ 53, kind .. " " .. key .. " has a malformed ID")
		assert(seen[id] == nil, kind .. " " .. key .. " shares an ID with " .. tostring(seen[id]))
		seen[id] = kind .. " " .. key
	end
	for key, pass in Config.Passes do
		assert(pass.id ~= 0, "pass " .. key .. " has no ID")
		claim("pass", key, pass.id)
		pass.id = 0
	end
	-- Written but not yet created in Creator Hub: these show SOON in the shop.
	-- Take a name off this list when its ID is pasted into Config.
	local notCreatedYet = { WakeEveryone = true, StarterPack = true, GoldCard = true }
	for key, product in Config.Products do
		assert(product.id ~= 0 or notCreatedYet[key], "product " .. key .. " has no ID")
		assert(product.id == 0 or not notCreatedYet[key], "product " .. key .. " has an ID now: take it off the not-created-yet list")
		claim("product", key, product.id)
		product.id = 0
	end
	for key, id in Config.Badges do
		claim("badge", key, id)
		Config.Badges[key] = 0
	end
end
local Layout = require(shared.Layout)
local Mall = require(evermall.Mall)
local Manager = require(evermall.Manager)

local CELL = Layout.CELL

-------------------------------------------------------------------------------
-- Part 0: the HUD layout, on every kind of screen
-------------------------------------------------------------------------------
do
	local HudLayout = require(shared.HudLayout)
	local function inside(r, w, h)
		return r.x >= 0 and r.y >= 0 and r.x + r.w <= w + 0.01 and r.y + r.h <= h + 0.01
	end
	local function clear(label, name1, a, name2, b)
		expect(not HudLayout.overlaps(a, b), string.format("%s: %s is clear of %s", label, name1, name2))
	end
	local phones = { { 844, 390 }, { 932, 430 }, { 800, 360 }, { 667, 375 }, { 640, 360 } }
	local tablets = { { 1180, 820 }, { 1024, 768 } }
	local desktops = { { 1280, 720 }, { 1920, 1080 }, { 1024, 600 }, { 2560, 1440 } }
	local function common(label, w, h, r)
		for _, name in { "top", "side", "sideOpen", "toasts", "power", "lost" } do
			expect(inside(r[name], w, h), label .. ": " .. name .. " is on the screen")
		end
		clear(label, "clock", r.top, "the right-hand column", r.side)
		clear(label, "messages", r.toasts, "the right-hand column", r.side)
		clear(label, "messages", r.toasts, "the clock", r.top)
		clear(label, "Lost & Found", r.lost, "the power panel", r.power)
		for name, size in HudLayout.MODALS do
			expect(size.X * r.factor <= w and size.Y * r.factor <= h, label .. ": the " .. name .. " panel fits")
		end
	end
	for _, size in phones do
		local w, h = size[1], size[2]
		local label = string.format("phone %dx%d", w, h)
		local r = HudLayout.compute(w, h, true, false)
		expect(r.compact and r.touch, label .. " gets the phone layout")
		expect(13 * r.factor >= 9.9, label .. string.format(": body text is at least 10 px (%.1f)", 13 * r.factor))
		common(label, w, h, r)
		expect(r.light ~= nil and r.run ~= nil and r.jump ~= nil, label .. ": has thumb buttons")
		expect(r.light.w >= 60 and r.run.w >= 60, label .. ": thumb buttons are thumb sized")
		expect(inside(r.light, w, h) and inside(r.run, w, h), label .. ": thumb buttons are on the screen")
		clear(label, "LIGHT", r.light, "RUN", r.run)
		clear(label, "RUN", r.run, "jump", r.jump)
		expect(r.call ~= nil and r.call.w >= 60 and inside(r.call, w, h) and inside(r.power, w, h), label .. ": the call button is thumb sized and on the screen, and so are the bars it moved")
		clear(label, "CALL", r.call, "LIGHT", r.light)
		clear(label, "the power panel", r.power, "CALL", r.call)
		clear(label, "Lost & Found", r.lost, "CALL", r.call)
		clear(label, "the clock", r.top, "Roblox's menu buttons", r.roblox)
		clear(label, "the power panel", r.power, "LIGHT", r.light)
		clear(label, "Lost & Found", r.lost, "LIGHT", r.light)
		clear(label, "Lost & Found", r.lost, "RUN", r.run)
		-- Folded or unfolded, the card never covers a control.
		for _, column in { r.side, r.sideOpen } do
			clear(label, "the loyalty card", column, "LIGHT", r.light)
			clear(label, "the loyalty card", column, "CALL", r.call)
			clear(label, "the loyalty card", column, "RUN", r.run)
			clear(label, "the loyalty card", column, "jump", r.jump)
		end
		local opened = HudLayout.compute(w, h, true, true)
		expect(opened.cardHeight > r.cardHeight and opened.side.h == r.sideOpen.h, label .. ": unfolding the card makes it taller")
	end
	for _, size in tablets do
		local w, h = size[1], size[2]
		local label = string.format("tablet %dx%d", w, h)
		local r = HudLayout.compute(w, h, true, false)
		expect(not r.compact and r.touch and r.cardHeight == HudLayout.CARD_HEIGHT, label .. " gets the full card and thumb buttons")
		common(label, w, h, r)
		clear(label, "the loyalty card", r.side, "LIGHT", r.light)
		clear(label, "the loyalty card", r.side, "jump", r.jump)
		expect(r.call ~= nil and inside(r.call, w, h), label .. ": has the call button")
		clear(label, "CALL", r.call, "LIGHT", r.light)
		clear(label, "the power panel", r.power, "CALL", r.call)
		clear(label, "Lost & Found", r.lost, "CALL", r.call)
		clear(label, "RUN", r.run, "jump", r.jump)
		clear(label, "the power panel", r.power, "LIGHT", r.light)
		clear(label, "Lost & Found", r.lost, "LIGHT", r.light)
	end
	for _, size in desktops do
		local w, h = size[1], size[2]
		local label = string.format("desktop %dx%d", w, h)
		local r = HudLayout.compute(w, h, false, false)
		expect(not r.compact and r.light == nil and r.run == nil and r.jump == nil, label .. " has no thumb buttons")
		common(label, w, h, r)
	end
	local hd = HudLayout.compute(1280, 720, false, false)
	expect(hd.factor == 1 and hd.sideY == 66 and hd.topWidth == 340 and hd.top.x == 470 and hd.toastWidth == 560, "a 720p desktop keeps the original layout")
end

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
local lockerTotal, gurneyTotal, wingMalls = 0, 0, 0
for seed = 1, SEEDS do
	local built = Mall.build(seed * 7919, nil, seed % 6) -- every level from the ground floor to B5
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
	expect(#built.lostItems == #Config.LostItems, tag .. "all lost property is placed")
	expect(#built.phones == 6 and #built.timeclocks == 4, tag .. "six pay phones and four time clocks")
	expect(#built.booths >= 5, tag .. "at least five hiding booths, got " .. #built.booths)
	local level = seed % 6
	local function count(name)
		local total = 0
		for _, item in built.folder:GetChildren() do
			if item.Name == name then
				total += 1
			end
		end
		return total
	end
	expect(#built.coins == Config.COINS and built.mapSheet ~= nil, tag .. "ten coins and one map piece")
	expect(count("StallWall") == (if level >= Config.DEPTH.restroomsAt then 5 else 0) and count("Toilet") == (if level >= Config.DEPTH.restroomsAt then 4 else 0), tag .. "restrooms only from level B1 down (level " .. level .. ", " .. count("StallWall") .. " stall walls)")
	lockerTotal += count("Locker")
	expect((count("GateSeats") >= 1) == (level >= Config.DEPTH.terminalAt), tag .. "the airport gate is there from level B" .. Config.DEPTH.terminalAt .. " down and nowhere above, level " .. level .. " has " .. count("GateSeats") .. " rows of seats")
	expect(count("DeparturesBoard") == count("GateSeats") and count("GateLamp") == count("GateSeats") and count("IvyLeaf") == count("GateSeats") * 18, tag .. "each gate wall has its board, its lamp and three strands of ivy")
	gurneyTotal += count("Gurney")
	if level >= Config.DEPTH.wingsAt then
		wingMalls += 1
	end
	expect(count("HospitalFloor") == (if level >= Config.DEPTH.wingsAt then 1 else 0) and count("SchoolFloor") == (if level >= Config.DEPTH.wingsAt then 1 else 0), tag .. "hospital and school corridors only from level B2 down")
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
	-- Asking for more than can be closed still closes some and never splits the mall.
	local most = Layout.pickClosedGates(layout, rng, 12)
	local mostCount = 0
	for _ in most do
		mostCount += 1
	end
	expect(mostCount >= 1 and mostCount < 12 and Layout.corridorsConnected(layout, most), tag .. "asking for every shutter closed " .. mostCount)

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

	-- Dressing: looks only. None of it can be bumped into, the right number of
	-- strange signs is up and every one is a line meant for this level or
	-- shallower, and the ticker and the store windows are there.
	local dressing = { FloorInlay = true, FloorJoint = true, CeilingBeam = true, Baseboard = true, WallStripe = true, CoveLight = true, Pilaster = true, Poster = true, PosterGlow = true, Ticker = true, SignRod = true, WindowStock = true, CaseLight = true, SignGlow = true, DoorMat = true }
	local allowed, available = {}, 0
	for _, sign in Config.Signs do
		if sign.depth <= level then
			available += 1
			allowed[if sign.style == "terminal" then string.rep("[" .. sign.text .. "]\n", 3) .. "[" .. sign.text .. "]" else sign.text] = true
		end
	end
	local posters, seenText = 0, {}
	for _, item in built.folder:GetChildren() do
		if dressing[item.Name] then
			expect(item.CanCollide == false, tag .. item.Name .. " is dressing but can be walked into")
		end
		if item.Name == "Poster" then
			posters += 1
			local text = item:FindFirstChild("Sign").Text.Text
			expect(allowed[text] == true, tag .. "a sign on level " .. level .. " shows a line not meant for it: " .. text)
			expect(not seenText[text], tag .. "the same strange sign is up twice: " .. text)
			seenText[text] = true
			expect(item.Position.Y - item.Size.Y / 2 >= 8, tag .. "a strange sign hangs low enough to hide what is on the wall under it")
		end
	end
	local wantPosters = math.min(available, Config.LOOK.signs + level * Config.LOOK.signsPerLevel)
	expect(posters == wantPosters, tag .. "level " .. level .. " should show " .. wantPosters .. " strange signs, shows " .. posters)
	expect(count("Ticker") == 1, tag .. "one ticker by the atrium")
	local music = built.folder:FindFirstChild("AtriumSign"):FindFirstChild("Muzak")
	expect(music ~= nil and music.Looped == true and music.Playing == true and music.RollOffMaxDistance == Config.SOUND.muzakFar, tag .. "the mall's music plays from the atrium sign and fades with distance")
	expect(count("CaseLight") >= 12 and count("WindowStock") == count("CaseLight") * 3, tag .. "every store window is lit and has three things in it")
	expect(count("SignGlow") == count("DoorMat") and count("SignGlow") >= #layout.stores, tag .. "every store has a lit sign and a door mat")

	built.folder:Destroy()
end
print(string.format("wings: %d deep malls, %d lockers, %d gurneys", wingMalls, lockerTotal, gurneyTotal))
expect(lockerTotal >= wingMalls * 7 and gurneyTotal >= wingMalls, "every deep mall has lockers in the school corridor and a gurney in the hospital one")
print(string.format("geometry: %d seeds, about %d parts per mall, %d checks so far", SEEDS, partTotal // SEEDS, checks))

-------------------------------------------------------------------------------
-- Part 2: boot the real server and play
-------------------------------------------------------------------------------
-- The Night Manager on its own: called somewhere, it walks there; deeper levels make it faster.
do
	local built = Mall.build(424242)
	built.folder.Parent = workspace
	local startAt = Vector3.new(Layout.center(4, 0), 0, select(2, Layout.center(4, 0)))
	local target, farthest = nil, 0
	for _, machine in built.vending do
		local d = (machine.part.Position - startAt).Magnitude
		if d > farthest then
			target, farthest = machine.part.Position, d
		end
	end
	local function walk(scale)
		local manager = Manager.spawn(built, "4,0", function()
			return false
		end, function() end, scale)
		manager.alert(target)
		Mock.advance(8) -- its head-start pause
		local began = Mock.now()
		local arrived = nil
		for _ = 1, 1200 do
			Mock.advance(0.05)
			local p = manager.position()
			if math.sqrt((p.X - target.X) ^ 2 + (p.Z - target.Z) ^ 2) < 0.5 then
				arrived = Mock.now() - began
				break
			end
		end
		manager.destroy()
		return arrived
	end
	local ground = walk(nil)
	local deep = walk(1 + 4 * Config.DEPTH.speedPerLevel)
	expect(ground ~= nil and ground > 5, "called to a far vending machine, the Night Manager walks there, in " .. tostring(ground) .. " s")
	expect(deep ~= nil and ground ~= nil and math.abs(ground / deep - (1 + 4 * Config.DEPTH.speedPerLevel)) < 0.02, "on level B4 it covers the same route 8% faster: " .. tostring(ground) .. " s against " .. tostring(deep) .. " s")
	built.folder:Destroy()
end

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
-- Walk a bot up to something and trigger its prompt, then put the bot back
-- (unless the prompt itself moved the bot, as a hiding booth does).
local function use(p, target)
	local prompt = if target.ClassName == "ProximityPrompt" then target else promptOf(target)
	local part = prompt.Parent
	local root = rootOf(p)
	local before = root.CFrame
	local spot = Vector3.new(part.Position.X, 3, part.Position.Z)
	p.Character:PivotTo(CFrame.new(spot))
	prompt.Triggered:Fire(p)
	local now = rootOf(p)
	if now == root and (root.Position - spot).Magnitude < 0.01 then
		p.Character:PivotTo(before)
	end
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

Config.FORCE_OBJECTIVES = { "groceries", "security", "fuses" }
-- The Rewards Club pays tokens at moments of its own, which would land in the
-- middle of exact balance checks below. It is switched on and tested near the end.
Config.SEASON.enabled = false
-- The same goes for collections (they pay tokens) and the weekly rotation (it
-- changes which special is drawn): both are switched on and tested near the end.
Config.COLLECTIONS_ENABLED = false
Config.WEEKLY.enabled = false
-- Staff training and payday pay tokens too: switched on and tested at the very end.
Config.TRAINING.enabled = false
Config.PAYDAY.enabled = false
Config.SCRATCH.enabled = false -- scratch cards pay on every wake-up; tested at the end too
Config.CAMERAS.enabled = false -- security cameras send the Night Manager places; tested in a dream of their own at the end
Config.PHOTOS.enabled = false -- an eighth puzzle in the draw would change every dream's card; it gets a dream of its own at the end
Config.PAPERWORK.enabled = false -- a lost shopper walking out by themselves changes how every dream below ends; tested last
Config.AWARD.enabled = false -- Employee of the Night pays tokens at the end of a dream; tested in one of its own
Config.DEAL.enabled = false -- the daily deal changes what some things in the shop cost; tested at the end
Config.BACKROOMS.enabled = false -- one more special in the draw; it gets a dream of its own at the very end
Config.Badges.FirstEscape = 777
Config.Badges.Rescuer = 778
local alice, respawnAlice = addBot("Alice")
local bob = addBot("Bob")

-- Alice also runs the real client script, so the HUD, shop and keypad are exercised.
Players.LocalPlayer = alice
child("PlayerGui", "PlayerGui", alice)
task.spawn(modules.Client, clientScript)
local hud = alice.PlayerGui:FindFirstChild("EvermallHUD")
expect(hud ~= nil, "client builds its HUD")
-- The HUD's panels live on the Stage frame; the Studio test panel sits beside it.
local function ui(path)
	local names = string.split(path, "/")
	local node = hud:FindFirstChild(names[1]) or hud:FindFirstChild("Stage"):FindFirstChild(names[1])
	for i = 2, #names do
		node = node and node:FindFirstChild(names[i])
	end
	return node
end
local function click(path)
	local node = ui(path)
	expect(node ~= nil, "HUD has " .. path)
	if node then
		node.MouseButton1Click:Fire()
		Mock.advance(0.25)
	end
end
Mock.advance(0.5)
expect(string.match(ui("Top/Clock").Text, "^%d+:%d%d$") ~= nil, "HUD clock counts down, shows '" .. tostring(ui("Top/Clock").Text) .. "'")
expect(string.find(ui("Top/Phase").Text, "PARKING LOT", 1, true) ~= nil, "HUD shows the lobby phase")
expect(ui("Side/Card").Visible == false, "loyalty card is hidden in the lobby")
expect(ui("Side/Wallet/Tokens").Text == string.format("%d Mall Tokens", alice:GetAttribute("Tokens")), "HUD shows the token balance")

-- Built-in sounds: the client finds whichever file extension actually loads.
local SoundService = game:GetService("SoundService")
local function plays(name)
	local sound = SoundService:FindFirstChild(name)
	return sound and (sound.plays or 0) or -1
end
for _, name in { "Click", "Chime", "Thump", "Rumble", "Take", "Wake" } do
	local sound = SoundService:FindFirstChild(name)
	expect(sound ~= nil and string.sub(sound.SoundId, -4) == ".mp3", "the " .. name .. " effect resolves to a file that loads")
end
expect(status(alice) == "Lobby", "new players start in the lobby")
expect(alice:GetAttribute("Tokens") ~= nil and alice:GetAttribute("Tokens") > 0, "daily reward granted on first join")
expect(alice:GetAttribute("Revives") == Config.STARTING_REVIVES, "starting wake-up tokens")
expect(alice.Character:FindFirstChild("Flashlight", true) ~= nil, "flashlight attached to the character")
expect(alice:FindFirstChild("leaderstats") ~= nil, "leaderboard stats exist")
-- Out in the lot the wallet has an INVITE button that opens Roblox's invite window.
Mock.advance(0.5)
expect(ui("Side/Wallet/InviteButton").Visible == true and ui("Side/Wallet/ScareButton").Visible == false, "the lot shows an invite button")
expect(ui("Side/Wallet/ShopButton").Size.X.Scale < 0.6 and ui("Side/Wallet/MapButton").Position.X.Scale + ui("Side/Wallet/MapButton").Size.X.Scale <= ui("Side/Wallet/InviteButton").Position.X.Scale + 0.001, "shop and map make room for the invite button")
click("Side/Wallet/InviteButton")
expect(#Mock.invites == 1 and Mock.invites[1] == alice, "pressing it opens Roblox's invite window for that player")

------------------------------ Round 1: full solve ----------------------------
expect(waitFor(40, function()
	return state:GetAttribute("Phase") == "Dream"
end) ~= nil, "round 1 starts after the intermission")
Mock.advance(1.5)
expect(status(alice) == "Active" and status(bob) == "Active", "both bots are in the dream")
expect(ui("Side/Wallet/InviteButton").Visible == false and ui("Side/Wallet/ShopButton").Size.X.Scale > 0.6, "inside a dream the invite button is gone and the shop button is full width")
expect(alice:GetAttribute("WithFriends") ~= true and bob:GetAttribute("WithFriends") ~= true, "strangers get no friends bonus")
expect(cellOf(alice) == "4,4" and cellOf(bob) == "4,4", "bots were moved to the atrium, got " .. cellOf(alice))
expect(#named("Shutter") == 12, "shutters built")
local groundColor = named("LightPanel")[1]:FindFirstChildOfClass("PointLight").Color
local groundBrightness = { 0, 0 } -- corridor and atrium ceiling lights on the ground floor
for _, panelPart in named("LightPanel") do
	local b = panelPart:FindFirstChildOfClass("PointLight").Brightness
	groundBrightness[1] = if groundBrightness[1] == 0 then b else math.min(groundBrightness[1], b)
	groundBrightness[2] = math.max(groundBrightness[2], b)
end
expect(#named("Phone") == 0 and #named("TimeClock") == 0, "puzzles that are not on tonight's card are not built")

-- Jump scares (Chloe's idea): bought with tokens, sent to the nearest teammate,
-- with a cooldown, a rest for whoever was just scared, and an opt-out.
do
	local function scaresSentTo(p, sinceIndex)
		local n = 0
		for i = sinceIndex + 1, #Mock.sent do
			if Mock.sent[i].args[1] == "Scare" and Mock.sent[i].to == p then
				n += 1
			end
		end
		return n
	end
	local keep = { cooldown = Config.SCARE.cooldown, immunity = Config.SCARE.immunity }
	mark = #Mock.sent
	send(alice, "Scare")
	expect(toasted("No jump scares left", mark) and scaresSentTo(bob, mark) == 0, "no scare without one in the pocket")
	expect(ui("Side/Wallet/ScareButton").Visible == false, "and no scare button on the HUD")
	-- Pocket money for exactly what this block buys, so balances further on are untouched.
	local Data = require(evermall.Data)
	for who, amount in { [alice] = 3 * Config.SCARE.cost, [bob] = Config.SCARE.cost } do
		Data.get(who).tokens += amount
		Data.sync(who)
		-- Entered in the economy log too, which a later check adds up against the balance.
		table.insert(Mock.analytics, { kind = "economy", player = who, currency = "MallTokens", flow = "Source", amount = amount })
	end
	local had = alice:GetAttribute("Tokens")
	send(alice, "ScareBuy")
	send(alice, "ScareBuy")
	send(alice, "ScareBuy")
	send(bob, "ScareBuy")
	expect(alice:GetAttribute("Scares") == 3 and alice:GetAttribute("Tokens") == had - 3 * Config.SCARE.cost, "a jump scare costs Mall Tokens and lands in the pocket")
	Mock.advance(0.3)
	expect(ui("Side/Wallet/ScareButton").Visible == true and string.find(ui("Side/Wallet/ScareButton").Text, "3", 1, true) ~= nil, "the HUD shows a scare button with the count")
	local shopX = ui("Side/Wallet/ShopButton").Size.X.Scale
	expect(shopX < 0.6 and ui("Side/Wallet/MapButton").Position.X.Scale + ui("Side/Wallet/MapButton").Size.X.Scale <= ui("Side/Wallet/ScareButton").Position.X.Scale + 0.001, "shop and map make room for it")
	mark = #Mock.sent
	click("Side/Wallet/ScareButton")
	expect(scaresSentTo(bob, mark) == 1 and scaresSentTo(alice, mark) == 0 and toasted("You scared", mark), "the scare goes to the teammate, not the sender")
	expect(alice:GetAttribute("Scares") == 2, "and uses one up")
	mark = #Mock.sent
	send(alice, "Scare")
	expect(scaresSentTo(bob, mark) == 0 and toasted("ready in", mark) and alice:GetAttribute("Scares") == 2, "the sender has to wait before the next one")
	Config.SCARE.cooldown = 0
	mark = #Mock.sent
	send(alice, "Scare")
	expect(scaresSentTo(bob, mark) == 0 and toasted("Nothing was spent", mark) and alice:GetAttribute("Scares") == 2, "someone who was just scared is left alone, and nothing is spent")
	Config.SCARE.immunity = 0
	send(bob, "ScareToggle")
	expect(bob:GetAttribute("ScaresOff") == true, "a player can switch scares off for themselves")
	mark = #Mock.sent
	send(alice, "Scare")
	expect(scaresSentTo(bob, mark) == 0 and toasted("Nothing was spent", mark) and alice:GetAttribute("Scares") == 2, "and then cannot be scared, at no cost to the sender")
	send(bob, "ScareToggle")
	mark = #Mock.sent
	send(alice, "Scare")
	expect(bob:GetAttribute("ScaresOff") == false and scaresSentTo(bob, mark) == 1 and alice:GetAttribute("Scares") == 1, "switching them back on works too")
	-- On the receiving end: the face comes up once and goes away by itself.
	expect(ui("ScareFace").Visible == false, "no face on screen before a scare")
	mark = #Mock.sent
	send(bob, "Scare")
	expect(scaresSentTo(alice, mark) == 1 and ui("ScareFace").Visible == true and string.find(ui("ScareFace/Caption").Text, bob.DisplayName, 1, true) ~= nil, "a scared player sees the face and who sent it")
	Mock.advance(Config.SCARE.seconds + 1)
	expect(ui("ScareFace").Visible == false, "and it clears by itself")
	Config.SCARE.cooldown, Config.SCARE.immunity = keep.cooldown, keep.immunity
	Data.get(alice).scares = 0
	Data.sync(alice)
	Mock.advance(0.3)
	expect(ui("Side/Wallet/ScareButton").Visible == false and ui("Side/Wallet/ShopButton").Size.X.Scale > 0.6, "with the pocket empty the button goes and the shop button is full width again")
	-- The dream map is held up while it is being read (Chloe's idea).
	expect(alice.Character:FindFirstChild("HeldMap") == nil, "nobody holds a map to begin with")
	click("Side/Wallet/MapButton")
	expect(ui("Map").Visible == true and alice.Character:FindFirstChild("HeldMap") ~= nil, "opening the map puts the sheet in the player's hands")
	-- Inside a dream it opens on the floor plan, which has drawn the square the player is standing in.
	local atriumSquare = ui("Map/Plan/Cell_4_4")
	expect(ui("Map/Plan").Visible == true and ui("Map/Tile1").Visible == false, "in a dream the map opens on the floor plan")
	expect(atriumSquare.BackgroundTransparency == 0 and atriumSquare.Text == "ATRIUM", "the atrium is inked in because the player has stood there")
	expect(ui("Map/Plan/Cell_1_0").BackgroundTransparency == 1 and ui("Map/Plan/Cell_7_7").Text == "", "squares the player has not been near stay blank")
	local dot = ui("Map/Plan/You")
	expect(dot.Visible == true and math.abs(dot.Position.X.Offset - (atriumSquare.Position.X.Offset + 20)) < 4, "the red dot sits on the player's square")
	-- Walking into a corridor with shop doors pencils those shops in by name.
	local startCF = alice.Character:GetPivot()
	local pencilled = 0
	-- (East, west and south only, and unseen: the Night Manager starts to the
	-- north, and the rest of this round counts on him not having spotted anyone yet.)
	alice:SetAttribute("Hidden", true)
	for _, step in { { 1, 0 }, { -1, 0 }, { 0, 1 } } do
		local wx, wz = Layout.center(4 + step[1], 4 + step[2])
		alice.Character:PivotTo(CFrame.new(wx, 3, wz))
		Mock.advance(0.25)
	end
	alice.Character:PivotTo(startCF)
	Mock.advance(0.25)
	alice:SetAttribute("Hidden", nil)
	local inked = 0
	for x = 1, 7 do
		for z = 0, 7 do
			local square = ui(string.format("Map/Plan/Cell_%d_%d", x, z))
			if square.BackgroundTransparency == 0 then
				inked += 1
				if square.Text ~= "" and square.Text ~= "ATRIUM" then
					pencilled += 1
				end
			end
		end
	end
	expect(inked >= 4, "walking three corridors off the atrium inks them in, " .. inked .. " squares drawn")
	expect(pencilled >= 1, "and shops along them are pencilled in by name, " .. pencilled .. " named")
	click("Map/Turn")
	expect(ui("Map/Plan").Visible == false and ui("Map/Tile1").Visible == true and string.find(ui("Map/Title").Text, "MAPPED", 1, true) ~= nil, "the button turns the sheet over to the torn pieces")
	click("Map/Turn")
	expect(ui("Map/Plan").Visible == true, "and back")
	click("Side/Wallet/MapButton")
	expect(ui("Map").Visible == false and alice.Character:FindFirstChild("HeldMap") == nil, "and closing it puts it away")
end

-- Staff memos: two on the floor, everyone in the dream collects the one that is read.
local sheetParts = named("Memo")
expect(#sheetParts == Config.MEMOS_PER_DREAM and alice:GetAttribute("Memos") == 0, "two staff memos lie in the mall and nobody has one yet")
local firstMemo = sheetParts[1]:GetAttribute("Memo")
local memoTokens = { alice:GetAttribute("Tokens"), bob:GetAttribute("Tokens") }
mark = #Mock.sent
use(alice, sheetParts[1])
expect(#named("Memo") == 1 and toasted("found a staff memo", mark), "reading a memo picks it up and shares its text")
expect(alice:GetAttribute("Memos") == 1 and bob:GetAttribute("Memos") == 1, "everyone in the dream collects it")
expect(alice:GetAttribute("Tokens") == memoTokens[1] + Config.REWARD.memo and bob:GetAttribute("Tokens") == memoTokens[2] + Config.REWARD.memo, "a new memo pays each of them")
Mock.advance(0.3)
expect(string.find(ui("Side/Wallet/Revives").Text, "Memos 1/12", 1, true) ~= nil, "the wallet counts the collection: " .. ui("Side/Wallet/Revives").Text)

expect(#named("StallWall") == 0 and #named("HospitalFloor") == 0, "the ground floor has no restrooms and no hospital corridor")
expect(#named("NightManager") == 1, "one Night Manager for a small group")
expect(state:GetAttribute("Modifier") == "" and ui("Top/Tonight").Text == "", "the first dream on a server has no modifier")
expect(ui("Side/Card").Visible == true, "loyalty card shows inside the dream")
expect(string.find(ui("Side/Card/StampText1").Text, "Cart: empty", 1, true) ~= nil, "HUD shows the empty cart")
expect(string.find(ui("Top/Phase").Text, "CLOSES IN", 1, true) ~= nil, "HUD shows the closing countdown")
Mock.advance(0.3)
expect(ui("Guide").Visible == true and string.find(ui("Guide").Text, "studs", 1, true) ~= nil, "a new player gets a guide marker with a distance: " .. tostring(ui("Guide").Text))
expect(string.match(ui("Guide").Text, "^[A-Z ]+") ~= "EXIT", "the guide points at a stamp, not the exit, while the exit is shut")
click("Side/Card/GuideButton")
expect(ui("Guide").Visible == false and ui("Side/Card/GuideButton").Text == "GUIDE: OFF", "the guide can be switched off")
click("Side/Card/GuideButton")
expect(ui("Guide").Visible == true, "and back on")
-- The marker keeps off the wallet and loyalty card, and steps aside for an open panel.
do
	local sideScale = 1
	for _, child in ui("Side"):GetChildren() do
		if child.ClassName == "UIScale" then
			sideScale = child.Scale
		end
	end
	local sideLeft = 1280 - 14 - 300 * sideScale
	Mock.view.x, Mock.view.y = 1200, 200
	Mock.advance(0.1)
	local at = ui("Guide").Position
	expect(at.X.Offset + 75 <= sideLeft and at.Y.Offset == 200, "a target behind the loyalty card puts the marker beside the card, at x " .. tostring(at.X.Offset))
	Mock.view.x, Mock.view.y = 1200, 700
	Mock.advance(0.1)
	at = ui("Guide").Position
	expect(at.X.Offset == 1190 and at.Y.Offset == 630, "below the card the marker may use the right edge, at " .. tostring(at.X.Offset) .. "," .. tostring(at.Y.Offset))
	Mock.view.x, Mock.view.y = 640, 360
	click("Side/Wallet/ShopButton")
	expect(ui("Shop").Visible == true and ui("Guide").Visible == false, "the marker hides while the shop is open")
	click("Side/Wallet/ShopButton")
	Mock.advance(0.1)
	expect(ui("Shop").Visible == false and ui("Guide").Visible == true, "and comes back when it closes")
	expect(ui("Toasts").ZIndex > (ui("Shop").ZIndex or 1), "toasts are drawn above the shop")
	-- Studio's phone preview switches the HUD to the touch layout and back.
	expect(ui("Stage"):GetAttribute("Layout") == "desktop" and ui("Power/FlashButton").Visible ~= false, "with a keyboard the HUD uses the desktop layout")
	expect(ui("TouchLight").Visible == false and ui("Side/Card/FoldButton").Visible == false, "and shows no thumb buttons or fold button")
	local fullCard = ui("Side/Card").Size.Y.Offset
	click("Test/phone")
	local stageFrame = ui("Stage")
	expect(stageFrame:GetAttribute("Layout") == "phone" and stageFrame.Size.X.Offset == 844 and stageFrame.Size.Y.Offset == 390, "the phone preview shrinks the HUD to a phone screen")
	expect(ui("TouchLight").Visible == true and ui("TouchRun").Visible == true, "the phone layout has thumb buttons for the light and running")
	-- On a touch screen the ceiling lights stop casting shadows and the dust is off.
	local tags = game:GetService("CollectionService")
	local function lightsCasting()
		local casting, big = 0, 0
		for _, light in tags:GetTagged("MallLight") do
			if light:IsA("PointLight") and light.Range >= 24 then
				big += 1
				if light.Shadows then
					casting += 1
				end
			end
		end
		return casting, big
	end
	local function dustOn()
		local on = 0
		for _, dust in tags:GetTagged("Dust") do
			if dust.Enabled ~= false then
				on += 1
			end
		end
		return on
	end
	Mock.advance(1.2)
	local castingOnPhone, bigLights = lightsCasting()
	expect(bigLights > 20 and castingOnPhone == 0, "on a phone no ceiling light casts shadows, " .. castingOnPhone .. " of " .. bigLights .. " still do")
	expect(#tags:GetTagged("Dust") > 0 and dustOn() == 0, "and the dust is switched off")
	expect(ui("Power/FlashButton").Visible == false and ui("Power/RunButton").Visible == false, "and hides the small keyboard-labelled ones")
	expect(ui("TouchRun").Position.X.Offset + ui("TouchRun").Size.X.Offset <= 844 - 95, "the run button sits left of Roblox's jump button")
	-- Looked at only: pressing it here would shift the timing of everything this dream still has to do.
	expect(ui("TouchCall").Visible == true and ui("TouchCall").Position.X.Offset + ui("TouchCall").Size.X.Offset <= ui("TouchLight").Position.X.Offset, "with a teammate in the dream there is a CALL button, left of the light")
	expect(ui("Power").Position.X.Offset + ui("Power").Size.X.Offset <= ui("TouchCall").Position.X.Offset, "and the bars sit clear of it")
	expect(ui("Side/Wallet/ShopButton").Text == "SHOP" and ui("Side/Wallet/MapButton").Text == "MAP", "button labels drop their keyboard hints")
	local folded = ui("Side/Card").Size.Y.Offset
	expect(folded < fullCard and ui("Side/Card/List").Visible == false and ui("Side/Card/Bonus").Visible == false, "the loyalty card starts folded to its three stamps")
	expect(ui("Side/Card/FoldButton").Visible == true and ui("Side/Card/FoldButton").Text == "MORE", "with a MORE button")
	click("Side/Card/FoldButton")
	expect(ui("Side/Card").Size.Y.Offset > folded and ui("Side/Card/List").Visible == true and ui("Side/Card/FoldButton").Text == "LESS", "MORE unfolds the shopping list and bonus")
	click("Side/Card/FoldButton")
	expect(ui("Side/Card").Size.Y.Offset == folded, "LESS folds it again")
	local lit = alice:GetAttribute("FlashOn")
	click("TouchLight")
	expect(alice:GetAttribute("FlashOn") ~= lit, "the LIGHT thumb button toggles the flashlight")
	click("TouchLight")
	expect(alice:GetAttribute("FlashOn") == lit, "and toggles it back")
	click("TouchRun")
	Mock.advance(0.5)
	expect(alice:GetAttribute("Running") == true, "the RUN thumb button starts a run")
	click("TouchRun")
	Mock.advance(0.5)
	expect(alice:GetAttribute("Running") == false, "and stops it")
	click("Side/Wallet/ShopButton")
	Mock.advance(0.3)
	expect(ui("Shop").Visible == true and ui("TouchLight").Visible == false and ui("TouchRun").Visible == false, "the thumb buttons step aside while the shop is open")
	click("Side/Wallet/ShopButton")
	Mock.advance(0.3)
	expect(ui("Shop").Visible == false and ui("TouchLight").Visible == true, "and come back when it closes")
	local marks = 0
	for _, child in stageFrame:GetChildren() do
		if child.Name == "PreviewMark" then
			marks += 1
		end
	end
	expect(marks == 3, "the preview outlines Roblox's own touch controls, got " .. marks)
	click("Test/phone")
	click("Test/phone")
	click("Test/phone")
	expect(stageFrame:GetAttribute("Layout") == "tablet" and ui("Side/Card").Size.Y.Offset == fullCard and ui("TouchLight").Visible == true, "the tablet preview keeps the full card and the thumb buttons")
	click("Test/phone")
	expect(stageFrame:GetAttribute("Layout") == "desktop" and stageFrame.Size.X.Scale == 1 and ui("TouchLight").Visible == false and ui("Power/FlashButton").Visible == true, "one more press puts the HUD back to normal")
	expect(ui("Side/Card").Size.Y.Offset == fullCard and ui("Side/Card/List").Visible == true, "with the full card")
	Mock.advance(1.2)
	local castingOnDesktop = lightsCasting()
	expect(castingOnDesktop == bigLights and dustOn() == #tags:GetTagged("Dust"), "back on a desktop the shadows and the dust return")
	-- The dressing that moves: the ticker scrolls and the atrium sign turns.
	local tickerLabels = tags:GetTagged("Ticker")
	local tickerLabel = tickerLabels[#tickerLabels]
	local tickerAt = tickerLabel.Position.X.Offset
	local turningSign
	for _, part in tags:GetTagged("Turning") do
		if part.Name == "AtriumSign" and part.Parent then
			turningSign = part
		end
	end
	local signLook = turningSign.CFrame.LookVector
	Mock.advance(0.5)
	expect(tickerLabel.Position.X.Offset ~= tickerAt, "the ticker scrolls")
	expect((turningSign.CFrame.LookVector - signLook).Magnitude > 0.001, "the atrium sign turns")
	for i = 1, 3 do
		for _, line in string.split(ui("Side/Card/StampText" .. tostring(i)).Text, "\n") do
			expect(#line <= 40, "loyalty card lines stay short enough to fit: '" .. line .. "'")
		end
	end
end
click("Power/FlashButton")
expect(alice:GetAttribute("FlashOn") == true, "the HUD light button switches the flashlight on")
expect(plays("Click") >= 1, "buttons click")
game:GetService("UserInputService").InputBegan:Fire({ KeyCode = Enum.KeyCode.F }, false)
Mock.advance(0.25)
expect(alice:GetAttribute("FlashOn") == false, "the F key switches it off")

-- Stamp 1: map the riddles on the HUD back to product names, like a player would.
local riddles = string.split(state:GetAttribute("List"), "\n")
expect(#riddles == 3, "three riddles on the shopping list")
expect(ui("Side/Card/List").Text == state:GetAttribute("List"), "HUD shows the riddles")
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
-- A prompt set off from across the mall (a modified client) is ignored.
promptOf(shelves[unwanted]).Triggered:Fire(alice)
expect(state:GetAttribute("Cart") == "" and shelves[unwanted].Transparency == 0, "prompts triggered from far away are ignored")
place(alice, cellCenter("4,1"))
use(alice, shelves[unwanted])
for name in wanted do
	use(alice, shelves[name])
end
expect(shelves[unwanted].Transparency == 1, "picked items leave the shelf")
local register = named("Register")[1]
use(alice, register)
expect(state:GetAttribute("Cart") == "", "a wrong cart is emptied")
expect(shelves[unwanted].Transparency == 0 and promptOf(shelves[unwanted]).Enabled, "wrong cart is restocked")
expect(toasted("restocked", mark), "players are told the cart was wrong")
expect(toasted("The label reads:", mark), "picking a product up shows its small print")
local labelled = 0
for _, item in Config.Groceries do
	if type(item.label) == "string" and #item.label > 0 and type(item.riddle) == "string" then
		labelled += 1
	end
end
expect(labelled == #Config.Groceries and #Config.Groceries == 17, "all seventeen products have a riddle and a label")
expect(state:GetAttribute("Stamp1") ~= true, "no stamp for a wrong cart")
for name in wanted do
	use(bob, shelves[name])
end
local tokensBefore = alice:GetAttribute("Tokens")
use(alice, register)
expect(state:GetAttribute("Stamp1") == true, "stamp 1 from a correct cart")
Mock.advance(0.3)
expect(plays("Chime") >= 2, "a stamp plays the two-note chime")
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
use(alice, keypadPart)
expect(sawMessage("Keypad", mark), "keypad opens for the player")
expect(ui("Keypad").Visible == true, "keypad panel appears on screen")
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
for digit in string.gmatch(code, "%d") do
	click("Keypad/Key" .. digit)
end
expect(string.gsub(ui("Keypad/Entry").Text, " ", "") == code, "keypad shows the typed digits")
click("Keypad/KeyOK")
expect(door.CanCollide == false, "right code typed on the keypad opens the security office")
expect(ui("Keypad").Visible == false, "keypad closes after entering a code")
local machine = named("StampMachine")[1]
use(alice, machine)
expect(state:GetAttribute("Stamp2") == true, "stamp 2 from the security desk")

-- Stamp 3: fuses.
local breaker = named("Breaker")[1]
use(alice, breaker)
expect(state:GetAttribute("Stamp3") ~= true, "breaker needs fuses")
for _, fuse in named("Fuse") do
	use(bob, fuse)
end
expect(state:GetAttribute("Fuses") == 3 and #named("Fuse") == 0, "three fuses collected")
expect(state:GetAttribute("ExitOpen") ~= true, "exit stays shut until the last stamp")
use(alice, breaker)
expect(state:GetAttribute("Stamp3") == true, "stamp 3 from the breaker")
expect(state:GetAttribute("ExitOpen") == true, "exit opens with three stamps")
expect(named("ExitDoor")[1].CanCollide == false, "exit door lets players through")
Mock.advance(0.5)
expect(string.sub(ui("Guide").Text, 1, 4) == "EXIT", "once the exit opens the guide points to it: " .. tostring(ui("Guide").Text))

-- Bonus job: the HUD hint leads to one of the lost items.
local hint = state:GetAttribute("Wanted")
expect(string.find(ui("Side/Card/Bonus").Text, hint, 1, true) ~= nil, "HUD shows the bonus job")
local wantedName, otherName
for _, item in Config.LostItems do
	if item.hint == hint then
		wantedName = item.name
	elseif not otherName then
		otherName = item.name
	end
end
local property = {}
for _, part in named("LostItem") do
	property[promptOf(part).ObjectText] = part
end
local claim = promptOf(named("ClaimDesk")[1])
mark = #Mock.sent
use(alice, property[otherName])
expect(alice:GetAttribute("Carrying") == otherName and property[otherName].Transparency == 1, "a lost item can be carried")
use(alice, property[wantedName])
expect(alice:GetAttribute("Carrying") == otherName, "only one item can be carried")
Mock.advance(0.3)
expect(string.find(ui("Side/Card/Bonus").Text, "Carrying: " .. otherName, 1, true) ~= nil, "HUD shows what is being carried")
use(alice, claim)
expect(alice:GetAttribute("Carrying") == "" and property[otherName].Transparency == 0, "the wrong item goes back where it was")
expect(toasted("did not want", mark), "handing in the wrong item is announced")
local bobBefore = bob:GetAttribute("Tokens")
use(alice, property[wantedName])
use(alice, claim)
expect(bob:GetAttribute("Tokens") == bobBefore + Config.REWARD.lostItem, "returning the right item pays the whole team")
expect(state:GetAttribute("Wanted") == "", "the bonus job is marked done")
use(bob, property[otherName])
expect(bob:GetAttribute("Carrying") == otherName, "Bob picks something up before being caught")

-- Battery pickup and flashlight.
bob:SetAttribute("Battery", 20)
use(bob, named("Battery")[1])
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
expect(bob:GetAttribute("Carrying") == "" and property[otherName].Transparency == 0, "a caught player drops what they carried")
expect(status(alice) == "Active" and cellOf(alice) == "1,4", "a player in the locked office is left alone")
expect(bob:GetAttribute("Battery") < 70, "battery drains while the light is on")
print(string.format("  Night Manager caught Bob after %.0f s", caughtAfter or -1))

-- Rescue from Lost & Found.
use(alice, named("ClaimDesk")[1])
Mock.advance(0.3)
expect(status(bob) == "Active" and cellOf(bob) == "6,4", "claiming frees the lost player into the corridor, got " .. cellOf(bob))

-- Hiding: the Night Manager walks the floor for two minutes and Bob stays safe.
local boothPart = named("BoothCurtain")[1]
place(bob, boothPart.Position - Vector3.new(0, boothPart.Position.Y, 0))
use(bob, boothPart)
expect(bob:GetAttribute("Hidden") == true and rootOf(bob).Anchored == true, "player hides in a booth")
Mock.advance(120)
expect(status(bob) == "Active", "a hidden player is not caught")
use(bob, boothPart)
expect(bob:GetAttribute("Hidden") == false and rootOf(bob).Anchored == false, "player steps out of the booth")

-- Mannequins creep up on a shopper who is not looking, and freeze when watched.
do
	local model = named("Mannequin")[1]
	expect(model ~= nil, "this mall has mannequins")
	local keep = { Config.MANAGER.sightLit, Config.MANAGER.sightDark, Config.MANAGER.catchRadius }
	Config.MANAGER.sightLit, Config.MANAGER.sightDark, Config.MANAGER.catchRadius = 0, 0, 0 -- keep the Night Manager out of this test
	local torso = model.PrimaryPart
	local home = torso.Position
	local middle = cellCenter(Layout.key(Layout.cellAt(home.X, home.Z))) + Vector3.new(0, 3, 0)
	local function flat(a, b)
		return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
	end
	local away = middle + (middle - Vector3.new(home.X, 3, home.Z))
	bob:SetAttribute("Battery", 100)
	bob.Character:PivotTo(CFrame.lookAt(middle, away))
	Mock.advance(1)
	expect(flat(torso.Position, middle) < flat(home, middle) - 2, "an unwatched mannequin creeps toward the shopper")
	local frozenAt = torso.Position
	bob.Character:PivotTo(CFrame.lookAt(middle, Vector3.new(frozenAt.X, 3, frozenAt.Z)))
	Mock.advance(3)
	expect((torso.Position - frozenAt).Magnitude < 0.01, "a mannequin does not move while it is watched")
	bob.Character:PivotTo(CFrame.lookAt(middle, away))
	mark = #Mock.sent
	expect(waitFor(20, function()
		return bob:GetAttribute("Battery") == 0
	end) ~= nil, "a mannequin that reaches a shopper kills the flashlight")
	expect(toasted("mannequin", mark) and status(bob) == "Active", "the shopper is told, and is not removed from play")
	Config.MANAGER.sightLit, Config.MANAGER.sightDark, Config.MANAGER.catchRadius = keep[1], keep[2], keep[3]
	bob:SetAttribute("Battery", 100)
end

-- New players get the three tips, once.
local tips = 0
for _, message in Mock.sent do
	if message.to == alice and message.args[1] == "Toast" and string.sub(message.args[2], 1, 4) == "Tip:" then
		tips += 1
	end
end
expect(tips == 3, "a first-time player gets three tips, got " .. tips)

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
expect(status(alice) == "Active", "a faked exit touch from across the mall is ignored")
place(alice, cellCenter("4,7"))
place(bob, cellCenter("4,7"))
-- The newest receipt handed to a player since a point in the message log.
local slips = {}
function slips.of(p, sinceIndex)
	local found = nil
	for i = sinceIndex + 1, #Mock.sent do
		local m = Mock.sent[i]
		if m.to == p and m.args[1] == "Receipt" then
			found = m.args[2]
		end
	end
	return found
end
function slips.line(slip, label)
	for _, line in slip.lines do
		if line.label == label then
			return line
		end
	end
	return { count = 0, tokens = 0 }
end
do
	-- Calling out, by the exit where the Night Manager cannot reach (his hearing is tested at the very end).
	local hearing, seconds = Config.CALL.hearing, Config.CALL.seconds
	Config.CALL.hearing = 0
	Config.CALL.seconds = 1
	local head = alice.Character:FindFirstChild("Head")
	local before = #Mock.sent
	game:GetService("UserInputService").InputBegan:Fire({ KeyCode = Enum.KeyCode.Q }, false)
	local board = head:FindFirstChild("Callout")
	expect(board ~= nil and board.AlwaysOnTop == true and string.find(board.CalloutText.Text, "OVER HERE", 1, true) ~= nil and string.find(board.CalloutText.Text, alice.DisplayName, 1, true) ~= nil, "Q puts an OVER HERE marker with the caller's name over their head, visible through walls")
	local told = { bob = 0, alice = 0 }
	for i = before + 1, #Mock.sent do
		local m = Mock.sent[i]
		if m.args[1] == "Called" then
			if m.to == bob then
				told.bob += 1
			elseif m.to == alice then
				told.alice += 1
			end
		end
	end
	expect(told.bob == 1 and told.alice == 0, "the teammate is told who called, the caller is not: " .. told.bob .. " and " .. told.alice)
	before = #Mock.sent
	send(alice, "Call")
	expect(#Mock.sent == before, "a second call inside the cooldown does nothing")
	Mock.advance(1.3)
	expect(head:FindFirstChild("Callout") == nil, "the marker comes down by itself")
	net:FireClient(alice, "Called", "Bob")
	Mock.advance(0.1)
	local heard = false
	for _, t in ui("Toasts"):GetDescendants() do
		if t:IsA("TextLabel") and string.find(t.Text, "Bob is calling", 1, true) then
			heard = true
		end
	end
	expect(heard, "being called shows who is calling")
	Config.CALL.hearing = hearing
	Config.CALL.seconds = seconds
end
slips.mark = #Mock.sent
exitLight.Touched:Fire(rootOf(alice))
expect(status(alice) == "Escaped", "touching the exit light wakes the player")
do
	-- The receipt: what the dream paid, line by line, handed over on waking.
	local slip = slips.of(alice, slips.mark)
	expect(slip ~= nil and slip.outcome == "Escaped" and slip.level == "GROUND FLOOR", "waking up hands the player a receipt for the dream")
	if slip then
		local sum = 0
		for _, line in slip.lines do
			sum += line.tokens
		end
		expect(sum == slip.total and slip.total > 0, "the receipt's lines add up to its total: " .. sum .. " and " .. tostring(slip.total))
		expect(slips.line(slip, "WOKE UP").tokens == Config.REWARD.escape and slips.line(slip, "WOKE UP").count == 1, "waking up is on it once, at the escape reward")
		expect(slips.line(slip, "LOYALTY STAMP").count == 3 and slips.line(slip, "LOYALTY STAMP").tokens == 3 * Config.REWARD.stamp, "three stamps are one line, counted: " .. slips.line(slip, "LOYALTY STAMP").count)
		expect(slip.member == 0 and slip.friends == false, "with no pass on sale there is no member price, and no friends line for strangers")
		expect(ui("Receipt").Visible == false, "the receipt waits for the fade to lift")
		Mock.advance(Config.RECEIPT.delay + 0.3)
		expect(ui("Receipt").Visible == true and ui("Receipt/Total").Text == tostring(slip.total), "then it is on screen with the total: " .. ui("Receipt/Total").Text)
		expect(string.find(ui("Receipt/Sub").Text, "GROUND FLOOR - YOU WOKE UP", 1, true) ~= nil, "headed with the level and how it ended: " .. ui("Receipt/Sub").Text)
		expect(ui("Receipt/Member").Visible == false and ui("Receipt/Join").Visible == false and ui("Receipt/Friends").Visible == false, "no member price or friends line on this one")
		local printed = 0
		for i = 1, 9 do
			if ui("Receipt/Item" .. i).Visible then
				printed += 1
			end
		end
		expect(printed == #slip.lines, "one printed row per line: " .. printed .. " of " .. #slip.lines)
		local keep = ui("Receipt/Keep")
		expect(keep.Position.Y.Offset + keep.Size.Y.Offset <= ui("Receipt").Size.Y.Offset and ui("Receipt").Size.Y.Offset <= 460, "the paper is cut to fit what is printed, and fits where the shop fits")
		click("Receipt/Keep")
		expect(ui("Receipt").Visible == false, "KEEP THE RECEIPT puts it away")
	end
end
do
	-- A receipt with a member price, as a player sees it when the pass is on sale.
	-- Alice has woken up and Bob is safe by the exit, so there is time; the waits are shortened anyway.
	local keepTimes = { delay = Config.RECEIPT.delay, seconds = Config.RECEIPT.seconds }
	Config.RECEIPT.delay = 0.2
	Config.RECEIPT.seconds = 1.5
	local slip = { level = "LEVEL B1", outcome = "Lost", total = 105, member = 210, friends = true, lines = { { label = "LOYALTY STAMP", count = 3, tokens = 45 }, { label = "WOKE UP", count = 1, tokens = 60 } } }
	net:FireClient(alice, "Receipt", slip)
	Mock.advance(Config.RECEIPT.delay + 0.3)
	expect(ui("Receipt").Visible == true and ui("Receipt/Item1").Text == "LOYALTY STAMP x3" and ui("Receipt/Paid1").Text == "45" and ui("Receipt/Item2").Text == "WOKE UP", "rows read item, count and tokens: " .. ui("Receipt/Item1").Text)
	expect(ui("Receipt/Member").Visible == true and string.find(ui("Receipt/Member").Text, "210", 1, true) ~= nil and ui("Receipt/Join").Visible == true, "a non-member is shown what a member would have been paid")
	expect(ui("Receipt/Friends").Visible == true and string.find(ui("Receipt/Friends").Text, "+15%", 1, true) ~= nil, "and the friends bonus is noted")
	expect(string.find(ui("Receipt/Sub").Text, "HELD AT LOST & FOUND", 1, true) ~= nil, "a player who never got out is told so")
	click("Receipt/Join")
	expect(ui("Receipt").Visible == false and ui("Shop").Visible == true, "SEE MEMBERSHIP swaps the receipt for the shop")
	click("Side/Wallet/ShopButton")
	expect(ui("Shop").Visible == false, "and the shop closes again")
	net:FireClient(alice, "Receipt", slip)
	Mock.advance(Config.RECEIPT.delay + 0.3)
	expect(ui("Receipt").Visible == true, "a second receipt shows like the first")
	Mock.advance(Config.RECEIPT.seconds + 0.5)
	expect(ui("Receipt").Visible == false, "left alone, the receipt puts itself away")
	slip.member = 105
	net:FireClient(alice, "Receipt", slip)
	Mock.advance(Config.RECEIPT.delay + 0.3)
	expect(ui("Receipt").Visible == true and ui("Receipt/Join").Visible == false, "no offer when membership would have paid no more")
	click("Receipt/Keep")
	Config.RECEIPT.delay = keepTimes.delay
	Config.RECEIPT.seconds = keepTimes.seconds
end
expect(plays("Wake") == 1 and plays("Rumble") >= 1 and plays("Take") >= 2, "escape, shift and pick-up sounds have played")
expect(alice:GetAttribute("Escapes") == 1 and alice:GetAttribute("Tokens") == tokensBefore + Config.REWARD.escape, "escape is recorded and paid")
exitLight.Touched:Fire(rootOf(bob))
expect(waitFor(30, function()
	return state:GetAttribute("Phase") == "Intermission"
end) ~= nil, "the round ends once everyone is out")
Mock.advance(1)
expect(workspace:FindFirstChild("Mall") == nil, "the old mall is removed")
expect(status(alice) == "Lobby" and status(bob) == "Lobby", "everyone is back in the lobby")
expect(rootOf(alice).Position.Z < -1000, "escaped players are back in the parking lot")
local function hasBadge(p, id)
	for _, b in Mock.badges do
		if b.userId == p.UserId and b.badgeId == id then
			return true
		end
	end
	return false
end
expect(hasBadge(alice, 777) and hasBadge(bob, 777), "escaping awards the badge when its ID is set")
expect(hasBadge(alice, 778) and not hasBadge(bob, 778), "the rescuer badge goes to the rescuer only")
expect(#Mock.badges == 3, "badges with no ID are not awarded, got " .. #Mock.badges)
-- Analytics: the onboarding funnel fired once per step, in order.
local steps = {}
for _, e in Mock.analytics do
	if e.kind == "onboarding" and e.player == alice then
		table.insert(steps, e.step)
	end
end
expect(table.concat(steps, ",") == "1,2,3,4", "onboarding funnel logs joined, first dream, first stamp, first escape; got " .. table.concat(steps, ","))
local function tokenLedger(p)
	local total = 0
	for _, e in Mock.analytics do
		if e.kind == "economy" and e.player == p and e.currency == "MallTokens" then
			total += if e.flow == "Source" then e.amount else -e.amount
		end
	end
	return total
end
expect(tokenLedger(alice) == alice:GetAttribute("Tokens"), "every Mall Token earned is in the economy log")
local owned = alice:GetAttribute("Owned")
expect(string.find(owned, "title_woke", 1, true) ~= nil, "first escape unlocks its title")

-- Daily shift tasks: progress is tracked, finished ones are marked done.
local taskLines = string.split(alice:GetAttribute("Tasks"), ";")
expect(#taskLines == 3, "three shift tasks are drawn for the day")
local progressed = 0
for _, line in taskLines do
	local f = string.split(line, "|")
	expect((tonumber(f[2]) >= tonumber(f[3])) == (f[5] == "1"), "a task is done exactly when its goal is met: " .. line)
	if tonumber(f[2]) > 0 then
		progressed += 1
	end
end
expect(progressed >= 1, "a full dream moves at least one of today's tasks")

-- Shop: cosmetics with Mall Tokens, through the real shop panel.
local balance = alice:GetAttribute("Tokens")
click("Side/Wallet/ShopButton")
expect(ui("Shop").Visible == true, "shop opens from the HUD")
local rows = 0
for _, row in ui("Shop/Items"):GetChildren() do
	if row.ClassName == "Frame" then
		rows += 1
	end
end
expect(rows >= 20, "shop lists products, passes, beams and titles, got " .. rows)
expect(ui("Shop/Items/" .. string.split(taskLines[1], "|")[1]) ~= nil, "the shop shows today's shift tasks")
expect(ui("Shop/Items/Ice/Action").Text == "BUY", "an affordable beam can be bought")
expect(ui("Shop/Items/Lifetime Member/Action").Text == "SOON", "passes without an ID show as coming soon")
expect(ui("Shop/Items/Woke Up Once/Action").Text == "EQUIP", "the earned title is ready to equip")
click("Shop/Items/Ice/Action")
expect(alice:GetAttribute("Tokens") == balance - 100, "buying a beam spends Mall Tokens")
expect(ui("Shop/Items/Ice/Action").Text == "EQUIP", "the shop refreshes after a purchase")
click("Shop/Items/Ice/Action")
expect(alice:GetAttribute("Beam") == "beam_ice", "beam can be equipped")
expect(ui("Shop/Items/Ice/Action").Text == "EQUIPPED", "the shop shows what is equipped")
expect(alice.Character:FindFirstChild("Flashlight", true).Color == Color3.fromRGB(170, 215, 255), "the flashlight takes the beam colour")
click("Shop/Items/1 Wake-Up Token/Action")

-- Promo codes, typed into the shop.
local beforeCode, revivesBeforeCode = alice:GetAttribute("Tokens"), alice:GetAttribute("Revives")
ui("Shop/Code").Text = " welcome "
click("Shop/Redeem")
expect(alice:GetAttribute("Tokens") == beforeCode + 100 and alice:GetAttribute("Revives") == revivesBeforeCode + 1, "a promo code pays out")
ui("Shop/Code").Text = "WELCOME"
click("Shop/Redeem")
ui("Shop/Code").Text = "NOTACODE"
click("Shop/Redeem")
expect(alice:GetAttribute("Tokens") == beforeCode + 100, "a code works once and unknown codes do nothing")

-- Trails: a cosmetic other players can see.
local trail = alice.Character:FindFirstChild("CosmeticTrail", true)
expect(trail ~= nil and trail.Enabled == false, "characters carry a trail that is off by default")
expect(ui("Shop/Items/Ember Trail/Action").BackgroundTransparency == 0.6, "an unaffordable trail's button is greyed out")
ui("Shop/Code").Text = "mallworld"
click("Shop/Redeem")
local beforeTrail = alice:GetAttribute("Tokens")
click("Shop/Items/Ember Trail/Action")
expect(alice:GetAttribute("Tokens") == beforeTrail - 300, "a trail can be bought once affordable, balance " .. beforeTrail)
click("Shop/Items/Ember Trail/Action")
expect(alice:GetAttribute("Trail") == "trail_ember" and trail.Enabled == true, "an equipped trail switches on")
click("Shop/Items/No Trail/Action")
expect(trail.Enabled == false, "the trail can be switched off again")
game:GetService("UserInputService").InputBegan:Fire({ KeyCode = Enum.KeyCode.B }, false)
Mock.advance(0.25)
expect(ui("Shop").Visible == false, "B closes the shop")
send(alice, "Buy", "beam_rose")
send(alice, "Equip", "beam_rose")
expect(alice:GetAttribute("Beam") == "beam_ice", "pass-only cosmetics cannot be bought with tokens")
send(alice, "Buy", "not_a_real_item")
send(alice, "Product", "Revive1") -- id 0: must not error
expect(#Mock.prompts == 0, "nothing is sent to Roblox for a pass or product with no ID")

-- Robux purchases, with IDs set the way the live game has them.
do
	local market = game:GetService("MarketplaceService")
	local Granted = Enum.ProductPurchaseDecision.PurchaseGranted
	local NotYet = Enum.ProductPurchaseDecision.NotProcessedYet
	Config.Products.Revive5.id = 9101
	Config.Products.Tokens1000.id = 9102
	Config.Passes.VIP.id = 9201
	click("Side/Wallet/ShopButton")
	expect(ui("Shop/Items/5 Wake-Up Tokens/Action").Text == "BUY", "a product with an ID is for sale in the shop")
	expect(ui("Shop/Items/250 Mall Tokens/Action").Text == "SOON", "a product without one still says soon")
	expect(ui("Shop/Items/Lifetime Member/Action").Text == "BUY", "a pass with an ID is for sale in the shop")
	click("Shop/Items/5 Wake-Up Tokens/Action")
	click("Shop/Items/Lifetime Member/Action")
	expect(#Mock.prompts == 2, "buying in the shop opens Roblox's purchase prompts, got " .. #Mock.prompts)
	local first, second = Mock.prompts[1], Mock.prompts[2]
	expect(first ~= nil and first.kind == "product" and first.id == 9101 and first.player == alice, "the product prompt is for the right product and player")
	expect(second ~= nil and second.kind == "pass" and second.id == 9201 and second.player == alice, "the pass prompt is for the right pass and player")

	local tokens, revives = alice:GetAttribute("Tokens"), alice:GetAttribute("Revives")
	local function receipt(productId, purchaseId, userId)
		return market.ProcessReceipt({ PlayerId = userId or alice.UserId, ProductId = productId, PurchaseId = purchaseId })
	end
	expect(receipt(9101, "r-1") == Granted, "a paid receipt is granted")
	expect(alice:GetAttribute("Revives") == revives + 5 and alice:GetAttribute("Tokens") == tokens, "five wake-up tokens arrive and nothing else changes")
	expect(receipt(9101, "r-1") == Granted and alice:GetAttribute("Revives") == revives + 5, "the same receipt sent twice pays once")
	expect(receipt(9102, "r-2") == Granted and alice:GetAttribute("Tokens") == tokens + 1000, "a token pack pays its exact amount, with no pass multiplier")
	expect(receipt(4242, "r-3") == NotYet, "a receipt for an unknown product is not marked as granted")
	expect(receipt(9101, "r-4", 123456789) == NotYet, "a receipt for a player who is not here is left for later")
	expect(alice:GetAttribute("Revives") == revives + 5 and alice:GetAttribute("Tokens") == tokens + 1000, "refused receipts change nothing")
	local saved = Mock.stores[Config.DATASTORE]
	local record = saved and saved.data["u_" .. tostring(alice.UserId)]
	expect(record ~= nil and record.revives == revives + 5 and record.tokens == tokens + 1000, "a purchase is saved straight away")

	-- If the save fails, Roblox must be told to ask again, and asking again must not pay twice.
	Mock.faults.saves = true
	expect(receipt(9102, "r-5") == NotYet, "a purchase that could not be saved is not reported as granted")
	Mock.faults.saves = false
	expect(receipt(9102, "r-5") == Granted, "Roblox's retry of that receipt is granted once the save works")
	expect(alice:GetAttribute("Tokens") == tokens + 2000, "the retried receipt paid exactly once")
	record = saved and saved.data["u_" .. tostring(alice.UserId)]
	expect(record ~= nil and record.tokens == tokens + 2000, "the retried purchase is saved")

	game:GetService("UserInputService").InputBegan:Fire({ KeyCode = Enum.KeyCode.B }, false)
	Mock.advance(0.25)
	Config.Products.Revive5.id = 0
	Config.Products.Tokens1000.id = 0
	Config.Passes.VIP.id = 0
end

------------------------------ Round 2: returns, then everyone lost -----------
Config.FORCE_MODIFIER = "blackout"
Config.FORCE_OBJECTIVES = { "groceries", "security", "returns" }
for i = #Config.Memos, 1, -1 do
	if Config.Memos[i].id ~= firstMemo and #Config.Memos > 2 then
		table.remove(Config.Memos, i)
	end
end
expect(toasted("Next dream: LEVEL B1", 0), "after an escape the next level is announced")
Mock.advance(0.5)
expect(ui("Top/Tonight").Text == "NEXT: LEVEL B1  +25% TOKENS", "the HUD shows the coming level in the lot: " .. ui("Top/Tonight").Text)
expect(string.find(workspace.ParkingLot:FindFirstChild("StatusBoard"):FindFirstChild("Text", true).Text, "LEVEL B1", 1, true) ~= nil, "so does the board on the mall")
expect(alice:GetAttribute("Deepest") == 0, "waking up on the ground floor is depth 0")
expect(waitFor(60, function()
	return state:GetAttribute("Phase") == "Dream"
end) ~= nil, "round 2 starts")
Mock.advance(1.5)
local roundTwoMark = #Mock.sent - 40 -- the modifier is announced five seconds in; look back from here
expect(status(alice) == "Active" and cellOf(alice) == "4,4", "round 2 drops players in the atrium")
expect(state:GetAttribute("Stamp1") == false and state:GetAttribute("ExitOpen") == false, "objectives reset")
expect(ui("Top/Tonight").Text == "LEVEL B1  +25% TOKENS  ·  TONIGHT: POWER SAVING" and state:GetAttribute("Depth") == 1, "after an escape the next dream is one level down and the HUD names level and tonight's modifier, shows '" .. ui("Top/Tonight").Text .. "'")
local litCorridors, darkCorridors = 0, 0
for _, panelPart in named("LightPanel") do
	if panelPart:FindFirstChildOfClass("PointLight").Enabled then
		litCorridors += 1
	else
		darkCorridors += 1
	end
end
local dimmed = true
for _, panelPart in named("LightPanel") do
	local now = panelPart:FindFirstChildOfClass("PointLight").Brightness
	local keep = 1 - Config.DEPTH.dimPerLevel
	dimmed = dimmed and (math.abs(now - groundBrightness[1] * keep) < 0.001 or math.abs(now - groundBrightness[2] * keep) < 0.001)
end
expect(dimmed, "level B1 is dimmer than the ground floor")
local tinted = true
for _, panelPart in named("LightPanel") do
	local c = panelPart:FindFirstChildOfClass("PointLight").Color
	tinted = tinted and math.abs(c.R - groundColor.R) + math.abs(c.G - groundColor.G) + math.abs(c.B - groundColor.B) > 0.05
end
expect(tinted, "level B1 has its own ceiling-light colour")

-- Returns: three parcels on the atrium cart, each for a named store.
local parcelParts, hatchParts = named("Parcel"), named("ReturnsHatch")
expect(#parcelParts == 3 and #hatchParts == 3 and #named("ReturnsCart") == 1, "the returns puzzle is laid out: " .. #parcelParts .. " parcels, " .. #hatchParts .. " hatches")
expect(state:GetAttribute("Obj3") == "returns" and #named("Fuse") == 0 and #named("Phone") == 0, "tonight's card has returns on it and no fuses or phones")
local function hatchOf(parcelPart, matching)
	for _, hatchPart in hatchParts do
		if (hatchPart:GetAttribute("Store") == parcelPart:GetAttribute("Store")) == matching then
			return hatchPart
		end
	end
	return nil
end
for _, parcelPart in parcelParts do
	expect(hatchOf(parcelPart, true) ~= nil and (parcelPart.Position - rootOf(alice).Position).Magnitude < 30, "every parcel names a store with a hatch and starts in the atrium")
end
mark = #Mock.sent
use(bob, hatchParts[1])
expect(toasted("Nothing to return", mark), "an empty-handed player is told where the parcels are")
use(bob, parcelParts[1])
expect(bob:GetAttribute("Carrying") == "parcel for " .. parcelParts[1]:GetAttribute("Store") and parcelParts[1].Transparency == 1, "a parcel can be picked up")
use(bob, parcelParts[2])
expect(parcelParts[2].Transparency == 0 and toasted("hands are full", mark), "one parcel at a time")
use(bob, hatchOf(parcelParts[1], false))
expect(bob:GetAttribute("Carrying") == "" and parcelParts[1].Transparency == 0 and state:GetAttribute("Returns") == 0 and toasted("did not sell", mark), "the wrong store sends the parcel back to the cart")
local bobBefore = bob:GetAttribute("Tokens")
for i, parcelPart in parcelParts do
	local who = if i == 2 then alice else bob
	use(who, parcelPart)
	use(who, hatchOf(parcelPart, true))
	expect(state:GetAttribute("Returns") == i and who:GetAttribute("Carrying") == "", "parcel " .. i .. " is returned")
	if i == 1 then
		use(bob, hatchOf(parcelPart, true))
		expect(state:GetAttribute("Returns") == 1, "a hatch takes one parcel only")
		Mock.advance(0.3)
		expect(string.find(ui("Side/Card/StampText3").Text, "(1 of 3)", 1, true) ~= nil, "the HUD counts returned parcels: " .. ui("Side/Card/StampText3").Text)
		expect(typeof(state:GetAttribute("Guide3")) == "Vector3", "the guide points at the cart while parcels wait on it")
	end
end
expect(state:GetAttribute("Stamp3") == true and bob:GetAttribute("Tokens") == bobBefore + 19, "three returns earn the stamp, paid at level B1 rates: " .. (bob:GetAttribute("Tokens") - bobBefore))
Mock.advance(0.3)
expect(state:GetAttribute("Guide3") == nil, "a finished stamp has no guide marker")

-- Staff memos again: the set is now the one from round 1 and one more.
local oldSheet, newSheet
for _, sheetPart in named("Memo") do
	if sheetPart:GetAttribute("Memo") == firstMemo then
		oldSheet = sheetPart
	else
		newSheet = sheetPart
	end
end
expect(oldSheet ~= nil and newSheet ~= nil and #Config.Memos == 2, "round 2 lays out both memos of the shortened set")
local beforeOld = bob:GetAttribute("Tokens")
use(bob, oldSheet)
expect(bob:GetAttribute("Tokens") == beforeOld and bob:GetAttribute("Memos") == 1, "a memo already in the collection pays nothing")
mark = #Mock.sent
use(bob, newSheet)
expect(bob:GetAttribute("Memos") == 2 and bob:GetAttribute("Tokens") == beforeOld + Config.REWARD.memo + Config.REWARD.memoSet, "the last memo pays the set bonus")
expect(toasted("has read every staff memo", mark), "finishing the set is announced")

expect(#named("StallWall") == 5 and #named("Toilet") == 4 and #named("HospitalFloor") == 0, "level B1 has the restrooms but not yet the hospital and school corridors")

-- The dream map (Chloe's idea): one torn piece per dream; it fills in a tile on the HUD map.
local tornPart = named("MapPiece")[1]
expect(#named("MapPiece") == 1 and alice:GetAttribute("MapCount") == 0, "one piece of the dream map lies in the mall")
local firstPiece = tornPart:GetAttribute("Piece")
local pieceTokens = { alice:GetAttribute("Tokens"), bob:GetAttribute("Tokens") }
mark = #Mock.sent
use(alice, tornPart)
expect(#named("MapPiece") == 0 and toasted("found a piece of a map", mark), "picking the piece up shares what it shows")
expect(alice:GetAttribute("MapCount") == 1 and bob:GetAttribute("MapCount") == 1 and alice:GetAttribute("Maps") == firstPiece, "everyone in the dream collects it")
expect(alice:GetAttribute("Tokens") == pieceTokens[1] + Config.REWARD.mapPiece and bob:GetAttribute("Tokens") == pieceTokens[2] + Config.REWARD.mapPiece, "a new piece pays each of them")
click("Side/Wallet/MapButton")
local shown, hidden = 0, 0
for i, piece in Config.MapPieces do
	local tileName = ui("Map/Tile" .. i .. "/Name").Text
	if tileName == piece.name and piece.id == firstPiece then
		shown += 1
	elseif tileName == "?" then
		hidden += 1
	end
end
expect(ui("Map").Visible == true and shown == 1 and hidden == #Config.MapPieces - 1 and string.find(ui("Map/Title").Text, "1 / 9", 1, true) ~= nil, "the map panel shows the found tile and hides the rest: " .. ui("Map/Title").Text)
click("Side/Wallet/MapButton")
expect(ui("Map").Visible == false and string.find(ui("Side/Wallet/Revives").Text, "Map 1/9", 1, true) ~= nil, "the map closes and the wallet counts pieces: " .. ui("Side/Wallet/Revives").Text)

-- Loose change (Chloe's): walk over a coin for a few tokens. From across the mall it does not count.
local coinParts = named("Coin")
expect(#coinParts == Config.COINS, "ten coins lie on the corridor floors")
local coinTokens = alice:GetAttribute("Tokens")
local aliceWas = rootOf(alice).Position
place(alice, Vector3.new(Config.LOBBY_CENTER.X, 0, Config.LOBBY_CENTER.Z))
coinParts[1].Touched:Fire(rootOf(alice))
expect(alice:GetAttribute("Tokens") == coinTokens and #named("Coin") == Config.COINS, "a coin cannot be collected from far away")
place(alice, Vector3.new(coinParts[1].Position.X, 0, coinParts[1].Position.Z))
coinParts[1].Touched:Fire(rootOf(alice))
expect(alice:GetAttribute("Tokens") == coinTokens + Config.REWARD.coin and #named("Coin") == Config.COINS - 1, "walking over a coin pockets it")
place(alice, Vector3.new(aliceWas.X, 0, aliceWas.Z))

-- Vending machines: one boost each, paid for in Mall Tokens.
local machineOf = {}
for _, machinePart in named("VendingMachine") do
	machineOf[machinePart:GetAttribute("Item")] = machinePart
end
expect(#named("VendingMachine") == 4 and machineOf.coffee ~= nil and machineOf.battery ~= nil and machineOf.toy ~= nil and machineOf.soda ~= nil, "four vending machines stand in the mall")
local bobHumanoid = bob.Character:FindFirstChildOfClass("Humanoid")
local wallet = bob:GetAttribute("Tokens")
mark = #Mock.sent
bob:SetAttribute("Battery", 100)
use(bob, machineOf.battery)
expect(bob:GetAttribute("Tokens") == wallet and toasted("already full", mark), "a full flashlight is not charged for batteries")
bob:SetAttribute("Battery", 12)
use(bob, machineOf.battery)
expect(bob:GetAttribute("Battery") == 100 and bob:GetAttribute("Tokens") == wallet - 25, "batteries refill the flashlight for 25 tokens")
Config.COFFEE_SECONDS = 2
use(bob, machineOf.coffee)
expect(bobHumanoid.WalkSpeed == Config.COFFEE_SPEED and bob:GetAttribute("Tokens") == wallet - 65, "coffee makes the player faster for 40 tokens")
local aliceWallet = alice:GetAttribute("Tokens")
use(alice, machineOf.coffee)
Mock.advance(0.3)
expect(alice:GetAttribute("Tokens") == aliceWallet - 40 and string.find(ui("Side/Card/Bonus").Text, "Coffee: ", 1, true) ~= nil, "the card counts the coffee down: " .. ui("Side/Card/Bonus").Text)
use(bob, machineOf.coffee)
expect(bob:GetAttribute("Tokens") == wallet - 65 and toasted("still buzzing", mark), "a second coffee is refused and not charged")
Mock.advance(2.6)
expect(bobHumanoid.WalkSpeed == Config.WALK_SPEED and toasted("worn off", mark), "the coffee wears off")
Config.COFFEE_SECONDS = 25
Config.Vending[3].cost = 1000000
use(bob, machineOf.toy)
expect(bob:GetAttribute("Tokens") == wallet - 65 and toasted("do not have enough", mark), "a player who cannot afford it is told and keeps their tokens")
Config.Vending[3].cost = 30
use(bob, machineOf.toy)
expect(bob:GetAttribute("Tokens") == wallet - 95 and toasted("wound up a toy", mark), "the wind-up toy is sold and announced")
-- Dream Soda (Chloe's): Alice sees puzzle pieces through walls for a while, through a blur.
local function glowCount()
	local count = 0
	for _, item in workspace:GetDescendants() do
		if item.ClassName == "Highlight" and item.Name == "SodaGlow" then
			count += 1
		end
	end
	return count
end
local blur = game:GetService("Lighting"):FindFirstChild("DreamSoda")
expect(blur ~= nil and blur.Enabled == false and glowCount() == 0, "no soda effect before drinking one")
Config.SODA_SECONDS = 2
local sodaWallet = alice:GetAttribute("Tokens")
use(alice, machineOf.soda)
Mock.advance(0.3)
expect(alice:GetAttribute("Tokens") == sodaWallet - 35 and blur.Enabled == true and blur.Size == Config.SODA_BLUR, "Dream Soda costs 35 tokens and blurs the view")
expect(glowCount() > 0 and glowCount() <= 24, "puzzle pieces glow through walls, never more than Roblox can draw: " .. glowCount())
use(alice, machineOf.soda)
expect(alice:GetAttribute("Tokens") == sodaWallet - 35, "a second soda is refused while the first lasts")
Mock.advance(2.2)
expect(blur.Enabled == false and glowCount() == 0, "the soda wears off and the glow is cleaned up")
Config.SODA_SECONDS = 15

local vendSpent = 0
for _, e in Mock.analytics do
	if e.kind == "economy" and e.player == bob and e.flow == "Sink" and string.sub(tostring(e.sku), 1, 5) == "vend_" then
		vendSpent += e.amount
	end
end
expect(vendSpent == 95, "vending purchases are in the economy log: " .. vendSpent)
expect(litCorridors == 1 and darkCorridors == 20, "Power Saving leaves only the atrium lit: " .. litCorridors .. " lit, " .. darkCorridors .. " dark")
send(alice, "Flash")
send(bob, "Flash")
mark = #Mock.sent
local strongestFear, loudestPulse, fastestPulse = 1, 0, 0
local keys = { loudest = 0, quietest = 1, fastest = 0, slowest = 9 }
keys.ring = named("NightManager")[1]:FindFirstChild("Keys")
keys.jingle = keys.ring and keys.ring:FindFirstChild("KeysJingle")
expect(keys.jingle ~= nil and keys.jingle.Looped == true and keys.jingle.Playing == true and keys.jingle.RollOffMaxDistance == Config.SOUND.keysFar, "the Night Manager's keys jingle from his belt and fade with distance")
expect(waitFor(400, function()
	if keys.jingle and keys.jingle.Parent then
		keys.loudest = math.max(keys.loudest, keys.jingle.Volume)
		keys.quietest = math.min(keys.quietest, keys.jingle.Volume)
		keys.fastest = math.max(keys.fastest, keys.jingle.PlaybackSpeed or 1)
		keys.slowest = math.min(keys.slowest, keys.jingle.PlaybackSpeed or 1)
	end
	strongestFear = math.min(strongestFear, ui("Fear").BackgroundTransparency)
	local pulse = SoundService:FindFirstChild("Heartbeat")
	if pulse then
		loudestPulse = math.max(loudestPulse, pulse.Volume or 0)
		fastestPulse = math.max(fastestPulse, pulse.PlaybackSpeed or 0)
	end
	return status(alice) == "Lost" and status(bob) == "Lost"
end) ~= nil, "two players standing still in the atrium are both caught")
expect(strongestFear < 0.9, "the screen reddens as the Night Manager closes in")
expect(keys.loudest == Config.SOUND.keysVolume and keys.fastest == Config.SOUND.keysChaseSpeed, string.format("the keys are loud while he walks and quick while he hunts: loudest %.2f, fastest %.2f", keys.loudest, keys.fastest))
expect(keys.slowest == 1 or keys.quietest < Config.SOUND.keysVolume, string.format("the keys are slower on patrol or quiet when he stops: slowest %.2f, quietest %.2f", keys.slowest, keys.quietest))
expect(SoundService:FindFirstChild("Keys") == nil, "the keys are heard from his belt only, not everywhere at once")
expect(plays("Heartbeat") >= 1 and loudestPulse > 0.3 and fastestPulse > 1, string.format("the heartbeat plays, louder and faster, as it closes in: %d plays, loudest %.2f, fastest %.2f", plays("Heartbeat"), loudestPulse, fastestPulse))
Mock.advance(1) -- let the server notice nobody is left and the HUD refresh
expect(ui("Lost").Visible == true, "the Lost & Found panel appears")
expect(toasted("Tonight: Power Saving", math.max(0, roundTwoMark)), "the modifier is announced")
click("Lost/WatchButton") -- nobody to watch: must not error or move the camera
expect(workspace.CurrentCamera.CameraSubject == nil or workspace.CurrentCamera.CameraSubject == alice.Character:FindFirstChild("Humanoid"), "with nobody to watch the camera stays on the player")
expect(string.find(ui("Lost/LostText").Text, "dream ends in", 1, true) ~= nil, "the panel counts down when nobody is left")
expect(waitFor(Config.EMPTY_GRACE + 10, function()
	return state:GetAttribute("Phase") ~= "Dream"
end) ~= nil, "the dream ends when nobody is left to help")
expect(toasted("Everyone is in Lost & Found", mark), "players are told why the dream ended")
expect(state:GetAttribute("Depth") == 0 and toasted("back on the ground floor", mark), "a dream nobody wakes from resets the level")
expect(state:GetAttribute("HoldDepth") == 1 and state:GetAttribute("HoldCost") == Config.ELEVATOR.perLevel and toasted("Anyone can hold it at LEVEL B1 for " .. Config.ELEVATOR.perLevel, mark), "and the elevator can be held at the level just lost: " .. tostring(state:GetAttribute("HoldDepth")))
expect(waitFor(20, function()
	return state:GetAttribute("Phase") == "Intermission"
end) ~= nil, "back to intermission after a lost round")

------------------------------ Round 3: closing time, late join, death --------
Config.ROUND_LENGTH = 320
Config.FORCE_MODIFIER = "clearance"
Config.FORCE_OBJECTIVES = { "timeclock", "fuses", "phones" }
Config.FORCE_DEPTH = 2
-- The dream map: leave only a piece nobody has, so this dream lays it out and it completes the map.
local keepPiece = nil
for _, piece in Config.MapPieces do
	if piece.id ~= firstPiece then
		keepPiece = piece
		break
	end
end
table.clear(Config.MapPieces)
table.insert(Config.MapPieces, keepPiece)
Config.GROUP_ID = 4242
local dave = addBot("Dave")
Mock.groups[nextId + 1] = 4242
local erin = addBot("Erin")
-- Dave and Erin are on each other's friends list.
Mock.friends[dave.UserId] = { [erin.UserId] = true }
Mock.friends[erin.UserId] = { [dave.UserId] = true }
local friendsMark = #Mock.sent
expect(dave:GetAttribute("Revives") == Config.STARTING_REVIVES, "no group bonus for non-members")
expect(erin:GetAttribute("Revives") == Config.STARTING_REVIVES + 1 and erin:GetAttribute("Member") == true, "group members get a bonus Wake-Up Token")
expect(waitFor(60, function()
	return state:GetAttribute("Phase") == "Dream"
end) ~= nil, "round 3 starts")
Mock.advance(1.5)
expect(math.abs((state:GetAttribute("EndsAt") - Mock.now()) - 238.5) < 3, "Clearance Event shortens the dream to three quarters")
expect(state:GetAttribute("Depth") == 2 and ui("Top/Tonight").Text == "LEVEL B2  +50% TOKENS  ·  TONIGHT: CLEARANCE EVENT", "a pinned level shows on the HUD: " .. ui("Top/Tonight").Text)
place(bob, cellCenter("4,7")) -- the exit vestibule is out of the Night Manager's reach
place(dave, cellCenter("4,7"))
place(erin, cellCenter("4,7"))
expect(#named("NightManager") == 2, "a second Night Manager joins a four-player dream")
expect(dave:GetAttribute("WithFriends") == true and erin:GetAttribute("WithFriends") == true, "two friends in the same dream both get the friends bonus")
expect(alice:GetAttribute("WithFriends") ~= true and bob:GetAttribute("WithFriends") ~= true, "and nobody else does")
do
	local told = 0
	for i = friendsMark + 1, #Mock.sent do
		local m = Mock.sent[i]
		if m.args[1] == "Toast" and string.find(m.args[2], "Shopping with a friend: +15%", 1, true) and (m.to == dave or m.to == erin) then
			told += 1
		end
	end
	expect(told == 2, "each of the two is told once, got " .. told)
end
expect(typeof(state:GetAttribute("ManagerPos2")) == "Vector3" or Mock.advance(0.5) == nil and typeof(state:GetAttribute("ManagerPos2")) == "Vector3", "both positions are published")

-- Carol is Alice's friend, but Roblox's friends lookup is failing as she joins.
Mock.friends[alice.UserId] = { [nextId + 1] = true }
Mock.friends[nextId + 1] = { [alice.UserId] = true }
Mock.faults.friends = true
local carol = addBot("Carol")
expect(status(carol) == "Lobby", "a late player waits in the lobby")
local lobbyDoors = promptOf(workspace.ParkingLot:FindFirstChild("Doors"))
expect(lobbyDoors.Enabled == true, "mall doors are open during a dream")
use(carol, lobbyDoors)
Mock.advance(1.5)
expect(status(carol) == "Active" and cellOf(carol) == "4,4", "a late player can walk in")
expect(carol:GetAttribute("WithFriends") ~= true and alice:GetAttribute("WithFriends") ~= true, "a failed friends lookup gives no bonus and breaks nothing")
Mock.faults.friends = false
Mock.friends[alice.UserId] = nil
Mock.friends[carol.UserId] = nil
place(carol, cellCenter("4,7"))

-- Alice resets her character mid-round.
alice.Character:FindFirstChild("Humanoid").Died:Fire()
expect(status(alice) == "Lost", "dying in the dream counts as being caught")
respawnAlice()
Mock.advance(1)
expect(cellOf(alice) == "7,4", "a respawned lost player goes to Lost & Found, got " .. cellOf(alice))
click("Lost/WatchButton")
local camera = workspace.CurrentCamera
local subject = camera.CameraSubject
expect(subject ~= nil and subject.Parent ~= alice.Character and Players:GetPlayerFromCharacter(subject.Parent) ~= nil, "a lost player can watch a teammate")
local hadRevives = alice:GetAttribute("Revives")
click("Lost/ReviveButton")
Mock.advance(0.3)
expect(status(alice) == "Active" and alice:GetAttribute("Revives") == hadRevives - 1, "the panel's button spends a Wake-Up Token")
expect(ui("Lost").Visible == false, "the Lost & Found panel goes away")
expect(camera.CameraSubject == alice.Character:FindFirstChild("Humanoid"), "the camera returns to the player after a revive")
place(alice, cellCenter("4,7"))
local showing = 0
for _, t in ui("Toasts"):GetChildren() do
	if t.ClassName == "TextLabel" then
		showing += 1
	end
end
expect(showing >= 1 and showing <= 4, "between one and four toasts are on screen, got " .. showing)

-- Tonight's card is fuses, phones and time clocks.
expect(state:GetAttribute("Obj1") == "fuses" and state:GetAttribute("Obj2") == "phones" and state:GetAttribute("Obj3") == "timeclock", "the card lists tonight's three puzzles in display order")
expect(#named("SaleTag") == 0 and #named("Fuse") == 3 and #named("Phone") == 6 and #named("TimeClock") == 4 and #named("Parcel") == 0 and #named("ReturnsHatch") == 0, "only tonight's puzzle pieces are in the mall")
expect(#named("HospitalFloor") == 1 and #named("SchoolFloor") == 1 and #named("StallWall") == 5, "level B2 has a hospital corridor, a school corridor and the restrooms")
-- The dream map again: the only piece left to find is in this dream, and it completes the map.
local lastPiece = named("MapPiece")[1]
expect(#Config.MapPieces == 1 and lastPiece ~= nil and lastPiece:GetAttribute("Piece") ~= firstPiece, "the dream lays out the piece that is still missing")
local beforeMap = bob:GetAttribute("Tokens")
mark = #Mock.sent
use(bob, lastPiece)
expect(bob:GetAttribute("Tokens") == beforeMap + Config.REWARD.mapPiece + Config.REWARD.mapSet and toasted("mapped the whole dream", mark), "the last piece pays the map bonus: " .. (bob:GetAttribute("Tokens") - beforeMap))

expect(promptOf(named("Register")[1]).Enabled == false and promptOf(named("Keypad")[1]).Enabled == false, "the supermarket till and the keypad are shut tonight")
Mock.advance(0.3)
expect(string.find(ui("Side/Card/StampText3").Text, "Time clocks", 1, true) ~= nil and ui("Side/Card/ListTitle").Visible == false, "the HUD shows tonight's puzzles and hides the shopping list")

-- Time clocks: too slow resets, four in time earns the stamp at double pay.
local clocks = named("TimeClock")
mark = #Mock.sent
use(bob, clocks[1])
use(bob, clocks[1])
expect(state:GetAttribute("Punches") == 1 and state:GetAttribute("PunchEndsAt") > Mock.now(), "the first punch starts the countdown")
Mock.advance(1)
expect(string.find(ui("Side/Card/StampText3").Text, "s left", 1, true) ~= nil, "the HUD counts the time clocks down")
Mock.advance(Config.TIMECLOCK_SECONDS + 1)
expect(state:GetAttribute("Punches") == 0 and toasted("Too slow", mark), "running out of time resets the clocks")
local bobTokens = bob:GetAttribute("Tokens")
for _, clockPart in clocks do
	use(bob, clockPart)
end
expect(state:GetAttribute("Stamp3") == true, "punching all four in time earns the stamp")
expect(bob:GetAttribute("Tokens") == bobTokens + Config.REWARD.stamp * 2 * 1.5, "Clearance Event doubles the stamp reward and level B2 adds half again")

-- Pay phones: three rings, three answers.
for answer = 1, Config.PHONES_TO_ANSWER do
	expect(waitFor(40, function()
		return state:GetAttribute("PhoneHint") ~= ""
	end) ~= nil, "a pay phone rings (" .. answer .. ")")
	local ringing, silent
	for _, phonePart in named("Phone") do
		local lamp
		for _, lampPart in named("PhoneLight") do
			if (lampPart.Position - phonePart.Position).Magnitude < 4 then
				lamp = lampPart
			end
		end
		if lamp:FindFirstChildOfClass("PointLight").Enabled then
			ringing = phonePart
		else
			silent = phonePart
		end
	end
	expect(ringing ~= nil, "exactly the ringing phone is lit")
	if answer == 1 then
		Mock.advance(3)
		local bell
		for _, lampPart in named("PhoneLight") do
			if lampPart:GetAttribute("Ringing") == true then
				bell = lampPart:FindFirstChild("Bell")
			end
		end
		expect(bell ~= nil and (bell.plays or 0) >= 2, "the ringing phone can be heard from where it stands")
	end
	if answer == 1 then
		expect(string.find(ui("Side/Card/StampText2").Text, "Ringing near", 1, true) ~= nil, "the HUD says where it is ringing")
		use(bob, silent)
		expect(state:GetAttribute("Phones") == 0, "answering a silent phone does nothing")
	end
	if ringing then
		use(bob, ringing)
	end
	expect(state:GetAttribute("Phones") == answer, "answering the ringing phone counts")
end
expect(state:GetAttribute("Stamp2") == true, "three answered calls earn the stamp")
for _, fuse in named("Fuse") do
	use(bob, fuse)
end
use(bob, named("Breaker")[1])
expect(state:GetAttribute("ExitOpen") == true, "a card of fuses, phones and time clocks opens the exit; bob is " .. status(bob) .. " in " .. cellOf(bob) .. ", fuses " .. tostring(state:GetAttribute("Fuses")) .. ", stamps " .. tostring(state:GetAttribute("Stamp1")) .. tostring(state:GetAttribute("Stamp2")) .. tostring(state:GetAttribute("Stamp3")) .. ", carrying '" .. tostring(bob:GetAttribute("Carrying")) .. "'")

-- Erin walks out from level B2; the others stay for closing time.
Config.FORCE_DEPTH = -1
local erinTokens = erin:GetAttribute("Tokens")
named("ExitLight")[1].Touched:Fire(rootOf(erin))
expect(status(erin) == "Escaped" and erin:GetAttribute("Deepest") == 2, "waking up on level B2 is remembered")
expect(erin:GetAttribute("Tokens") == erinTokens + math.floor(Config.REWARD.escape * 2 * 1.5 * Config.FRIENDS.bonus + 0.5), "the escape reward is scaled by the level and by the friends bonus: " .. (erin:GetAttribute("Tokens") - erinTokens))

-- Carol leaves the game.
Players.PlayerRemoving:Fire(carol)
carol.Character:Destroy()
carol.Parent = nil

mark = #Mock.sent
expect(waitFor(260, function()
	return state:GetAttribute("Phase") ~= "Dream"
end) ~= nil, "the dream ends at closing time")
expect(toasted("The mall is closed", mark), "closing time is announced")
expect(state:GetAttribute("Depth") == 3 and toasted("Next dream: LEVEL B3", mark), "somebody woke up, so the next dream is one level further down")
expect(waitFor(20, function()
	return state:GetAttribute("Phase") == "Intermission"
end) ~= nil, "back to intermission after closing time")
expect(status(bob) == "Lobby" and rootOf(bob).Position.Z < -1000, "players still inside are sent back to the lot")
expect(dave:GetAttribute("WithFriends") == nil and erin:GetAttribute("WithFriends") == nil, "the friends bonus ends with the dream")
do
	local slip = slips.of(bob, mark)
	expect(slip ~= nil and (slip.outcome == "Active" or slip.outcome == "Lost") and slips.line(slip, "FOR YOUR TROUBLE").tokens == Config.REWARD.consolation, "players still inside at closing time get a receipt too, with the consolation on it")
	local davesSlip = slips.of(dave, mark)
	expect(davesSlip ~= nil and davesSlip.friends == true and slip ~= nil and slip.friends == false, "the receipt says who was shopping with a friend")
	expect(slips.of(erin, mark) == nil, "a player who already woke up is not handed a second receipt")
end

-- The global board has caught up with round 1.
local boardLabel = workspace.ParkingLot:FindFirstChild("TopShoppers"):FindFirstChild("Text", true)
expect(string.find(boardLabel.Text, "Alice", 1, true) ~= nil, "leaderboard lists players who escaped, shows: " .. boardLabel.Text)

-- Analytics still balances after shop purchases, codes and three dreams.
expect(tokenLedger(alice) == alice:GetAttribute("Tokens") and tokenLedger(bob) == bob:GetAttribute("Tokens"), "the economy log matches every balance at the end")
local ended, repeats = 0, 0
for _, e in Mock.analytics do
	if e.kind == "custom" and e.player == alice and string.sub(e.name, 1, 11) == "DreamEnded_" then
		ended += 1
	elseif e.kind == "onboarding" and e.player == alice then
		repeats += 1
	end
end
expect(ended == 3 and repeats == 4, "one dream-end event per dream and no repeated funnel steps: " .. ended .. ", " .. repeats)

-- Progress was written to the data store.
local saved = Mock.stores[Config.DATASTORE].data["u_" .. alice.UserId]
expect(saved ~= nil and saved.escapes == 1 and saved.owned.beam_ice == true and saved.codes.WELCOME == true and saved.memos[firstMemo] == true and saved.maps[firstPiece] == true, "progress is saved")

------------------------------ Round 4: Studio test tools, and a script error --
Config.FORCE_MODIFIER = ""
Config.FORCE_OBJECTIVES = {}
expect(state:GetAttribute("Studio") == true and ui("Test").Visible == true, "the test panel shows when running in Studio")
Mock.studio = false
local testTokens = alice:GetAttribute("Tokens")
send(alice, "Debug", "tokens")
send(alice, "Debug", "skip")
Mock.advance(1)
expect(alice:GetAttribute("Tokens") == testTokens and state:GetAttribute("Phase") == "Intermission", "outside Studio the server ignores the test tools")
Mock.studio = true
click("Test/tokens")
expect(alice:GetAttribute("Tokens") >= testTokens + 500, "in Studio the panel's token button pays out")
click("Test/puzzles")
click("Test/modifier")
click("Test/deeper")
expect(#Config.FORCE_OBJECTIVES == 3 and Config.FORCE_OBJECTIVES[1] == "groceries" and Config.FORCE_MODIFIER == Config.Modifiers[1].id, "the panel pins the next dream's puzzles and modifier")
local pinnedDepth = state:GetAttribute("Depth")
click("Test/skip")
expect(waitFor(3, function()
	return state:GetAttribute("Phase") == "Dream"
end) ~= nil, "the panel opens the doors at once")
Mock.advance(1.5)
expect(state:GetAttribute("Depth") == pinnedDepth and state:GetAttribute("Obj1") == "groceries" and state:GetAttribute("Obj3") == "fuses", "the dream that starts is the one that was set up")
click("Test/stamp")
expect(state:GetAttribute("Stamp1") == true and state:GetAttribute("Stamp2") ~= true, "the stamp button stamps one puzzle at a time")
click("Test/stamp")
click("Test/stamp")
expect(state:GetAttribute("ExitOpen") == true, "three presses open the exit")
click("Test/caught")
expect(status(alice) == "Lost", "the caught button sends the tester to Lost & Found")

-- A script error in the middle of a dream: the dream is closed down and the mall carries on.
mark = #Mock.sent
local keepMannequins = Config.MANNEQUIN
Config.MANNEQUIN = nil
expect(waitFor(5, function()
	return state:GetAttribute("Phase") ~= "Dream"
end) ~= nil, "a script error ends the dream instead of freezing it")
Config.MANNEQUIN = keepMannequins
expect(type(state:GetAttribute("LastError")) == "string" and toasted("The dream fell apart", mark), "the error is recorded and players are told")
expect(waitFor(20, function()
	return state:GetAttribute("Phase") == "Intermission"
end) ~= nil and #named("NightManager") == 0 and status(alice) == "Lobby", "everything is cleared away and players are back in the lot")
Config.FORCE_MODIFIER = ""
Config.FORCE_OBJECTIVES = { "arcade", "groceries", "security" }
click("Test/skip")
expect(waitFor(40, function()
	return state:GetAttribute("Phase") == "Dream"
end) ~= nil, "and the next dream starts normally")

------------------------------ Round 5: the arcade ----------------------------
Mock.advance(1.5)
Config.MANAGER.catchRadius = -1 -- keep the Night Manager's hands off Alice while she plays
local games, dispenserPart = named("ArcadeGame"), named("TokenDispenser")[1]
expect(#games == 3 and dispenserPart ~= nil and state:GetAttribute("Obj3") == "arcade" and status(alice) == "Active", "the arcade puzzle is laid out: three cabinets and a token dispenser")
local function standAt(part)
	local front = part.Position + part.CFrame.LookVector * 4
	alice.Character:PivotTo(CFrame.new(front.X, 3, front.Z))
end
local function hits(count)
	for _ = 1, count do
		Mock.advance(0.1)
		send(alice, "ArcadeHit", true)
	end
end
local lobbySpot = Vector3.new(Config.LOBBY_CENTER.X, 0, Config.LOBBY_CENTER.Z)
local toDispenser = state:GetAttribute("Guide3")
expect(typeof(toDispenser) == "Vector3" and (toDispenser - dispenserPart.Position).Magnitude < 6 and state:GetAttribute("ArcadeNeedsToken") == true, "with no tokens out, the guide points at the dispenser")
mark = #Mock.sent
use(alice, games[1])
expect(toasted("INSERT TOKEN", mark) and ui("Arcade").Visible == false, "no token, no game")
use(alice, dispenserPart)
use(alice, dispenserPart)
use(alice, dispenserPart)
expect(alice:GetAttribute("ArcadeTokens") == 2 and toasted("only carry", mark), "the dispenser hands out tokens, two at most")
Mock.advance(0.3)
local toCabinet = state:GetAttribute("Guide3")
expect(typeof(toCabinet) == "Vector3" and (toCabinet - games[1].Position).Magnitude < 1 and state:GetAttribute("ArcadeNeedsToken") == false, "once somebody holds a token, the guide points at a cabinet")
use(alice, games[1])
standAt(games[1])
Mock.advance(0.05)
expect(alice:GetAttribute("ArcadeTokens") == 1 and ui("Arcade").Visible == true and string.find(ui("Arcade/Title").Text, "HIGH SCORE   0 / 3", 1, true) ~= nil, "a token starts a game and the mini-game opens: " .. ui("Arcade/Title").Text)
Mock.advance(0.3)
expect(string.find(ui("Side/Card/StampText3").Text, "Tokens: 1", 1, true) ~= nil, "the card shows arcade tokens: " .. ui("Side/Card/StampText3").Text)

-- One press through the real HUD: wait for the marker to be inside the zone, then press.
local zoneFrame, markerFrame = ui("Arcade/Bar/Zone"), ui("Arcade/Bar/Marker")
local lined = false
for _ = 1, 120 do
	Mock.advance(0.05)
	if math.abs(markerFrame.Position.X.Scale - (zoneFrame.Position.X.Scale + Config.ARCADE.games[1].zone / 2)) < 0.06 then
		lined = true
		break
	end
end
expect(lined, "the marker sweeps through the zone")
click("Arcade/Hit")
expect(string.find(ui("Arcade/Title").Text, "1 / 3", 1, true) ~= nil, "a press inside the zone counts: " .. ui("Arcade/Title").Text)
net.OnServerEvent:Fire(alice, "ArcadeHit", true)
net.OnServerEvent:Fire(alice, "ArcadeHit", true)
Mock.advance(0.02)
expect(string.find(ui("Arcade/Title").Text, "2 / 3", 1, true) ~= nil and state:GetAttribute("Arcade") == 0, "of two presses sent at once only the first counts: " .. ui("Arcade/Title").Text)
Mock.advance(0.3)
mark = #Mock.sent
send(alice, "ArcadeHit", false)
expect(ui("Arcade").Visible == false and toasted("GAME OVER", mark) and state:GetAttribute("Arcade") == 0, "a miss ends the game and takes the token")

-- From across the mall a hit does not count.
use(alice, games[1])
place(alice, lobbySpot)
hits(3)
expect(state:GetAttribute("Arcade") == 0 and alice:GetAttribute("ArcadeTokens") == 0, "hits sent from far away are ignored")
standAt(games[1])
mark = #Mock.sent
hits(3)
expect(state:GetAttribute("Arcade") == 1 and toasted("high score", mark) and ui("Arcade").Visible == false and promptOf(games[1]).Enabled == false, "three hits in a row beat the cabinet: won " .. tostring(state:GetAttribute("Arcade")) .. ", panel " .. tostring(ui("Arcade").Visible) .. ", title " .. ui("Arcade/Title").Text .. ", status " .. status(alice) .. ", tokens " .. tostring(alice:GetAttribute("ArcadeTokens")))

-- A game left alone is lost.
use(alice, dispenserPart)
use(alice, games[2])
standAt(games[2])
Config.ARCADE.seconds = 1
mark = #Mock.sent
Mock.advance(1.6)
Config.ARCADE.seconds = 20
expect(ui("Arcade").Visible == false and toasted("GAME OVER", mark) and state:GetAttribute("Arcade") == 1, "a game left alone runs out")
-- Cabinet 2 is a claw machine: the same bar, a smaller target marked PRIZE, two grabs to win.
use(alice, dispenserPart)
use(alice, games[2])
standAt(games[2])
Mock.advance(0.05)
expect(string.find(ui("Arcade/Title").Text, "CLAW MACHINE   0 / 2", 1, true) ~= nil and zoneFrame.Text == "PRIZE" and ui("Arcade/Bar").Visible == true and ui("Arcade/Lamp").Visible == false, "cabinet 2 is the claw machine: " .. ui("Arcade/Title").Text)
expect(math.abs(zoneFrame.Size.X.Scale - Config.ARCADE.games[2].zone) < 0.001, "its target is the claw machine's size")
local grabbed = false
for _ = 1, 120 do
	Mock.advance(0.04)
	if math.abs(markerFrame.Position.X.Scale - (zoneFrame.Position.X.Scale + Config.ARCADE.games[2].zone / 2)) < 0.04 then
		grabbed = true
		break
	end
end
expect(grabbed, "the claw passes over the prize")
click("Arcade/Hit")
expect(string.find(ui("Arcade/Title").Text, "1 / 2", 1, true) ~= nil, "dropping the claw over the prize counts: " .. ui("Arcade/Title").Text)
hits(1)
expect(state:GetAttribute("Arcade") == 2 and ui("Arcade").Visible == false, "two grabs beat the claw machine")

-- Cabinet 3 is a reaction game: wait for green. Pressing early loses.
local lamp = ui("Arcade/Lamp")
use(alice, dispenserPart)
use(alice, dispenserPart)
use(alice, games[3])
standAt(games[3])
Mock.advance(0.05)
expect(string.find(ui("Arcade/Title").Text, "QUICK DRAW   0 / 3", 1, true) ~= nil and lamp.Visible == true and lamp.Text == "WAIT" and ui("Arcade/Bar").Visible == false, "cabinet 3 is the reaction game: " .. ui("Arcade/Title").Text)
mark = #Mock.sent
click("Arcade/Hit")
expect(ui("Arcade").Visible == false and toasted("GAME OVER", mark) and state:GetAttribute("Arcade") == 2, "pressing before the lamp turns green loses")
use(alice, games[3])
standAt(games[3])
for round = 1, 3 do
	local green = false
	for _ = 1, 160 do
		Mock.advance(0.05)
		if lamp.Text == "NOW!" then
			green = true
			break
		end
	end
	expect(green, "the lamp turns green (press " .. round .. ")")
	click("Arcade/Hit")
end
expect(state:GetAttribute("Arcade") == 3 and state:GetAttribute("Stamp3") == true, "beating all three cabinets earns the stamp")

-- Flash flood (Chloe's): puddles in the corridors slow whoever stands in them; stores stay dry.
expect(#named("Puddle") == 0 and state:GetAttribute("Flood") ~= true, "no flood yet")
Config.FLOOD.seconds = 5
mark = #Mock.sent
click("Test/flood")
Mock.advance(0.5)
local puddleParts = named("Puddle")
expect(#puddleParts == Config.FLOOD.puddles and #named("Rain") == 1 and state:GetAttribute("Flood") == true and toasted("roof is leaking", mark), "a flood puts puddles in the corridors and rain in the atrium: " .. #puddleParts)
local atriumCentre = cellCenter("4,4")
expect((puddleParts[1].Position - Vector3.new(atriumCentre.X, puddleParts[1].Position.Y, atriumCentre.Z)).Magnitude < 1, "one puddle is always in the atrium")
local aliceHumanoid = alice.Character:FindFirstChildOfClass("Humanoid")
place(alice, Vector3.new(puddleParts[2].Position.X, 0, puddleParts[2].Position.Z))
Mock.advance(0.6)
expect(alice:GetAttribute("Wet") == true and math.abs(aliceHumanoid.WalkSpeed - Config.WALK_SPEED * Config.FLOOD.slow) < 0.01, "standing in a puddle slows the player: " .. tostring(aliceHumanoid.WalkSpeed))
expect(string.find(ui("Side/Card/Bonus").Text, "Wet floor", 1, true) ~= nil, "and the card says why")
standAt(games[1])
Mock.advance(0.6)
expect(alice:GetAttribute("Wet") == false and aliceHumanoid.WalkSpeed == Config.WALK_SPEED, "a store floor is dry")
place(alice, Vector3.new(puddleParts[2].Position.X, 0, puddleParts[2].Position.Z))
Mock.advance(0.6)
expect(alice:GetAttribute("Wet") == true, "back in the puddle, slow again")
Mock.advance(4)
expect(#named("Puddle") == 0 and #named("Rain") == 0 and state:GetAttribute("Flood") == false and alice:GetAttribute("Wet") == false and aliceHumanoid.WalkSpeed == Config.WALK_SPEED, "the flood ends, the puddles go and nobody is left slowed")
Config.FLOOD.seconds = 45

-- Sprinting: hold the run key to go faster while stamina lasts.
local sprint = Config.SPRINT
standAt(games[1])
Mock.advance(0.5)
expect(aliceHumanoid.WalkSpeed == Config.WALK_SPEED and alice:GetAttribute("Running") ~= true, "walking speed to begin with")
send(alice, "Sprint", true)
Mock.advance(0.5)
expect(aliceHumanoid.WalkSpeed == sprint.speed and alice:GetAttribute("Running") == true and alice:GetAttribute("Stamina") < 100, "holding the run key runs and uses stamina: " .. tostring(alice:GetAttribute("Stamina")))
expect(ui("Power/StaminaBack/StaminaFill").Size.X.Scale < 1, "the stamina bar goes down")
Mock.advance(sprint.seconds)
expect(alice:GetAttribute("Stamina") == 0 and aliceHumanoid.WalkSpeed == Config.WALK_SPEED and alice:GetAttribute("Running") == false, "out of stamina, back to a walk")
Mock.advance(sprint.rest + 0.8)
expect(aliceHumanoid.WalkSpeed == Config.WALK_SPEED and alice:GetAttribute("Stamina") > 0, "winded: the key is still held but the bar has to come back first")
Mock.advance(sprint.recover * sprint.again)
expect(aliceHumanoid.WalkSpeed == sprint.speed, "running again once enough stamina is back")
send(alice, "Sprint", false)
Mock.advance(0.4)
expect(aliceHumanoid.WalkSpeed == Config.WALK_SPEED, "letting go walks")
Mock.advance(sprint.recover + sprint.rest)
expect(alice:GetAttribute("Stamina") == 100, "the bar refills while walking")
click("Power/RunButton")
Mock.advance(0.5)
expect(alice:GetAttribute("Running") == true, "the RUN button toggles running for touch screens")
click("Power/RunButton")
Mock.advance(0.5)
expect(alice:GetAttribute("Running") == false and aliceHumanoid.WalkSpeed == Config.WALK_SPEED, "and toggles it off")
-- In a puddle running is slowed like walking; with coffee running costs nothing.
Mock.advance(sprint.recover)
local coffeeMachine = nil
for _, machinePart in named("VendingMachine") do
	if machinePart:GetAttribute("Item") == "coffee" then
		coffeeMachine = machinePart
	end
end
Config.COFFEE_SECONDS = 3
use(alice, coffeeMachine)
standAt(games[1])
send(alice, "Sprint", true)
Mock.advance(1.5)
expect(aliceHumanoid.WalkSpeed == Config.COFFEE_SPEED and alice:GetAttribute("Stamina") == 100, "with coffee, running costs no stamina: " .. tostring(alice:GetAttribute("Stamina")))
send(alice, "Sprint", false)
Mock.advance(2)
Config.COFFEE_SECONDS = 25
expect(aliceHumanoid.WalkSpeed == Config.WALK_SPEED, "back to a walk after the coffee")
Config.MANAGER.catchRadius = 4.5

-- Game pass, last of all because owning one cannot be undone: it switches on
-- for the buyer only and doubles what play pays.
do
	local market = game:GetService("MarketplaceService")
	Config.Passes.VIP.id = 9201
	local before = alice:GetAttribute("Tokens")
	send(alice, "Debug", "tokens")
	expect(alice:GetAttribute("Tokens") == before + 500, "without the pass a 500 token reward pays 500")
	local Data = require(evermall.Data)
	expect(Data.quote(alice, 500) == 500 and Data.quote(alice, 500, true) == 500 * Config.REWARD.vipMultiplier, "the receipt's member price is the pass's multiplier on the same reward")
	expect(alice:GetAttribute("VIP") ~= true, "nobody owns the pass before buying it")
	market.PromptGamePassPurchaseFinished:Fire(alice, 9201, false)
	Mock.advance(0.25)
	expect(alice:GetAttribute("VIP") ~= true, "a cancelled pass prompt grants nothing")
	market.PromptGamePassPurchaseFinished:Fire(alice, 4242, true)
	Mock.advance(0.25)
	expect(alice:GetAttribute("VIP") ~= true and alice:GetAttribute("LightSleeper") ~= true, "a purchase of some other pass grants nothing")
	market.PromptGamePassPurchaseFinished:Fire(alice, 9201, true)
	Mock.advance(0.25)
	expect(alice:GetAttribute("VIP") == true and bob:GetAttribute("VIP") ~= true, "a bought pass switches on for the buyer only")
	before = alice:GetAttribute("Tokens")
	send(alice, "Debug", "tokens")
	expect(alice:GetAttribute("Tokens") == before + 500 * Config.REWARD.vipMultiplier, "with the pass the same reward is doubled")
	click("Side/Wallet/ShopButton")
	expect(ui("Shop/Items/Lifetime Member/Action").Text == "OWNED", "the shop shows the pass as owned")
	local promptsBefore = #Mock.prompts
	send(alice, "Pass", "VIP")
	expect(#Mock.prompts == promptsBefore, "an owned pass is not offered again")
	Config.Passes.VIP.id = 0
end

-- The Rewards Club and the Welcome Pack.
do
	local Data = require(evermall.Data)
	local market = game:GetService("MarketplaceService")
	local Granted = Enum.ProductPurchaseDecision.PurchaseGranted
	local season = Config.SEASON
	-- Everything in this block happens out in the lot, so first get everyone there
	-- with time to spare: end whatever dream is running and make the wait a long one.
	Config.INTERMISSION = 120
	if state:GetAttribute("Phase") ~= "Dream" then
		send(bob, "Debug", "skip")
		waitFor(100, function()
			return state:GetAttribute("Phase") == "Dream"
		end)
		Mock.advance(0.3)
	end
	send(bob, "Debug", "close")
	waitFor(400, function()
		return status(alice) == "Lobby" and status(erin) == "Lobby" and state:GetAttribute("Phase") == "Intermission"
	end)
	Mock.advance(Config.RECEIPT.delay + 0.5)
	if ui("Receipt").Visible then
		click("Receipt/Keep")
	end
	expect(status(alice) == "Lobby" and status(erin) == "Lobby" and state:GetAttribute("Phase") == "Intermission", "everyone is out in the lot with two minutes on the clock: " .. status(alice) .. " and " .. status(erin))
	season.enabled = true
	local function has(p, id)
		return string.find(p:GetAttribute("Owned"), '"' .. id .. '":true', 1, true) ~= nil
	end
	local tokens, revives, scares = alice:GetAttribute("Tokens"), alice:GetAttribute("Revives"), alice:GetAttribute("Scares")
	local told = Data.seasonPoints(alice, season.perTier - 10)
	expect(#told == 0 and alice:GetAttribute("SeasonTier") == 0 and alice:GetAttribute("SeasonInto") == season.perTier - 10 and alice:GetAttribute("Tokens") == tokens, "Club Points short of a tier pay nothing yet")
	told = Data.seasonPoints(alice, 20)
	expect(#told == 1 and alice:GetAttribute("SeasonTier") == 1 and alice:GetAttribute("SeasonInto") == 10 and alice:GetAttribute("Tokens") == tokens + season.tokensFree, "reaching tier 1 pays the free row at once: " .. tostring(told[1]))
	told = Data.seasonPoints(alice, 4 * season.perTier)
	expect(#told == 4 and alice:GetAttribute("SeasonTier") == 5 and alice:GetAttribute("Tokens") == tokens + 5 * season.tokensFree and alice:GetAttribute("Revives") == revives + 1, "several tiers at once pay each one, and tier 5 adds a Wake-Up Token: " .. tostring(told[4]))
	if not ui("Shop").Visible then
		click("Side/Wallet/ShopButton")
	end
	Mock.advance(0.2)
	expect(ui("Shop").Visible == true and ui("Shop/Items/Rewards Club tier 5 of 30/Detail").Text == "10 of 100 Club Points to tier 6", "the shop shows where the player stands: " .. ui("Shop/Items/Rewards Club tier 5 of 30/Detail").Text)
	expect(ui("Shop/Items/Next free reward/Detail").Text == "Tier 6: 40 Mall Tokens" and ui("Shop/Items/Next Gold reward/Detail").Text == "Tier 6: 100 Mall Tokens" and ui("Shop/Items/Next Gold reward/Action").Text == "GOLD ROW", "and what the next tier pays on each row")
	expect(ui("Shop/Items/Gold Card/Action").Text == "SOON" and ui("Shop/Items/Welcome Pack/Action").Text == "SOON" and ui("Shop/Items/Wake Everyone/Action").Text == "SOON", "products without an ID show as coming soon")
	expect(ui("Shop/Items/Club Teal/Action").Text == "CLUB" and ui("Shop/Items/Welcome/Action").Text == "PACK", "club and pack cosmetics say where they come from")
	send(alice, "Buy", "beam_club")
	expect(not has(alice, "beam_club"), "a club reward cannot be bought with tokens")
	-- The Gold Card: pays the Gold row for tiers already passed, then tier by tier.
	Config.Products.GoldCard.id = 9301
	Config.Products.StarterPack.id = 9303
	tokens, scares = alice:GetAttribute("Tokens"), alice:GetAttribute("Scares")
	local prompts = #Mock.prompts
	send(alice, "Product", "GoldCard")
	expect(#Mock.prompts == prompts + 1, "the Gold Card opens Roblox's purchase prompt")
	expect(market.ProcessReceipt({ PlayerId = alice.UserId, ProductId = 9301, PurchaseId = "g-1" }) == Granted and alice:GetAttribute("SeasonGold") == true, "buying it opens the Gold row")
	expect(alice:GetAttribute("Tokens") == tokens + 5 * season.tokensGold and alice:GetAttribute("Scares") == scares + 2, "and pays the five tiers already passed, tier 5's jump scares included")
	Mock.advance(0.2)
	expect(ui("Shop/Items/Gold Card/Action").Text == "OWNED" and ui("Shop/Items/Next Gold reward/Action").Text == "YOURS", "the shop shows the card as owned")
	prompts = #Mock.prompts
	send(alice, "Product", "GoldCard")
	expect(#Mock.prompts == prompts, "it is not offered twice in one season")
	tokens = alice:GetAttribute("Tokens")
	told = Data.seasonPoints(alice, 5 * season.perTier)
	expect(#told == 10 and alice:GetAttribute("SeasonTier") == 10 and alice:GetAttribute("Tokens") == tokens + 5 * (season.tokensFree + season.tokensGold) and has(alice, "title_club") and has(alice, "beam_champagne"), "with the card every tier pays both rows, and tier 10's title and beam arrive")
	expect(bob:GetAttribute("SeasonTier") == 0 and not has(bob, "title_club"), "nobody else is paid")
	told = Data.seasonPoints(alice, 100 * season.perTier)
	expect(alice:GetAttribute("SeasonTier") == season.tiers and alice:GetAttribute("SeasonInto") == 0 and has(alice, "trail_season1") and has(alice, "title_opening") and #told == 40, "the season tops out at the last tier with everything paid once: " .. #told)
	tokens = alice:GetAttribute("Tokens")
	expect(#Data.seasonPoints(alice, 500) == 0 and alice:GetAttribute("Tokens") == tokens, "and pays nothing past the end")
	Mock.advance(0.2)
	expect(ui("Shop/Items/Rewards Club tier 30 of 30/Action").Text == "COMPLETE", "the shop says the season is complete")
	-- A new season starts everyone again and keeps what was earned.
	season.id = 2
	Data.sync(alice)
	expect(alice:GetAttribute("SeasonTier") == 0 and alice:GetAttribute("SeasonGold") == false and has(alice, "title_opening"), "a new season starts at tier 0 without the Gold Card, and last season's rewards stay")
	season.id = 1
	Data.sync(alice)
	-- The Welcome Pack: once per player.
	tokens, revives, scares = alice:GetAttribute("Tokens"), alice:GetAttribute("Revives"), alice:GetAttribute("Scares")
	Mock.advance(0.2)
	expect(ui("Shop/Items/Welcome Pack/Action").Text == "BUY", "the Welcome Pack is on sale once it has an ID")
	expect(market.ProcessReceipt({ PlayerId = alice.UserId, ProductId = 9303, PurchaseId = "s-1" }) == Granted, "the Welcome Pack is granted")
	local pack = Config.Products.StarterPack
	expect(alice:GetAttribute("Tokens") == tokens + pack.tokens and alice:GetAttribute("Revives") == revives + pack.revives and alice:GetAttribute("Scares") == scares + pack.scares and has(alice, "beam_welcome") and alice:GetAttribute("Starter") == true, "it pays its tokens, Wake-Ups, scares and beam")
	prompts = #Mock.prompts
	send(alice, "Product", "StarterPack")
	Mock.advance(0.2)
	expect(#Mock.prompts == prompts and ui("Shop/Items/Welcome Pack") == nil, "and is not offered to that player again")
	-- Collections: each new entry pays once, the last one pays the set's reward.
	Config.COLLECTIONS_ENABLED = true
	local catalogue = Config.Collections[1]
	tokens = alice:GetAttribute("Tokens")
	local line = Data.collect(alice, "lost", catalogue.entries[1])
	expect(line ~= nil and string.find(line, "(1 of 5)", 1, true) ~= nil and alice:GetAttribute("Tokens") == tokens + catalogue.each, "a new catalogue entry pays its tokens and says how far along the set is: " .. tostring(line))
	expect(Data.collect(alice, "lost", catalogue.entries[1]) == nil and Data.collect(alice, "lost", "A Thing That Does Not Exist") == nil and alice:GetAttribute("Tokens") == tokens + catalogue.each, "the same entry twice, or one that is not in the set, pays nothing")
	Mock.advance(0.2)
	expect(ui("Shop/Items/Lost Property Catalogue/Action").Text == "1 / 5" and string.find(ui("Shop/Items/Lost Property Catalogue/Detail").Text, "Still missing: " .. catalogue.entries[2], 1, true) ~= nil, "the shop shows the count and what is missing: " .. ui("Shop/Items/Lost Property Catalogue/Detail").Text)
	for i = 2, #catalogue.entries do
		line = Data.collect(alice, "lost", catalogue.entries[i])
	end
	expect(string.find(tostring(line), "complete", 1, true) ~= nil and has(alice, "title_clerk") and alice:GetAttribute("Tokens") == tokens + #catalogue.entries * catalogue.each + catalogue.tokens, "the last entry pays the set's reward and its title: " .. tostring(line))
	Mock.advance(0.2)
	expect(ui("Shop/Items/Lost Property Catalogue/Action").Text == "COMPLETE" and ui("Shop/Items/Every Floor/Action").Text == "0 / 6", "the shop marks the finished set, and the others stand where they are")
	send(alice, "Buy", "trail_elevator")
	expect(not has(alice, "trail_elevator"), "a collection reward cannot be bought with tokens")
	-- The weekly rotation: one special featured, one cosmetic on sale that week only.
	Config.WEEKLY.enabled = true
	local thisWeek = Config.weekly()
	expect(table.find(Config.WEEKLY.specials, thisWeek.special) ~= nil and thisWeek.slot >= 1 and thisWeek.slot <= Config.WEEKLY.weeks and thisWeek.daysLeft >= 1 and thisWeek.daysLeft <= 7, "this week has a featured special, a slot in the rotation and a number of days left")
	Config.WEEKLY.shift = 1
	local nextWeek = Config.weekly()
	expect(nextWeek.week == thisWeek.week + 1 and nextWeek.special ~= thisWeek.special and nextWeek.slot ~= thisWeek.slot, "next week features a different special and a different cosmetic")
	Config.WEEKLY.shift = 0
	local onSale, notOnSale
	for _, list in { Config.Beams, Config.Titles, Config.Trails } do
		for _, entry in list do
			if entry.week == thisWeek.slot then
				onSale = entry
			elseif entry.week ~= nil then
				notOnSale = entry
			end
		end
	end
	expect(onSale ~= nil and notOnSale ~= nil and Config.onSale(onSale) and not Config.onSale(notOnSale), "exactly the cosmetics for this week's slot are on sale")
	Data.sync(alice)
	Mock.advance(0.2)
	expect(ui("Shop/Items/" .. onSale.name .. "/Action").Text == "BUY" and string.find(ui("Shop/Items/" .. onSale.name .. "/Detail").Text, "This week only", 1, true) ~= nil and ui("Shop/Items/" .. notOnSale.name) == nil, "the shop lists this week's cosmetic with its deadline and not the other weeks': " .. ui("Shop/Items/" .. onSale.name .. "/Detail").Text)
	local featuredName = ""
	for _, m in Config.Modifiers do
		if m.id == thisWeek.special then
			featuredName = m.name
		end
	end
	expect(ui("Shop/Items/Featured: " .. featuredName .. "/Action").Text == "FEATURED", "and names the featured special")
	expect(Data.buyCosmetic(alice, notOnSale.id) == "That one is not on sale this week." and not has(alice, notOnSale.id), "another week's cosmetic cannot be bought")
	tokens = alice:GetAttribute("Tokens")
	expect(Data.buyCosmetic(alice, onSale.id) == "Purchased." and has(alice, onSale.id) and alice:GetAttribute("Tokens") == tokens - onSale.cost, "this week's can, at its price")
	Config.WEEKLY.shift = 1
	Data.sync(alice)
	Mock.advance(0.2)
	expect(ui("Shop/Items/" .. onSale.name .. "/Action") ~= nil and has(alice, onSale.id), "once bought it stays in the shop's list to equip after its week has gone")
	Config.WEEKLY.shift = 0
	-- The night shift: Erin signs up to work the last dream as Assistant Night Manager.
	if erin:GetAttribute("Tokens") < Config.NIGHTSHIFT.cost then
		Data.reward(erin, 500)
	end
	expect(status(erin) == "Lobby", "Erin is out in the lot to sign up: " .. status(erin))
	mark = #Mock.sent
	send(erin, "NightShift")
	expect(erin:GetAttribute("NightShift") == true and toasted("Signed up", mark), "signing up for the night shift is confirmed, and nothing is charged yet")
	-- The last dream of this playthrough is pinned to level B5, the last floor.
	Config.FORCE_DEPTH = Config.DEPTH.max
	-- Jobs for the last dream, set up directly: the shop side is tested after closing time,
	-- when the lot is known to stay open long enough.
	for _, hire in { { alice, "job_runner" }, { bob, "job_electrician" }, { dave, "job_medic" } } do
		send(hire[1], "Debug", "tokens")
		expect(Data.buyCosmetic(hire[1], hire[2]) == "Purchased." and Data.equip(hire[1], hire[2]) == true, hire[1].Name .. " is hired")
	end
	expect(alice:GetAttribute("Job") == "job_runner" and bob:GetAttribute("Job") == "job_electrician" and dave:GetAttribute("Job") == "job_medic", "Alice is the Runner, Bob the Electrician and Dave the Medic")
	expect(Data.equip(erin, "job_lookout") == false and erin:GetAttribute("Job") == "job_shopper", "a job that has not been bought cannot be taken")
	click("Side/Wallet/ShopButton")
	expect(ui("Shop").Visible == false, "the shop is closed again")
	-- On the receipt: Club Points, and the pack offered to someone who has not bought it.
	expect(status(alice) ~= "Active", "Alice is out in the lot for the receipt checks: " .. status(alice))
	local keepDelay = Config.RECEIPT.delay
	Config.RECEIPT.delay = 0.2
	net:FireClient(alice, "Receipt", { level = "LEVEL B1", outcome = "Escaped", total = 105, member = 210, starter = true, friends = false, club = { earned = 55, tier = 3, into = 20, per = 100, tiers = 30 }, lines = { { label = "WOKE UP", count = 1, tokens = 60 } } })
	Mock.advance(0.5)
	expect(ui("Receipt").Visible == true and ui("Receipt/Club").Text == "CLUB POINTS +55 - TIER 3 (20/100)", "the receipt shows Club Points and the tier: " .. ui("Receipt/Club").Text)
	expect(ui("Receipt/Join").Text == "GET THE WELCOME PACK" and string.find(ui("Receipt/Member").Text, "500 TOKENS", 1, true) ~= nil, "and offers the Welcome Pack before membership: " .. ui("Receipt/Member").Text)
	expect(ui("Receipt/Keep").Position.Y.Offset + ui("Receipt/Keep").Size.Y.Offset <= ui("Receipt").Size.Y.Offset and ui("Receipt").Size.Y.Offset <= 460, "still cut to fit")
	prompts = #Mock.prompts
	Config.Products.StarterPack.id = 9304 -- as it looks to a player who has not bought it
	bob:SetAttribute("Starter", false)
	click("Receipt/Join")
	expect(ui("Receipt").Visible == false, "pressing the offer puts the receipt away")
	Config.Products.StarterPack.id = 9303
	Config.RECEIPT.delay = keepDelay
end

-- Calling out where the Night Manager can hear: he comes to look. Last of all,
-- in a dream of its own, because it sends him across the mall.
do
	Mock.advance(0.3)
	send(bob, "Debug", "skip") -- open the doors on the last dream
	waitFor(200, function()
		return status(alice) == "Active" and #named("NightManager") >= 1
	end)
	expect(status(alice) == "Active" and #named("NightManager") >= 1, "one more dream begins: " .. status(alice))
	local manager = named("NightManager")[1]
	local hearing = Config.CALL.hearing
	-- Kept hidden throughout, a step at a time, so he comes for the noise and not for the sight of her.
	local function pass(seconds)
		for _ = 1, math.ceil(seconds / 0.1) do
			alice:SetAttribute("Hidden", true)
			Mock.advance(0.1)
		end
	end
	alice:SetAttribute("Hidden", true)
	-- Stand her at the vending machine furthest from him: he is known to be able to walk to those.
	local spot = Vector3.zero
	local function gap()
		local at = manager:GetPivot().Position
		return (Vector3.new(at.X, 0, at.Z) - Vector3.new(spot.X, 0, spot.Z)).Magnitude
	end
	local furthest = -1
	for _, machine in named("VendingMachine") do
		local here = spot
		spot = machine.Position
		if gap() > furthest then
			furthest = gap()
		else
			spot = here
		end
	end
	place(alice, spot)
	local startGap = gap()
	Config.CALL.hearing = 0
	send(alice, "Call")
	pass(Config.CALL.cooldown + 0.5)
	startGap = gap()
	Config.CALL.hearing = startGap - 20 -- well short: the model trails his real position by a step
	send(alice, "Call")
	pass(Config.CALL.cooldown + 0.5)
	local unheard = gap()
	-- His keys play faster while he is hurrying somewhere, which is how the test knows he heard.
	local ring = manager:FindFirstChild("Keys") and manager.Keys:FindFirstChild("KeysJingle")
	expect(ring ~= nil and ring.PlaybackSpeed ~= Config.SOUND.keysChaseSpeed, "called from out of earshot, he carries on with his round")
	Config.CALL.hearing = unheard + 1
	send(alice, "Call")
	pass(0.5)
	expect(ring ~= nil and ring.PlaybackSpeed == Config.SOUND.keysChaseSpeed, "called from within earshot, he sets off at once")
	local closest = unheard
	waitFor(400, function()
		alice:SetAttribute("Hidden", true)
		closest = math.min(closest, gap())
		return closest <= 16
	end)
	expect(unheard > 30 and closest <= 16, string.format("a Night Manager within earshot walks to where the call came from: from %.0f studs to %.0f", unheard, closest))
	Config.CALL.hearing = hearing
end

-- Wake Everyone, and a real receipt with Club Points on it, in the same last dream.
do
	local market = game:GetService("MarketplaceService")
	local Granted = Enum.ProductPurchaseDecision.PurchaseGranted
	local function hide()
		alice:SetAttribute("Hidden", true)
		bob:SetAttribute("Hidden", true)
	end
	hide()
	expect(status(alice) == "Active" and (status(bob) == "Active" or status(bob) == "Lost"), "both are in the last dream: " .. status(alice) .. " and " .. status(bob))
	expect(state:GetAttribute("Depth") == 5 and #named("NightManager") == 2, "it is on level B5, where two Night Managers are always on the floor: " .. #named("NightManager"))
	-- The night shift. Erin got it: she is in costume, was charged, and helps a shopper to Lost & Found.
	local erinRoot = rootOf(erin)
	expect(status(erin) == "Manager" and erin:GetAttribute("NightShift") == false and erin.Character:FindFirstChild("NightShiftSuit") ~= nil and erinRoot:FindFirstChild("NightShiftGlow") ~= nil and erinRoot:FindFirstChild("NightShiftKeys") ~= nil, "Erin is working the dream as Assistant Night Manager, in costume: " .. status(erin))
	expect(erin.Character:FindFirstChildOfClass("Humanoid").WalkSpeed == Config.NIGHTSHIFT.speed, "past the head start she moves at the assistant's speed: " .. tostring(erin.Character:FindFirstChildOfClass("Humanoid").WalkSpeed))
	do
		local victim = if status(dave) == "Active" then dave else alice
		victim:SetAttribute("Hidden", true)
		local wages = erin:GetAttribute("Tokens")
		erin.Character:PivotTo(CFrame.new(rootOf(victim).Position + Vector3.new(3, 0, 0)))
		Mock.advance(0.3)
		expect(status(victim) == "Active", "a shopper hiding is not caught by walking past")
		mark = #Mock.sent
		victim:SetAttribute("Hidden", false)
		erin.Character:PivotTo(CFrame.new(rootOf(victim).Position + Vector3.new(3, 0, 0)))
		Mock.advance(0.3)
		local Data = require(evermall.Data)
		expect(status(victim) == "Lost" and toasted(victim.DisplayName .. " was helped to Lost & Found", mark), "walking into a shopper helps them to Lost & Found: " .. victim.Name .. " is " .. status(victim))
		expect(erin:GetAttribute("Tokens") == wages + Data.quote(erin, Config.NIGHTSHIFT.catchTokens), "and pays the assistant for it")
		erin.Character:PivotTo(CFrame.new(rootOf(erin).Position + Vector3.new(0, 0, 60)))
		send(erin, "Flash")
		expect(erin:GetAttribute("FlashOn") ~= true, "the assistant has no flashlight")
		if victim == alice then
			-- Alice is needed on her feet for what follows.
			send(alice, "Revive")
			Mock.advance(0.3)
		end
	end
	hide()
	expect(status(alice) == "Active", "Alice is on her feet for the rest: " .. status(alice))
	-- The server ignores requests that arrive within an eighth of a second of the last one.
	local function pause()
		Mock.advance(0.2)
		hide()
	end
	-- Jobs inside the dream. Alice is the Runner, Bob the Electrician.
	send(alice, "Equip", "job_shopper")
	pause()
	expect(alice:GetAttribute("Job") == "job_runner", "a job cannot be changed inside a dream")
	if status(bob) == "Active" then
		for _, p in { alice, bob } do
			p:SetAttribute("Battery", 100)
			p:SetAttribute("FlashOn", true)
		end
		for _ = 1, 30 do
			pause()
		end
		local used = { alice = 100 - alice:GetAttribute("Battery"), bob = 100 - bob:GetAttribute("Battery") }
		expect(used.alice > 1 and math.abs(used.bob / used.alice - Config.JOB.battery) < 0.02, string.format("the Electrician's battery drains at 70%% of the usual rate: %.2f against %.2f", used.bob, used.alice))
		alice:SetAttribute("FlashOn", false)
		bob:SetAttribute("FlashOn", false)
	end
	send(alice, "Sprint", true)
	for _ = 1, math.ceil(Config.SPRINT.seconds / 0.2) + 1 do
		pause()
	end
	expect(alice:GetAttribute("Stamina") > 20 and alice:GetAttribute("Running") == true, "the Runner is still running when a Shopper's bar would be empty: " .. tostring(alice:GetAttribute("Stamina")))
	send(alice, "Sprint", false)
	pause()
	if status(bob) == "Active" then
		send(bob, "Debug", "caught")
	end
	pause()
	expect(status(bob) == "Lost", "Bob is held at Lost & Found")
	mark = #Mock.sent
	send(alice, "WakeAll")
	expect(status(bob) == "Lost" and toasted("Coming soon", mark), "with no ID yet Wake Everyone says it is coming soon")
	Config.Products.WakeEveryone.id = 9302
	local prompts = #Mock.prompts
	pause()
	send(alice, "WakeAll")
	expect(#Mock.prompts == prompts + 1 and status(bob) == "Lost", "without a charge it opens the purchase prompt")
	mark = #Mock.sent
	expect(market.ProcessReceipt({ PlayerId = alice.UserId, ProductId = 9302, PurchaseId = "w-1" }) == Granted, "Wake Everyone is granted")
	Mock.advance(0.2)
	hide()
	-- Dave and Erin are still on the server and may be held too, so the count is not checked.
	expect(status(bob) == "Active" and alice:GetAttribute("WakeAll") == 0 and toasted("woke everyone up: ", mark), "bought while someone is held, it is used at once and everyone is told")
	mark = #Mock.sent
	expect(market.ProcessReceipt({ PlayerId = alice.UserId, ProductId = 9302, PurchaseId = "w-2" }) == Granted, "a second one is granted")
	Mock.advance(0.2)
	hide()
	expect(alice:GetAttribute("WakeAll") == 1 and toasted("in your pocket", mark), "bought with nobody held, it is kept")
	mark = #Mock.sent
	send(alice, "WakeAll")
	expect(alice:GetAttribute("WakeAll") == 1 and toasted("Nobody in your dream", mark), "and is not wasted when nobody is held")
	send(bob, "Debug", "caught")
	pause()
	expect(status(bob) == "Lost", "Bob is caught again")
	prompts = #Mock.prompts
	send(alice, "WakeAll")
	expect(status(bob) == "Active" and alice:GetAttribute("WakeAll") == 0 and #Mock.prompts == prompts, "a kept charge wakes the team without another purchase")
	-- The Medic's fee: Dave claims Bob at the desk.
	send(bob, "Debug", "caught")
	pause()
	if status(dave) ~= "Active" then
		send(alice, "WakeAll") -- nothing left in the pocket: Dave is fetched the ordinary way below if this does nothing
		pause()
	end
	expect(status(bob) == "Lost", "Bob is held once more")
	local medicReady = status(dave) == "Active"
	if medicReady then
		dave:SetAttribute("Hidden", true)
		use(dave, promptOf(named("ClaimDesk")[1]))
		pause()
		expect(status(bob) == "Active", "the Medic claims him")
	end
	-- Closing time: real receipts, with Club Points and the Welcome Pack offer.
	Config.SEASON.id = 3 -- a fresh season, so Alice has tiers left to climb
	local tier = bob:GetAttribute("SeasonTier")
	pause()
	mark = #Mock.sent
	-- Alice fills the card and walks out, which is what fills in her collections.
	for _ = 1, 3 do
		send(alice, "Debug", "stamp")
		pause()
	end
	expect(string.match(alice:GetAttribute("Collected"), "floors=([^;]+)") == nil, "no floor is in her collection before she wakes up")
	place(alice, cellCenter("4,7"))
	named("ExitLight")[1].Touched:Fire(rootOf(alice))
	expect(status(alice) == "Escaped", "Alice wakes up from the last dream")
	-- The ending: she woke up from the last floor.
	expect(alice:GetAttribute("Endings") == 1 and string.find(alice:GetAttribute("Owned"), '"title_lastfloor":true', 1, true) ~= nil and bob:GetAttribute("Endings") == 0, "waking up from level B5 is the ending: she has the title, and nobody still inside does")
	expect(toasted("went all the way down", mark) and sawMessage("Fade", mark), "everyone is told, and she gets the ending's last line")
	do
		local last = nil
		for i = mark + 1, #Mock.sent do
			if Mock.sent[i].to == alice and Mock.sent[i].args[1] == "Fade" then
				last = Mock.sent[i].args[2]
			end
		end
		expect(last == Config.ENDING.line, "the fade reads: " .. tostring(last))
		local slip = slips.of(alice, mark)
		expect(slip ~= nil and slips.line(slip, "THE LAST FLOOR").count == 1 and slips.line(slip, "THE LAST FLOOR").tokens >= Config.ENDING.tokens and slip.level == "LEVEL B5", "her receipt has the last floor on it")
		expect(string.find(alice:GetAttribute("Collected"), "LEVEL B5", 1, true) ~= nil, "and level B5 is in her Every Floor collection")
		local Data = require(evermall.Data)
		Data.save(alice)
		local board = Data.topDepths()
		expect(string.find(board, "B5  x1", 1, true) ~= nil, "after a save this week's board lists her at B5: " .. board)
	end
	Config.FORCE_DEPTH = -1
	expect(string.match(alice:GetAttribute("Collected"), "floors=([^;]+)") ~= nil and toasted("Every Floor: ", mark), "waking up fills in that floor and she is told: " .. tostring(alice:GetAttribute("Collected")))
	for _ = 1, math.ceil((Config.RECEIPT.delay + 0.5) / 0.2) do
		pause()
	end
	expect(ui("Receipt").Visible == true and string.find(ui("Receipt/Club").Text, "CLUB POINTS +", 1, true) ~= nil, "her real receipt is on screen with its Club Points: " .. ui("Receipt/Club").Text)
	click("Receipt/Keep")
	Config.INTERMISSION = 120 -- the lot stays open afterwards for the shop checks below
	send(bob, "Debug", "close")
	waitFor(400, function()
		hide()
		return slips.of(bob, mark) ~= nil and slips.of(alice, mark) ~= nil
	end)
	local bobs, alices = slips.of(bob, mark), slips.of(alice, mark)
	expect(bobs ~= nil and alices ~= nil, "closing time hands out the last receipts")
	if bobs and alices then
		expect(type(alices.club) == "table" and alices.club.earned >= Config.SEASON.points["LOYALTY STAMP"] and alices.club.tier == alice:GetAttribute("SeasonTier") and alices.club.per == Config.SEASON.perTier, "the receipt carries the Club Points the dream earned: " .. tostring(alices.club and alices.club.earned))
		expect(alices.starter == false and bobs.starter == true, "the Welcome Pack is offered to the player who has not bought it")
		local daves = slips.of(dave, mark)
		expect(not medicReady or (daves ~= nil and slips.line(daves, "RESCUE FEE").count == 1 and slips.line(daves, "RESCUE FEE").tokens >= Config.JOB.medicFee), "the Medic's receipt has the rescue fee on it")
		expect(medicReady, "Dave was free to do the rescue (otherwise the fee was not tested)")
		expect(slips.line(alices, "RESCUE FEE").count == 0, "and nobody else's does")
		local erins = slips.of(erin, mark)
		expect(erins ~= nil and erins.outcome == "Manager" and slips.line(erins, "SHOPPER HELPED").count >= 1, "the assistant's receipt lists the shoppers she helped")
		expect(tier == 0 and bob:GetAttribute("SeasonInto") == bobs.club.earned, "Bob's points are the ones his receipt shows: " .. tostring(bob:GetAttribute("SeasonInto")))
	end
	-- Back in the lot: the real receipt, then jobs in the shop.
	waitFor(100, function()
		return status(alice) == "Lobby"
	end)
	expect(status(alice) == "Lobby", "everyone is back in the lot: " .. status(alice))
	expect(status(erin) == "Lobby" and erin.Character:FindFirstChild("NightShiftSuit") == nil and rootOf(erin):FindFirstChild("NightShiftGlow") == nil and rootOf(erin).Position.Z < -1000, "the assistant is back in the lot and out of costume")
	expect(state:GetAttribute("Depth") == 0, "after the last floor the next dream is back on the ground floor: " .. tostring(state:GetAttribute("Depth")))
	if not ui("Shop").Visible then
		click("Side/Wallet/ShopButton")
	end
	Mock.advance(0.2)
	expect(ui("Shop/Items/Runner/Action").Text == "ON THE JOB" and ui("Shop/Items/Shopper/Action").Text == "TAKE JOB" and ui("Shop/Items/Lookout/Action").Text == "BUY  400", "the shop shows the job in use, the ones owned and the ones for sale")
	expect(string.find(ui("Shop/Items/Lookout/Detail").Text, "40% further", 1, true) ~= nil, "each job's row says what it does")
	local wallet = alice:GetAttribute("Tokens")
	click("Shop/Items/Lookout/Action")
	Mock.advance(0.2)
	expect(alice:GetAttribute("Tokens") == wallet - 400 and ui("Shop/Items/Lookout/Action").Text == "TAKE JOB" and alice:GetAttribute("Job") == "job_runner", "buying a job spends the tokens and does not switch to it")
	click("Shop/Items/Lookout/Action")
	Mock.advance(0.2)
	expect(alice:GetAttribute("Job") == "job_lookout" and ui("Shop/Items/Lookout/Action").Text == "ON THE JOB" and ui("Shop/Items/Runner/Action").Text == "TAKE JOB", "taking a job in the lot switches to it")
end

-- Payday in the lot, then staff training in one more dream.
do
	local Data = require(evermall.Data)
	local packets = Config.PAYDAY.packets
	local profile = Data.get(alice)
	local function near(a, b)
		return type(a) == "number" and math.abs(a - b) < 15
	end
	-- The lot opens again once the results have been shown.
	waitFor(60, function()
		return state:GetAttribute("Phase") == "Intermission"
	end)
	Config.PAYDAY.enabled = true
	Mock.advance(3)
	local first = packets[1]
	expect(alice:GetAttribute("PayClaimed") == 0 and near(alice:GetAttribute("PayAt"), workspace:GetServerTimeNow() + first.minutes * 60), "payday: the clock starts and the first packet is due in " .. first.minutes .. " minutes: " .. tostring(alice:GetAttribute("PayAt")))
	expect(string.match(ui("Top/Tonight").Text, "^PAY IN %d:%d%d$") ~= nil, "in the lot the HUD counts down to it: '" .. ui("Top/Tonight").Text .. "'")
	click("Side/Wallet/ShopButton")
	Mock.advance(0.2)
	if not ui("Shop").Visible then
		click("Side/Wallet/ShopButton")
		Mock.advance(0.2)
	end
	local payRow = ui("Shop/Items/Pay packet 1 of " .. #packets .. "/Detail")
	expect(payRow ~= nil and string.find(payRow.Text, string.format("At %d minutes today: %d Mall Tokens", first.minutes, first.tokens), 1, true) ~= nil, "the shop names the next pay packet")
	-- Almost five minutes on the clock: the packet lands by itself.
	profile.paySeconds = first.minutes * 60 - 3
	local wallet = alice:GetAttribute("Tokens")
	mark = #Mock.sent
	Mock.advance(8)
	expect(alice:GetAttribute("Tokens") == wallet + Data.quote(alice, first.tokens) and alice:GetAttribute("PayClaimed") == 1, "the first pay packet pays itself once its minutes are up: " .. tostring(alice:GetAttribute("Tokens") - wallet))
	expect(toasted(string.format("Payday: %d minutes on the clock today", first.minutes), mark) and toasted(string.format("Next pay packet at %d minutes", packets[2].minutes), mark), "and says so, with when the next one is")
	expect(near(alice:GetAttribute("PayAt"), workspace:GetServerTimeNow() + (packets[2].minutes - first.minutes) * 60), "the countdown moves on to the second packet")
	wallet = alice:GetAttribute("Tokens")
	Mock.advance(6)
	expect(alice:GetAttribute("Tokens") == wallet, "a packet is paid once")
	-- The last one of the day comes with a Wake-Up Token, and then the clock is quiet.
	local last = packets[#packets]
	profile.payClaimed = #packets - 1
	profile.paySeconds = last.minutes * 60 - 1
	local revives = alice:GetAttribute("Revives")
	mark = #Mock.sent
	Mock.advance(5)
	expect(alice:GetAttribute("Tokens") == wallet + Data.quote(alice, last.tokens) and alice:GetAttribute("Revives") == revives + last.revives and last.revives > 0, "the last pay packet of the day adds a Wake-Up Token")
	expect(alice:GetAttribute("PayClaimed") == #packets and alice:GetAttribute("PayAt") == 0 and toasted("That is all of today's pay", mark), "after it there is nothing left to count down to")
	Mock.advance(0.5)
	expect(string.find(ui("Top/Tonight").Text, "PAY IN", 1, true) == nil and ui("Shop/Items/Pay packets/Action").Text == "PAID", "the HUD and the shop both say the day's pay is collected")
	-- A new day starts the clock again.
	profile.payDay -= 1
	Mock.advance(3)
	expect(alice:GetAttribute("PayClaimed") == 0 and profile.paySeconds < 5 and near(alice:GetAttribute("PayAt"), workspace:GetServerTimeNow() + first.minutes * 60), "the next day the pay packets start over")
	Config.PAYDAY.enabled = false

	-- Staff training.
	Config.TRAINING.enabled = true
	local steps = Config.TRAINING.steps
	send(alice, "Flash")
	expect(alice:GetAttribute("Training") == "", "training: nothing counts out in the lot")
	if alice:GetAttribute("FlashOn") == true then
		send(alice, "Flash")
	end
	click("Side/Wallet/ShopButton")
	Mock.advance(0.2)
	if not ui("Shop").Visible then
		click("Side/Wallet/ShopButton")
		Mock.advance(0.2)
	end
	expect(ui("Shop/Items/" .. steps[1].text .. "/Action").Text == "TO DO" and ui("Shop/Items/Passed Orientation/Action").Text == "TRAINING", "the shop lists the steps to do and the title they earn")
	click("Side/Wallet/ShopButton") -- shut: the pinned training line hides behind an open shop
	expect(ui("Shop").Visible == false, "the shop closes again")
	send(bob, "Debug", "skip")
	waitFor(60, function()
		return state:GetAttribute("Phase") == "Dream" and status(alice) == "Active"
	end)
	Mock.advance(1.5)
	expect(status(alice) == "Active", "one more dream for the training: " .. tostring(status(alice)))
	local function chip()
		Mock.advance(0.3)
		return if ui("Toasts/Training").Visible then ui("Toasts/Training/Step").Text else ""
	end
	expect(chip() == string.format("TRAINING 1/%d  ·  %s (%s)  ·  +%d", #steps, steps[1].text, tostring(steps[1].key), steps[1].tokens), "inside the mall the first step is pinned above the messages: '" .. chip() .. "'")
	click("Side/Wallet/ShopButton")
	expect(ui("Shop").Visible and chip() == "", "with the shop open the pinned line gets out of its way")
	click("Side/Wallet/ShopButton")
	alice:SetAttribute("Hidden", true)
	alice:SetAttribute("Hidden", false) -- a hidden shopper cannot use the flashlight
	wallet = alice:GetAttribute("Tokens")
	mark = #Mock.sent
	send(alice, "Flash")
	expect(alice:GetAttribute("Training") == "light" and alice:GetAttribute("Tokens") == wallet + Data.quote(alice, steps[1].tokens) and toasted("Staff training: flashlight, done", mark), "switching the flashlight on is the first step, and it pays: " .. tostring(alice:GetAttribute("Training")))
	send(alice, "Flash")
	send(alice, "Flash")
	expect(alice:GetAttribute("Tokens") == wallet + Data.quote(alice, steps[1].tokens), "a step pays once")
	expect(string.find(chip(), "TRAINING 2/" .. #steps .. "  ·  " .. steps[2].text, 1, true) ~= nil, "the pinned line moves on to the next step: '" .. chip() .. "'")
	send(alice, "Sprint", true)
	Mock.advance(0.6)
	send(alice, "Sprint", false)
	expect(alice:GetAttribute("Training") == "light,run", "running is the second: " .. tostring(alice:GetAttribute("Training")))
	local curtain = named("BoothCurtain")[1]
	use(alice, curtain)
	expect(alice:GetAttribute("Training") == "light,run,hide" and alice:GetAttribute("Hidden") == true, "hiding in a photo booth is the third: " .. tostring(alice:GetAttribute("Training")))
	Mock.advance(0.3)
	use(alice, curtain)
	alice:SetAttribute("Hidden", true) -- out of the booth, and left alone for the rest
	for _ = 1, 3 do
		send(alice, "Debug", "stamp")
		alice:SetAttribute("Hidden", true)
	end
	expect(alice:GetAttribute("Training") == "light,run,hide,stamp", "a loyalty stamp is the fourth: " .. tostring(alice:GetAttribute("Training")))
	expect(string.find(alice:GetAttribute("Owned"), '"title_trained":true', 1, true) == nil, "no title before the last step")
	-- Scratch cards, straight at the data first: every prize, with a known draw.
	do
		local prizes = Config.SCRATCH.prizes
		local total = 0
		for _, prize in prizes do
			total += prize.odds
		end
		expect(total == 1000, "scratch card odds add up to 1000: " .. total)
		local function pocket()
			return { tokens = alice:GetAttribute("Tokens"), revives = alice:GetAttribute("Revives"), scares = alice:GetAttribute("Scares") }
		end
		local before = pocket()
		local text, rank = Data.scratch(alice, { 0 })
		expect(text == prizes[1].text and rank == 1 and string.find(alice:GetAttribute("Owned"), '"trail_lucky":true', 1, true) ~= nil and alice:GetAttribute("Tokens") == before.tokens, "the rarest card is the trail, and no tokens with it: " .. tostring(text))
		text = Data.scratch(alice, { 0 })
		expect(text == prizes[1].tokens .. " MALL TOKENS" and alice:GetAttribute("Tokens") == before.tokens + prizes[1].tokens, "someone who has the trail gets its token value instead: " .. tostring(text))
		local at = prizes[1].odds
		for i = 2, #prizes do
			local prize = prizes[i]
			before = pocket()
			text, rank = Data.scratch(alice, { (at + 0.5) / 1000 })
			local now = pocket()
			expect(text == prize.text and rank == i and now.tokens == before.tokens + prize.tokens and now.revives == before.revives + prize.revives and now.scares == before.scares + prize.scares, "a draw just past " .. at .. " in 1000 is " .. prize.text .. ", paid exactly as printed: " .. tostring(text))
			at += prize.odds
		end
		before = pocket()
		text, rank = Data.scratch(alice, { 0.999, (prizes[1].odds + prizes[2].odds + 0.5) / 1000 })
		expect(text == prizes[3].text and rank == 3 and pocket().revives == before.revives + prizes[3].revives, "with two draws the better prize is the one kept: " .. tostring(text))
	end
	Config.SCRATCH.enabled = true
	do
		local prizes = Config.SCRATCH.prizes
		click("Side/Wallet/ShopButton")
		if not ui("Shop").Visible then
			click("Side/Wallet/ShopButton")
		end
		local rare, common = ui("Shop/Items/" .. prizes[2].text .. "/Detail"), ui("Shop/Items/" .. prizes[#prizes].text .. "/Detail")
		expect(rare ~= nil and common ~= nil and rare.Text == "1.5% of cards" and common.Text == "60% of cards", "the shop lists every prize with its odds")
		click("Side/Wallet/ShopButton")
		alice:SetAttribute("Hidden", true)
	end
	Config.SCRATCH.force = (Config.SCRATCH.prizes[1].odds + 0.5) / 1000 -- the second prize on the list
	local jackpot = Config.SCRATCH.prizes[2]
	wallet = alice:GetAttribute("Tokens")
	mark = #Mock.sent
	place(alice, cellCenter("4,7"))
	named("ExitLight")[1].Touched:Fire(rootOf(alice))
	expect(status(alice) == "Escaped" and alice:GetAttribute("Training") == "light,run,hide,stamp,escape", "waking up is the last: " .. tostring(alice:GetAttribute("Training")))
	expect(string.find(alice:GetAttribute("Owned"), '"title_trained":true', 1, true) ~= nil and toasted("Staff training complete", mark), "finishing training earns the title")
	local slip = slips.of(alice, mark)
	expect(slip ~= nil and slips.line(slip, "STAFF TRAINING").count == #steps + 1 and slips.line(slip, "STAFF TRAINING").tokens >= Config.TRAINING.bonus + 100, "the receipt lists the training pay, bonus included")
	expect(chip() == "", "and the pinned line is gone")
	-- The scratch card on that receipt.
	expect(slip ~= nil and slip.card == jackpot.text, "a wake-up receipt has a scratch card stapled on: " .. tostring(slip and slip.card))
	local paid = 0
	if slip then
		for _, line in slip.lines do
			paid += line.tokens
		end
	end
	local woke = if slip then slips.line(slip, "WOKE UP").tokens else 0
	expect(slip ~= nil and slip.total == paid and woke > 0 and alice:GetAttribute("Tokens") >= wallet + woke + jackpot.tokens, "its prize is already in the pocket, and is not one of the receipt's lines: " .. tostring(alice:GetAttribute("Tokens") - wallet))
	expect(not toasted("scratched a card", mark), "nobody is told before the winner has looked")
	Mock.advance(Config.RECEIPT.delay + 0.5)
	expect(ui("Receipt").Visible and ui("Receipt/Card").Visible and ui("Receipt/Card").Text == "SCRATCH CARD: TAP TO SCRATCH" and ui("Receipt/Foot").Visible == false, "the receipt shows the card, unscratched: " .. tostring(ui("Receipt/Card").Text))
	mark = #Mock.sent
	wallet = alice:GetAttribute("Tokens")
	click("Receipt/Card")
	expect(ui("Receipt/Card").Text == "YOU WON " .. jackpot.text and toasted("Alice scratched a card: " .. jackpot.text, mark), "scratching shows the prize, and a big one is announced: " .. tostring(ui("Receipt/Card").Text))
	mark = #Mock.sent
	click("Receipt/Card")
	expect(not toasted("scratched a card", mark) and alice:GetAttribute("Tokens") == wallet, "scratching again does nothing")
	-- A card nobody scratched is shown when the receipt is put away; a plain receipt has none.
	net:FireClient(alice, "Receipt", { level = "GROUND FLOOR", outcome = "Escaped", lines = {}, total = 0, card = "20 MALL TOKENS" })
	Mock.advance(Config.RECEIPT.delay + 0.5)
	local shownBefore = 0
	for _, t in ui("Toasts"):GetDescendants() do
		if t:IsA("TextLabel") and string.find(t.Text, "Your scratch card: 20 MALL TOKENS", 1, true) then
			shownBefore += 1
		end
	end
	click("Receipt/Keep")
	local shown = 0
	for _, t in ui("Toasts"):GetDescendants() do
		if t:IsA("TextLabel") and string.find(t.Text, "Your scratch card: 20 MALL TOKENS", 1, true) then
			shown += 1
		end
	end
	expect(shownBefore == 0 and shown == 1 and ui("Receipt").Visible == false, "putting the receipt away unscratched still says what the card was")
	net:FireClient(alice, "Receipt", { level = "GROUND FLOOR", outcome = "Active", lines = {}, total = 0 })
	Mock.advance(Config.RECEIPT.delay + 0.5)
	expect(ui("Receipt/Card").Visible == false and ui("Receipt/Foot").Visible == true, "a receipt without a card keeps its foot line")
	Config.SCRATCH.force = -1

	-- Holding the elevator. Alice woke up, so the next dream is on level B1; nobody wakes from that one.
	send(bob, "Debug", "close")
	waitFor(60, function()
		return state:GetAttribute("Phase") == "Intermission"
	end)
	expect(state:GetAttribute("Depth") == 1 and state:GetAttribute("HoldDepth") == 0, "one level down, and nothing to hold after a dream somebody woke from: " .. tostring(state:GetAttribute("Depth")))
	mark = #Mock.sent
	send(alice, "HoldElevator")
	expect(toasted("The elevator is not waiting", mark) and alice:GetAttribute("Tokens") == wallet, "with no offer standing, asking costs nothing")
	send(bob, "Debug", "skip")
	waitFor(60, function()
		return state:GetAttribute("Phase") == "Dream" and status(alice) == "Active"
	end)
	Mock.advance(1.5)
	mark = #Mock.sent
	send(bob, "Debug", "close")
	waitFor(60, function()
		for _, p in { alice, bob } do
			p:SetAttribute("Hidden", true)
		end
		return state:GetAttribute("Phase") == "Intermission"
	end)
	local cost = Config.ELEVATOR.perLevel
	expect(state:GetAttribute("Depth") == 0 and state:GetAttribute("HoldDepth") == 1 and state:GetAttribute("HoldCost") == cost, "nobody woke up on level B1: back to the ground floor, with the elevator on offer: " .. tostring(state:GetAttribute("HoldDepth")))
	Mock.advance(0.5)
	expect(string.find(ui("Top/Tonight").Text, "SHOP: HOLD LEVEL B1", 1, true) ~= nil, "the HUD points at the shop: '" .. ui("Top/Tonight").Text .. "'")
	click("Side/Wallet/ShopButton")
	if not ui("Shop").Visible then
		click("Side/Wallet/ShopButton")
	end
	local hold = ui("Shop/Items/Hold the elevator/Action")
	expect(hold ~= nil and hold.Text == "HOLD  " .. cost and string.find(ui("Shop/Items/Hold the elevator/Detail").Text, "LEVEL B1", 1, true) ~= nil, "the shop offers it, with the level and the price")
	wallet = alice:GetAttribute("Tokens")
	local bobs = bob:GetAttribute("Tokens")
	mark = #Mock.sent
	click("Shop/Items/Hold the elevator/Action")
	Mock.advance(0.3)
	expect(alice:GetAttribute("Tokens") == wallet - cost and bob:GetAttribute("Tokens") == bobs and state:GetAttribute("Depth") == 1 and state:GetAttribute("HoldDepth") == 0, "one player pays and the next dream is back on level B1: " .. tostring(state:GetAttribute("Depth")))
	expect(toasted("Alice held the elevator. Next dream: LEVEL B1", mark) and ui("Shop/Items/Hold the elevator") == nil, "everyone is told, and the offer is gone from the shop")
	send(bob, "HoldElevator")
	expect(bob:GetAttribute("Tokens") == bobs and state:GetAttribute("Depth") == 1, "it cannot be bought twice")
	Config.CAMERAS.enabled = true -- the held dream is on level B1, the first with security cameras
	send(bob, "Debug", "skip")
	waitFor(60, function()
		return state:GetAttribute("Phase") == "Dream" and status(alice) == "Active"
	end)
	expect(state:GetAttribute("Depth") == 1 and state:GetAttribute("HoldDepth") == 0, "the dream that starts is on the level that was held")

	-- Security cameras.
	Mock.advance(1.5)
	local heads = named("SecurityCamera")
	expect(Config.cameraCount(0) == 0 and Config.cameraCount(1) == Config.CAMERAS.count and Config.cameraCount(3) == Config.CAMERAS.count + 2 * Config.CAMERAS.perLevel, "no cameras on the ground floor, more of them the further down")
	expect(#heads == Config.cameraCount(1) and #heads > 0, "level B1 has its security cameras: " .. #heads)
	local head = heads[1]
	local light = head:FindFirstChild("Sweep")
	-- Where a camera's light falls right now, `out` studs along it and `off` degrees to one side.
	local function inLight(out: number, off: number): Vector3
		local yaw = Config.cameraYaw(head:GetAttribute("Yaw"), head:GetAttribute("Phase"), workspace:GetServerTimeNow()) + math.rad(off)
		return Vector3.new(head.Position.X - math.sin(yaw) * out, 3, head.Position.Z - math.cos(yaw) * out)
	end
	local function stand(player, out: number, off: number, seconds: number)
		local t = 0
		while t < seconds do
			place(player, inLight(out, off))
			Mock.advance(0.1)
			t += 0.1
		end
	end
	for _, p in { bob, dave, erin } do
		p:SetAttribute("Hidden", true)
	end
	alice:SetAttribute("Hidden", false)
	mark = #Mock.sent
	stand(alice, 9, Config.CAMERAS.halfAngle + 12, Config.CAMERAS.spotSeconds + 1.5)
	expect(not toasted("A security camera picked you up", mark), "beside the light a shopper is not seen")
	stand(alice, Config.CAMERAS.range + 4, 0, Config.CAMERAS.spotSeconds + 1.5)
	expect(not toasted("A security camera picked you up", mark), "nor past the end of its reach")
	alice:SetAttribute("Hidden", true)
	stand(alice, 9, 0, Config.CAMERAS.spotSeconds + 1.5)
	expect(not toasted("A security camera picked you up", mark), "nor hidden, even in the middle of it")
	alice:SetAttribute("Hidden", false)
	stand(alice, 9, 0, Config.CAMERAS.spotSeconds * 0.5)
	expect(not toasted("A security camera picked you up", mark), "crossing the light quickly is safe")
	local fill = ui("Toasts/OnCamera/Fill")
	expect(ui("Toasts/OnCamera").Visible == true and fill ~= nil and fill.Size.X.Scale > 0.2 and fill.Size.X.Scale < 0.9, "in the light the HUD warns, with a bar filling as the camera makes up its mind: " .. tostring(fill and fill.Size.X.Scale))
	stand(alice, 9, Config.CAMERAS.halfAngle + 12, 0.6) -- step out: the count starts over
	expect(ui("Toasts/OnCamera").Visible == false, "out of the light the warning goes")
	stand(alice, 9, 0, Config.CAMERAS.spotSeconds * 0.5)
	expect(not toasted("A security camera picked you up", mark), "and stepping out starts the count again")
	-- His keys play faster while he is hurrying somewhere, which is how the test knows he was told.
	local warden = named("NightManager")[1]
	local ring = warden:FindFirstChild("Keys") and warden.Keys:FindFirstChild("KeysJingle")
	expect(ring ~= nil and ring.PlaybackSpeed ~= Config.SOUND.keysChaseSpeed, "until then the Night Manager is on his round")
	stand(alice, 9, 0, Config.CAMERAS.spotSeconds + 0.6)
	expect(toasted("A security camera picked you up", mark), "staying in the light gets a shopper reported")
	expect(head:GetAttribute("RestUntil") > workspace:GetServerTimeNow() + Config.CAMERAS.rest - 2, "the camera that reported goes dark for a while")
	alice:SetAttribute("Hidden", true)
	Mock.advance(1)
	expect(light ~= nil and light.Enabled == false, "and its light is off on the player's screen")
	expect(ring ~= nil and ring.PlaybackSpeed == Config.SOUND.keysChaseSpeed, "and the Night Manager sets off for the spot")
	mark = #Mock.sent
	alice:SetAttribute("Hidden", false)
	stand(alice, 9, 0, Config.CAMERAS.spotSeconds + 1)
	expect(not toasted("A security camera picked you up", mark), "a resting camera sees nobody")
	alice:SetAttribute("Hidden", true)
	local before = head.CFrame
	Mock.advance(2)
	expect(head.CFrame ~= before, "the head keeps swinging on the player's screen")
	expect(ui("Toasts/OnCamera").Visible == false, "hidden, or under a resting camera, there is no warning")

	-- An Electrician is harder for a camera to make out. The other camera has not reported anyone yet.
	head = heads[2]
	local sparks = Data.get(alice)
	local oldJob = sparks.job
	sparks.job = "job_electrician"
	Data.sync(alice)
	alice:SetAttribute("Hidden", false)
	mark = #Mock.sent
	stand(alice, 9, 0, Config.CAMERAS.spotSeconds + 0.4)
	expect(not toasted("A security camera picked you up", mark), "an Electrician can stand in the light for longer than anyone else")
	expect(fill ~= nil and fill.Size.X.Scale > 0.4 and fill.Size.X.Scale < 0.95, "and their warning bar fills more slowly: " .. tostring(fill and fill.Size.X.Scale))
	stand(alice, 9, 0, Config.CAMERAS.spotSeconds * (Config.JOB.cameraSlow - 1) + 0.4)
	expect(toasted("A security camera picked you up", mark), "but not for ever")
	alice:SetAttribute("Hidden", true)
	sparks.job = oldJob
	Data.sync(alice)

	-- The photo puzzle, in one more dream with it on the card.
	Config.CAMERAS.enabled = false
	Config.PHOTOS.enabled = true
	Config.FORCE_OBJECTIVES = { "photos", "fuses", "phones" }
	send(bob, "Debug", "close")
	waitFor(60, function()
		for _, p in { alice, bob } do
			p:SetAttribute("Hidden", true)
		end
		return state:GetAttribute("Phase") == "Intermission"
	end)
	send(bob, "Debug", "skip")
	waitFor(60, function()
		return state:GetAttribute("Phase") == "Dream" and status(alice) == "Active"
	end)
	Mock.advance(1.5)
	alice:SetAttribute("Hidden", true)
	local slot = 0
	for i = 1, 3 do
		if state:GetAttribute("Obj" .. i) == "photos" then
			slot = i
		end
	end
	local signs = named("PhotoSign")
	expect(slot > 0 and #signs == Config.PHOTOS.booths and state:GetAttribute("Photos") == 0, "the photo puzzle is on the card and its lit booths are in the mall: " .. #signs)
	Mock.advance(0.5)
	expect(slot > 0 and string.find(ui("Side/Card/StampText" .. slot).Text, "Photos: sit in every lit photo booth (0 of " .. Config.PHOTOS.booths .. ")", 1, true) ~= nil, "the card says what to do")
	expect(slot > 0 and typeof(state:GetAttribute("Guide" .. slot)) == "Vector3", "the guide points at a photo booth")
	-- Each sign's own curtain is the nearest one; a booth with no sign is an ordinary hiding place.
	local curtains = named("BoothCurtain")
	local function curtainOf(sign)
		local best, gap = nil, math.huge
		for _, curtain in curtains do
			local d = (curtain.Position - sign.Position).Magnitude
			if d < gap then
				best, gap = curtain, d
			end
		end
		return best
	end
	local lit = {}
	local photoCurtain = {}
	for i, sign in signs do
		lit[i] = curtainOf(sign)
		photoCurtain[lit[i]] = true
	end
	local plain = nil
	for _, curtain in curtains do
		if not photoCurtain[curtain] then
			plain = curtain
			break
		end
	end
	expect(#curtains >= Config.PHOTOS.booths + 1 and plain ~= nil, "the mall still has its ordinary photo booths too: " .. #curtains)
	local function sit(curtain)
		use(alice, curtain)
		Mock.advance(0.5)
		use(alice, curtain)
		alice:SetAttribute("Hidden", true)
		Mock.advance(0.2)
	end
	if plain then
		sit(plain)
	end
	expect(state:GetAttribute("Photos") == 0, "an ordinary booth takes no picture")
	-- The Night Manager stands still for the first seconds of a dream: wait until he is walking.
	for _ = 1, 90 do
		for _, p in { alice, bob } do
			p:SetAttribute("Hidden", true)
		end
		Mock.advance(0.1)
	end
	local warden = named("NightManager")[1]
	local ring = warden:FindFirstChild("Keys") and warden.Keys:FindFirstChild("KeysJingle")
	expect(ring ~= nil and ring.PlaybackSpeed ~= Config.SOUND.keysChaseSpeed, "the Night Manager is on his round")
	mark = #Mock.sent
	wallet = alice:GetAttribute("Tokens")
	use(alice, lit[1])
	local flash = signs[1]:FindFirstChild("Flash")
	expect(state:GetAttribute("Photos") == 1 and alice:GetAttribute("Hidden") == true and toasted("Alice had a photo taken (1 of " .. Config.PHOTOS.booths .. ")", mark), "sitting in a lit booth takes its picture, and hides the shopper as any booth does")
	expect(flash ~= nil and flash.Enabled == true and signs[1]:FindFirstChild("Glow").Enabled == false, "the flash goes off and that booth's sign goes dark")
	Mock.advance(0.6)
	expect(flash ~= nil and flash.Enabled == false and ring ~= nil and ring.PlaybackSpeed == Config.SOUND.keysChaseSpeed, "the flash is over in a moment, and the Night Manager is on his way to it")
	use(alice, lit[1])
	alice:SetAttribute("Hidden", true)
	sit(lit[1])
	expect(state:GetAttribute("Photos") == 1, "a booth takes one picture only")
	sit(lit[2])
	expect(state:GetAttribute("Photos") == 2 and state:GetAttribute("Stamp" .. slot) ~= true, "the second booth is the second picture")
	mark = #Mock.sent
	sit(lit[3])
	expect(state:GetAttribute("Photos") == 3 and state:GetAttribute("Stamp" .. slot) == true and toasted("Stamp: photos", mark), "the last booth stamps the card")
	expect(alice:GetAttribute("Tokens") > wallet and state:GetAttribute("Guide" .. slot) == nil, "the stamp pays, and the guide moves on")
	Mock.advance(0.5)
	expect(string.find(ui("Side/Card/StampText" .. slot).Text, "(3 of 3)", 1, true) ~= nil, "and the card shows all three taken")
	Config.FORCE_OBJECTIVES = {}

	-- The shop's tabs: every row is still built, and the tab in front decides which show.
	click("Side/Wallet/ShopButton")
	if not ui("Shop").Visible then
		click("Side/Wallet/ShopButton")
	end
	alice:SetAttribute("Hidden", true)
	local function shown(name)
		local item = ui("Shop/Items/" .. name)
		return item ~= nil and item.Visible == true
	end
	local earnRow, storeRow, shiftRow, looksRow = Config.SCRATCH.prizes[2].text, Config.Products.Tokens250.name, Config.Jobs[2].name, "Passed Orientation"
	expect(ui("Shop/TabEARN") ~= nil and ui("Shop/TabSTORE") ~= nil and ui("Shop/TabSHIFT") ~= nil and ui("Shop/TabLOOKS") ~= nil, "the shop has its four tabs")
	click("Shop/TabEARN")
	expect(shown(earnRow) and not shown(storeRow) and not shown(shiftRow) and not shown(looksRow), "EARN shows what playing pays, and nothing else")
	click("Shop/TabSTORE")
	expect(shown(storeRow) and not shown(earnRow) and not shown(shiftRow) and not shown(looksRow), "STORE shows what is for sale")
	click("Shop/TabSHIFT")
	expect(shown(shiftRow) and not shown(earnRow) and not shown(storeRow) and not shown(looksRow), "SHIFT shows the jobs")
	click("Shop/TabLOOKS")
	expect(shown(looksRow) and not shown(earnRow) and not shown(storeRow) and not shown(shiftRow), "LOOKS shows beams, titles and trails")
	-- The tab stays put when the shop is rebuilt or reopened.
	click("Side/Wallet/ShopButton")
	click("Side/Wallet/ShopButton")
	expect(ui("Shop").Visible and shown(looksRow) and not shown(earnRow), "the shop reopens on the tab it was left on")
	click("Shop/TabEARN")
	alice:SetAttribute("Hidden", true)
	click("Side/Wallet/ShopButton")

	-- The form: Lost & Found lets a shopper out by themselves, once a dream.
	Config.PAPERWORK.enabled = true
	local wait = Config.PAPERWORK.seconds
	local everyone = { alice, bob, dave, erin }
	-- Catch a shopper for certain: the first catch of a Light Sleeper only sends them to the atrium.
	local function catch(player)
		for _ = 1, 2 do
			if status(player) == "Active" then
				send(player, "Debug", "caught")
				Mock.advance(0.15)
			end
		end
	end
	local function pass(seconds)
		for _ = 1, math.ceil(seconds / 0.25) do
			for _, p in everyone do
				if status(p) == "Active" then
					p:SetAttribute("Hidden", true)
				end
			end
			Mock.advance(0.25)
		end
	end
	for _, p in everyone do
		catch(p)
	end
	local lostNow = 0
	for _, p in everyone do
		if status(p) == "Lost" then
			lostNow += 1
		end
	end
	expect(status(alice) == "Lost" and lostNow == #everyone, "everybody is in Lost & Found: " .. lostNow)
	local due = alice:GetAttribute("ReleaseAt")
	expect(type(due) == "number" and math.abs(due - (workspace:GetServerTimeNow() + wait)) < 2, "a lost shopper's form is due in " .. wait .. " seconds: " .. tostring(due))
	Mock.advance(0.5)
	expect(ui("Lost").Visible and string.find(ui("Lost/LostText").Text, "Your form comes through in", 1, true) ~= nil, "the panel counts the wait down: " .. ui("Lost/LostText").Text)
	-- A Wake-Up Token is still the quick way out, and it does not use the form up.
	local hadRevives = bob:GetAttribute("Revives")
	expect(hadRevives >= 1, "Bob has a Wake-Up Token for this")
	send(bob, "Revive")
	pass(0.5)
	expect(status(bob) == "Active" and bob:GetAttribute("ReleaseAt") == 0 and bob:GetAttribute("Revives") == hadRevives - 1, "a Wake-Up Token skips the wait")
	catch(bob)
	expect(status(bob) == "Lost" and bob:GetAttribute("ReleaseAt") > 0, "caught again, Bob still has his form to come")
	-- With every shopper lost the dream used to end after a short grace; now it waits for the forms.
	pass(Config.EMPTY_GRACE + 6)
	expect(state:GetAttribute("Phase") == "Dream" and state:GetAttribute("GraceEndsAt") == 0, "the dream does not end while forms are being processed")
	mark = #Mock.sent
	pass(wait - Config.EMPTY_GRACE - 6 + 1.5)
	expect(status(alice) == "Active" and alice:GetAttribute("ReleaseAt") == 0 and toasted("Alice's form came through", mark), "when the wait is over the shopper walks out: " .. status(alice))
	expect(ui("Lost").Visible == false, "and the Lost & Found panel closes")
	-- The second time there is no form: the old rules apply.
	pass(Config.PAPERWORK.seconds) -- let the others' forms come through too
	for _, p in everyone do
		catch(p)
	end
	expect(status(alice) == "Lost" and alice:GetAttribute("ReleaseAt") == 0, "one form a dream: caught again, there is no second one")
	Mock.advance(0.5)
	expect(string.find(ui("Lost/LostText").Text, "A teammate can claim you", 1, true) ~= nil, "the panel is back to a teammate or a Wake-Up Token")
	local ended = waitFor(Config.PAPERWORK.seconds + Config.EMPTY_GRACE + 10, function()
		return state:GetAttribute("Phase") ~= "Dream"
	end)
	expect(ended ~= nil and toasted("Everyone is in Lost & Found", mark), "with everybody lost and no forms left, the dream ends as before")

	-- What's new: a notice for players who have been here before, once per notice.
	waitFor(60, function()
		return state:GetAttribute("Phase") == "Intermission" and status(alice) == "Lobby"
	end)
	if ui("Receipt").Visible then
		click("Receipt/Keep")
	end
	Mock.advance(0.5)
	expect(alice:GetAttribute("News") == Config.NEWS.id and ui("News").Visible == false, "a player who started after the notice was written is not shown it")
	Config.NEWS.id += 1
	Mock.advance(0.5)
	expect(ui("News").Visible == true and ui("News/Line1").Text == "·  " .. Config.NEWS.lines[1], "a newer notice is shown out in the lot")
	for _, line in Config.NEWS.lines do
		expect(#line <= 58, "a notice line fits on one row: " .. line)
	end
	click("Side/Wallet/ShopButton")
	expect(ui("Shop").Visible and ui("News").Visible == false, "it gets out of the way of the shop")
	click("Side/Wallet/ShopButton")
	expect(ui("News").Visible == true, "and comes back until it is put away")
	click("News/Ok")
	expect(ui("News").Visible == false and alice:GetAttribute("News") == Config.NEWS.id, "GOT IT puts it away for good")
	Mock.advance(1)
	expect(ui("News").Visible == false and bob:GetAttribute("News") == Config.NEWS.id - 1, "it stays away, and everyone else still has theirs to read")

	-- Employee of the Night: the shopper who did the most jobs themselves.
	Config.AWARD.enabled = true
	Config.PAPERWORK.enabled = false
	Config.FORCE_OBJECTIVES = { "timeclock", "fuses", "phones" }
	send(bob, "Debug", "skip")
	waitFor(60, function()
		return state:GetAttribute("Phase") == "Dream" and status(alice) == "Active" and status(bob) == "Active"
	end)
	Mock.advance(1.5)
	local function keepSafe(seconds)
		for _ = 1, math.ceil(seconds / 0.25) do
			for _, p in everyone do
				if status(p) == "Active" then
					p:SetAttribute("Hidden", true)
				end
			end
			Mock.advance(0.25)
		end
	end
	keepSafe(0.5)
	local clocks = named("TimeClock")
	expect(#clocks == 4, "the time clocks are in the mall: " .. #clocks)
	use(alice, clocks[1])
	keepSafe(0.3)
	use(alice, clocks[2])
	keepSafe(0.3)
	use(bob, clocks[3])
	keepSafe(0.3)
	expect(state:GetAttribute("Punches") == 3, "Alice punches two clocks and Bob one: " .. tostring(state:GetAttribute("Punches")))
	wallet = alice:GetAttribute("Tokens")
	local bobWallet = bob:GetAttribute("Tokens")
	local awardsBefore = alice:GetAttribute("Awards")
	mark = #Mock.sent
	send(bob, "Debug", "close")
	waitFor(60, function()
		for _, p in everyone do
			if status(p) == "Active" then
				p:SetAttribute("Hidden", true)
			end
		end
		return state:GetAttribute("Phase") ~= "Dream"
	end)
	expect(toasted("Employee of the Night: Alice, with 2 jobs done", mark), "the dream ends by naming whoever did the most themselves")
	expect(alice:GetAttribute("Tokens") >= wallet + Config.AWARD.tokens and alice:GetAttribute("Awards") == awardsBefore + 1, "she is paid for it and it is counted: " .. tostring(alice:GetAttribute("Awards")))
	expect(bob:GetAttribute("Awards") == 0, "nobody else is")
	-- The title comes with the fifth award.
	local need = 0
	for _, title in Config.Titles do
		if title.id == Config.AWARD.title then
			need = title.need
		end
	end
	local record = Data.get(alice)
	record.awards = need - 2
	expect(Data.award(alice) == nil and string.find(alice:GetAttribute("Owned"), '"title_ofyear":true', 1, true) == nil, "no title one award short")
	local earned = Data.award(alice)
	expect(need > 0 and type(earned) == "string" and string.find(alice:GetAttribute("Owned"), '"title_ofyear":true', 1, true) ~= nil and alice:GetAttribute("Awards") == need, "the title comes with award number " .. need)
	Config.FORCE_OBJECTIVES = {}

	-- One-tap feedback on the receipt.
	waitFor(60, function()
		return state:GetAttribute("Phase") == "Intermission" and status(alice) == "Lobby"
	end)
	net:FireClient(alice, "Receipt", { level = "GROUND FLOOR", outcome = "Lost", lines = {}, total = 0 })
	Mock.advance(Config.RECEIPT.delay + 0.5)
	local choices = Config.FEEDBACK.choices
	expect(ui("Receipt").Visible and ui("Receipt/Feedback").Visible and ui("Receipt/Feedback/" .. choices[2].id).Visible and ui("Receipt/Feedback/Thanks").Visible == false, "a receipt asks how the dream was, a button per answer")
	local events = #Mock.analytics
	click("Receipt/Feedback/" .. choices[2].id)
	Mock.advance(0.5)
	local line = Data.feedbackLine()
	expect(type(line) == "string" and string.find(line, choices[2].text .. " 1", 1, true) ~= nil and string.find(line, choices[1].text .. " 0", 1, true) ~= nil, "one tap is counted: " .. tostring(line))
	expect(ui("Receipt/Feedback/Thanks").Visible == true and ui("Receipt/Feedback/" .. choices[2].id).Visible == false, "and the buttons give way to a thank-you")
	local logged = false
	for i = events + 1, #Mock.analytics do
		local e = Mock.analytics[i]
		if e.name == "Feedback_" .. choices[2].id then
			logged = true
		end
	end
	expect(logged, "the answer goes to analytics as its own event")
	send(alice, "Feedback", choices[1].id)
	send(alice, "Feedback", "nonsense")
	send(bob, "Feedback", { 1, 2 })
	expect(Data.feedbackLine() == line, "one answer a dream each, and only the answers on the list")
	send(bob, "Feedback", choices[1].id)
	expect(string.find(Data.feedbackLine() or "", choices[1].text .. " 1", 1, true) ~= nil, "another shopper's answer is counted too")
	local kept = Mock.stores[Config.FEEDBACK.store]
	expect(kept ~= nil, "the count is kept in a store of its own")

	-- The daily deal: one thing marked down for each shopper, once a day.
	Config.DEAL.enabled = true
	local function has(p, id)
		return Data.get(p).owned[id] == true
	end
	local dealer = Data.get(alice)
	local today = Config.deal(dealer.owned, dealer.dealDay)
	expect(not today.sold and today.id ~= "" and not dealer.owned[today.id] and today.cost == Config.dealPrice(today.was) and today.cost < today.was and today.cost % 5 == 0 and today.left > 0 and today.left <= 86400, "today's deal is something Alice does not own, marked down: " .. today.id)
	local seenDeals, different = {}, 0
	for shift = 0, 13 do
		Config.DEAL.shift = shift
		local d = Config.deal(dealer.owned, dealer.dealDay)
		expect(d.day == today.day + shift and not dealer.owned[d.id], "day " .. shift .. " has a deal of its own")
		if not seenDeals[d.id] then
			seenDeals[d.id] = true
			different += 1
		end
	end
	Config.DEAL.shift = 0
	expect(different >= 5, "the deal moves round the shop from day to day: " .. different .. " different in two weeks")
	local dealEntry
	for _, list in { Config.Beams, Config.Titles, Config.Trails } do
		for _, entry in list do
			if entry.id == today.id then
				dealEntry = entry
			end
			expect(entry.cost <= 0 or (Config.dealPrice(entry.cost) < entry.cost and Config.dealPrice(entry.cost) >= entry.cost * 0.5), entry.id .. " would be cheaper on its day, and not by more than half")
		end
	end
	expect(dealEntry ~= nil and dealEntry.week == nil, "the deal is one of the things always in the shop")
	expect(Config.dealEnds(59) == "1 min" and Config.dealEnds(3600) == "1 h 00 min" and Config.dealEnds(86400) == "24 h 00 min" and Config.dealEnds(4000) == "1 h 07 min", "the time left reads in hours and minutes")
	Data.reward(alice, 3000)
	dealer.dealDay = -1 -- a save from before the deal existed
	Data.sync(alice)
	Mock.advance(0.3)
	expect(state:GetAttribute("Phase") ~= "Dream", "the deal is looked at out in the lot: " .. tostring(state:GetAttribute("Phase")))
	expect(ui("Side/Wallet/ShopButton/DealTag").Visible == true, "the shop button is tagged while today's deal is there to be had")
	if not ui("Shop").Visible then
		click("Side/Wallet/ShopButton")
	end
	local dealRow = "Shop/Items/Deal: " .. today.name
	expect(ui(dealRow) ~= nil and ui(dealRow .. "/Action").Text == string.format("BUY  %d", today.cost) and string.find(ui(dealRow .. "/Detail").Text, string.format("was %d", today.was), 1, true) ~= nil and ui(dealRow):GetAttribute("Tab") == "STORE", "the store tab opens with today's deal, its price and what it was")
	expect(string.find(ui("Shop/Items/" .. dealEntry.name .. "/Detail").Text, string.format("Today's deal  ·  %d Mall Tokens", today.cost), 1, true) ~= nil, "the same thing is marked down among the looks: " .. ui("Shop/Items/" .. dealEntry.name .. "/Detail").Text)
	local purse = alice:GetAttribute("Tokens")
	mark = #Mock.sent
	send(alice, "Deal", if today.id == "beam_ice" then "beam_mint" else "beam_ice")
	expect(alice:GetAttribute("Tokens") == purse and toasted("That deal has ended", mark), "a deal that is not today's is refused and nothing is charged")
	send(alice, "Deal", "nonsense")
	send(alice, "Deal", { today.id })
	expect(alice:GetAttribute("Tokens") == purse and not has(alice, today.id), "and so is rubbish")
	mark = #Mock.sent
	local spends = #Mock.analytics
	click(dealRow .. "/Action")
	Mock.advance(0.3)
	expect(has(alice, today.id) and alice:GetAttribute("Tokens") == purse - today.cost and alice:GetAttribute("DealDay") == today.day and toasted("Today's deal is yours: " .. today.name, mark), "the deal is bought at the marked-down price")
	expect(ui(dealRow) == nil and ui("Shop/Items/Deal: sold/Action").Text == "SOLD" and string.find(ui("Shop/Items/Deal: sold/Detail").Text, "The next one is put out in", 1, true) ~= nil, "the row gives way to a sold notice with the time until the next: " .. ui("Shop/Items/Deal: sold/Detail").Text)
	expect(ui("Side/Wallet/ShopButton/DealTag").Visible == false and ui("Shop/Items/" .. dealEntry.name .. "/Action").Text == "EQUIP", "the tag comes off the shop button, and the thing is there to equip")
	purse = alice:GetAttribute("Tokens")
	local second = Config.deal(dealer.owned, -1)
	mark = #Mock.sent
	send(alice, "Deal", second.id)
	expect(alice:GetAttribute("Tokens") == purse and not has(alice, second.id) and toasted("You have had today's deal", mark), "one deal a day: the next thing along is not marked down too")
	expect(Data.buyCosmetic(alice, second.id) == "Purchased." and alice:GetAttribute("Tokens") == purse - second.was, "bought the ordinary way it costs the ordinary price")
	Config.DEAL.shift = 1
	Data.sync(alice)
	Mock.advance(0.3)
	local tomorrow = Config.deal(dealer.owned, dealer.dealDay)
	expect(not tomorrow.sold and tomorrow.id ~= today.id and tomorrow.id ~= second.id and ui("Shop/Items/Deal: " .. tomorrow.name) ~= nil and ui("Shop/Items/Deal: sold") == nil, "the next day there is a new deal: " .. tomorrow.id)
	Config.DEAL.shift = 0
	-- A shopper who owns everything is offered a Wake-Up Token.
	local collector = Data.get(bob)
	local kept = {}
	for _, list in { Config.Beams, Config.Titles, Config.Trails } do
		for _, entry in list do
			kept[entry.id] = collector.owned[entry.id]
			collector.owned[entry.id] = true
		end
	end
	local last = Config.deal(collector.owned, collector.dealDay)
	expect(last.id == Config.DEAL.fallback and last.was == Config.REVIVE_TOKEN_COST and last.cost == Config.dealPrice(Config.REVIVE_TOKEN_COST), "someone who owns the lot is offered a Wake-Up Token")
	Data.reward(bob, 500)
	local bobTokens, bobRevives = bob:GetAttribute("Tokens"), bob:GetAttribute("Revives")
	send(bob, "Deal", Config.DEAL.fallback)
	expect(bob:GetAttribute("Tokens") == bobTokens - last.cost and bob:GetAttribute("Revives") == bobRevives + 1 and bob:GetAttribute("DealDay") == last.day, "and gets it at the deal's price, once")
	send(bob, "Deal", Config.DEAL.fallback)
	expect(bob:GetAttribute("Revives") == bobRevives + 1, "not twice")
	for id in kept do
		collector.owned[id] = kept[id]
	end
	for _, list in { Config.Beams, Config.Titles, Config.Trails } do
		for _, entry in list do
			if kept[entry.id] == nil then
				collector.owned[entry.id] = nil
			end
		end
	end
	Data.sync(bob)
	local soldAs = false
	for i = spends + 1, #Mock.analytics do
		local e = Mock.analytics[i]
		if e.sku == "deal_" .. today.id or e.name == "deal_" .. today.id then
			soldAs = true
		end
	end
	expect(soldAs, "a deal is reported to analytics under a name of its own")
	Config.DEAL.enabled = false
	Data.sync(alice)
	Mock.advance(0.3)
	expect(ui("Shop/Items/Deal: sold") == nil and Data.buyDeal(alice, "beam_ice") == "That is not for sale.", "switched off, the shop has no deal")
	Config.DEAL.enabled = true
	click("Side/Wallet/ShopButton")

	-- Every cosmetic and job has an id of its own (the save file goes by id), and within one list a
	-- name of its own (a section of the shop shows them by name).
	local ids = {}
	local clash = ""
	for _, list in { Config.Beams, Config.Titles, Config.Trails, Config.Jobs } do
		local names = {}
		for _, entry in list do
			if ids[entry.id] or names[entry.name] then
				clash = clash .. " " .. entry.id .. "/" .. entry.name
			end
			ids[entry.id] = true
			names[entry.name] = true
		end
	end
	expect(clash == "", "no two cosmetics or jobs share an id, or a name within their list:" .. clash)

	-- Sitting out: a shopper can stay in the lot when the doors open.
	waitFor(90, function()
		return state:GetAttribute("Phase") == "Intermission" and status(alice) == "Lobby" and status(bob) == "Lobby"
	end)
	if not ui("Shop").Visible then
		click("Side/Wallet/ShopButton")
	end
	local sitRow = "Shop/Items/Sit this one out"
	local backMark = #Mock.sent
	expect(ui(sitRow) ~= nil and ui(sitRow .. "/Action").Text == "SIT OUT" and ui(sitRow):GetAttribute("Tab") == "SHIFT", "out in the lot the shop offers to sit a dream out")
	backMark = #Mock.sent
	click(sitRow .. "/Action")
	Mock.advance(0.3)
	expect(alice:GetAttribute("SitOut") == true and ui(sitRow .. "/Action").Text == "JOIN IN" and toasted("You will stay out here", backMark) and string.find(ui("Top/Tonight").Text, "SITTING OUT", 1, true) ~= nil, "one press and Alice is sitting out, and her HUD says so: " .. ui("Top/Tonight").Text)
	click("Side/Wallet/ShopButton")
	send(bob, "Debug", "skip")
	waitFor(60, function()
		return state:GetAttribute("Phase") == "Dream" and status(bob) == "Active"
	end)
	Mock.advance(1)
	expect(status(alice) == "Lobby" and status(bob) == "Active" and toasted("You are sitting this one out", backMark), "the doors open and Alice stays in the lot while Bob goes in: " .. status(alice))
	send(alice, "SitOut")
	expect(alice:GetAttribute("SitOut") == false and status(alice) == "Lobby", "asking to join in again does not pull her into a dream already under way")
	-- With everybody sitting out, no dream starts.
	for _, p in Players:GetPlayers() do
		p:SetAttribute("Hidden", status(p) == "Active")
	end
	send(bob, "Debug", "close")
	waitFor(90, function()
		for _, p in Players:GetPlayers() do
			if status(p) ~= "Lobby" then
				return false
			end
		end
		return state:GetAttribute("Phase") == "Intermission"
	end)
	for _, p in Players:GetPlayers() do
		p:SetAttribute("Hidden", false)
		if p:GetAttribute("SitOut") ~= true then
			send(p, "SitOut")
		end
	end
	send(bob, "Debug", "skip")
	Mock.advance(6)
	local allOut = true
	for _, p in Players:GetPlayers() do
		allOut = allOut and p:GetAttribute("SitOut") == true and status(p) == "Lobby"
	end
	expect(allOut and state:GetAttribute("Phase") == "Intermission" and workspace:FindFirstChild("Mall") == nil, "with everybody sitting out the doors stay shut and no dream is built")
	for _, p in Players:GetPlayers() do
		send(p, "SitOut")
	end
	expect(alice:GetAttribute("SitOut") == false and bob:GetAttribute("SitOut") == false, "and everyone can join in again")

	-- Private servers: the owner is the host and picks tonight's special.
	local hostRow = "Shop/Items/Tonight's special"
	Config.HOST.studio = false
	send(alice, "HostSpecial")
	expect(alice:GetAttribute("Host") == false and (state:GetAttribute("HostSpecial") or "") == "", "on a public server nobody is the host")
	game.PrivateServerId = "a-private-server"
	game.PrivateServerOwnerId = alice.UserId
	backMark = #Mock.sent
	send(bob, "HostSpecial")
	expect(bob:GetAttribute("Host") == false and (state:GetAttribute("HostSpecial") or "") == "" and not toasted("The host has set", backMark), "on a private server a guest cannot pick the special")
	send(alice, "HostSpecial")
	expect(alice:GetAttribute("Host") == true and state:GetAttribute("HostSpecial") == "Regular Hours" and toasted("The host has set tonight's special: Regular Hours", backMark), "the owner can: the first step is regular hours")
	if not ui("Shop").Visible then
		click("Side/Wallet/ShopButton")
	end
	Mock.advance(0.3)
	expect(ui(hostRow) ~= nil and ui(hostRow):GetAttribute("Tab") == "SHIFT" and string.find(ui(hostRow .. "/Detail").Text, "Regular Hours", 1, true) ~= nil, "the host's shop has the row, showing what is picked")
	local steps = 0
	while (state:GetAttribute("HostSpecial") or "") ~= "" and steps < 10 do
		click(hostRow .. "/Action")
		steps += 1
	end
	expect(steps == #Config.Modifiers and toasted("the usual draw", backMark) and string.find(ui(hostRow .. "/Detail").Text, "The usual draw", 1, true) ~= nil, "CHANGE steps through every special and back to the usual draw: " .. steps .. " steps")
	game.PrivateServerId = ""
	game.PrivateServerOwnerId = 0
	Config.HOST.studio = true
	send(bob, "HostSpecial")
	expect(bob:GetAttribute("Host") == true and state:GetAttribute("HostSpecial") == "Regular Hours", "in a Studio playtest the player can try the host's row")
	for _ = 1, #Config.Modifiers do
		send(bob, "HostSpecial")
	end
	expect((state:GetAttribute("HostSpecial") or "") == "", "and put it back")
	Config.HOST.studio = false
	-- The host asks for the Back Rooms; the dream below is run by that choice, not by a test switch.
	game.PrivateServerId = "a-private-server"
	game.PrivateServerOwnerId = alice.UserId
	steps = 0
	while state:GetAttribute("HostSpecial") ~= "Back Rooms" and steps < 10 do
		click(hostRow .. "/Action")
		steps += 1
	end
	expect(state:GetAttribute("HostSpecial") == "Back Rooms" and string.find(ui(hostRow .. "/Detail").Text, "Back Rooms", 1, true) ~= nil, "the host picks the Back Rooms")
	click("Side/Wallet/ShopButton")

	-- The Back Rooms: a special that makes the whole level one staff corridor.
	local special
	for _, m in Config.Modifiers do
		if m.id == "backrooms" then
			special = m
		end
	end
	expect(special ~= nil and special.weight > 0 and #special.desc <= 70, "the Back Rooms is one of tonight's specials")
	Config.BACKROOMS.enabled = true
	waitFor(60, function()
		return state:GetAttribute("Phase") == "Intermission"
	end)
	send(bob, "Debug", "skip")
	waitFor(60, function()
		return state:GetAttribute("Phase") == "Dream" and status(alice) == "Active"
	end)
	backMark = #Mock.sent
	Mock.advance(1) -- a moment for the HUD to catch up with the new dream
	expect(state:GetAttribute("Modifier") == special.name and string.find(ui("Top/Tonight").Text, "TONIGHT: BACK ROOMS", 1, true) ~= nil, "the dream runs the host's special and the HUD names it: " .. ui("Top/Tonight").Text)
	local look = Config.BACKROOMS
	local walls, floors, panels, lamps, odd = 0, 0, 0, 0, ""
	for _, d in workspace:FindFirstChild("Mall"):GetDescendants() do
		if d.Name == "Wall" then
			walls += 1
			if d.Color ~= look.wall then
				odd = "a wall"
			end
		elseif d.Name == "Floor" then
			floors += 1
			if d.Color ~= look.carpet or d.Material ~= Enum.Material.Carpet then
				odd = "a floor"
			end
		elseif d.Name == "LightPanel" then
			panels += 1
			if d.Color ~= look.light or d.Material ~= Enum.Material.Neon then
				odd = "a light panel"
			end
		elseif d:IsA("PointLight") and d.Parent and d.Parent.Name == "LightPanel" then
			lamps += 1
			if not d.Enabled or d:GetAttribute("Lit") ~= true or d.Color ~= look.light then
				odd = "a ceiling light"
			end
		end
	end
	expect(walls > 50 and floors > 30 and panels > 10 and lamps == panels and odd == "", string.format("every wall is the wallpaper, every floor the carpet and every ceiling light is on (%d walls, %d floors, %d lights): %s", walls, floors, lamps, odd))
	expect(#named("StoreSign") + #named("Sign") + #named("SignGlow") > 0, "the store signs are still up to steer by")
	local scrawls, known, hosts = named("Scrawl"), true, {}
	for _, gui in scrawls do
		local label = gui:FindFirstChild("Text")
		known = known and label ~= nil and table.find(look.scrawls.lines, label.Text) ~= nil and gui.Parent.Name == "Wall"
		hosts[gui.Parent] = (hosts[gui.Parent] or 0) + 1
	end
	local wallsWritten = 0
	for _, sides in hosts do
		wallsWritten += 1
		known = known and sides == 2
	end
	expect(#scrawls == look.scrawls.count * 2 and wallsWritten == look.scrawls.count and known, string.format("somebody has written on %d of the walls, both sides of each: %d", look.scrawls.count, #scrawls))
	for _, line in look.scrawls.lines do
		expect(#line <= 48, "a scrawl is short enough to read in passing: " .. line)
	end
	for _ = 1, 24 do
		for _, p in Players:GetPlayers() do
			if status(p) == "Active" then
				p:SetAttribute("Hidden", true)
			end
		end
		Mock.advance(0.25)
	end
	expect(toasted("Tonight: Back Rooms", backMark), "the special is announced over the PA")
	local before = alice:GetAttribute("Tokens")
	local staffRate = Data.quote(alice, Config.REWARD.stamp * look.pay * (1 + state:GetAttribute("Depth") * Config.DEPTH.rewardPerLevel))
	local usualRate = Data.quote(alice, Config.REWARD.stamp * (1 + state:GetAttribute("Depth") * Config.DEPTH.rewardPerLevel))
	send(alice, "Debug", "stamp")
	Mock.advance(0.5)
	local gained = alice:GetAttribute("Tokens") - before
	expect(staffRate > usualRate and gained >= staffRate, string.format("a stamp pays staff rates in the Back Rooms: %d, where the usual is %d", gained, usualRate))
	-- Its own hazard: the lights cut out together, all but the atrium's, and come back.
	local outage = look.outage
	local function ceilingLights()
		local on, off = 0, 0
		for _, d in workspace:FindFirstChild("Mall"):GetDescendants() do
			if d:IsA("PointLight") and d.Parent and d.Parent.Name == "LightPanel" then
				-- Going by the server's word for it: a failing tube stutters on the client's side.
				if d:GetAttribute("Lit") == true then
					on += 1
				elseif not d.Enabled and d.Parent.Material ~= Enum.Material.Neon then
					off += 1
				end
			end
		end
		return on, off
	end
	local function staySafe(limit, done)
		local waited = 0
		while waited < limit and not done() and #Mock.failures == 0 do
			for _, p in Players:GetPlayers() do
				if status(p) == "Active" then
					p:SetAttribute("Hidden", true)
				end
			end
			Mock.advance(0.25)
			waited += 0.25
		end
		return waited
	end
	backMark = #Mock.sent
	staySafe(outage.first[2] + 5, function()
		local _, off = ceilingLights()
		return off > 0
	end)
	local stillOn, wentOut = ceilingLights()
	expect(state:GetAttribute("Phase") == "Dream" and wentOut == lamps - 1 and stillOn == 1 and toasted("The lights have gone out", backMark), string.format("the lights cut out together, all but the atrium's: %d out, %d on", wentOut, stillOn))
	local wentDark = Mock.now()
	staySafe(outage.seconds + 3, function()
		local _, off = ceilingLights()
		return off == 0
	end)
	local dark = Mock.now() - wentDark
	stillOn, wentOut = ceilingLights()
	expect(stillOn == lamps and wentOut == 0 and dark >= outage.seconds - 0.5 and dark <= outage.seconds + 0.5, string.format("and come back together after about %d seconds: %.2f (%d on, %d out, %s)", outage.seconds, dark, stillOn, wentOut, tostring(state:GetAttribute("Phase"))))
	staySafe(outage.every[1] - 2, function()
		return false
	end)
	stillOn, wentOut = ceilingLights()
	expect(wentOut == 0, "they stay on until the next cut is due")
	game.PrivateServerId = ""
	game.PrivateServerOwnerId = 0
	Config.FORCE_MODIFIER = ""
end

print(string.format("%d checks, %d failed, %.0f s of simulated play", checks, #Mock.failures, Mock.now()))
if #Mock.failures > 0 then
	error("playthrough failed")
end
print("PLAYTHROUGH OK")

-- Soak test for EVERMALL under the mock engine (see mock_roblox.luau).
--
-- The playthrough (playthrough.luau) is a script: it checks that each feature
-- does what it should, one at a time, with most of the others switched off.
-- This is the opposite. Every feature is on, as it ships, and four bots do
-- random things for twenty minutes of game time: walk anywhere, use anything
-- with a prompt, press every HUD button, send the server every kind of
-- message with sensible and with nonsense arguments, get caught, leave, come
-- back, respawn. Nothing is checked except that no script ever errors. It is
-- how features that were only ever tested apart get to meet each other.
--
--   python3 tools/run_tests.py /path/to/luau tests/soak.luau
--
-- Change SEED for a different twenty minutes. `Mock` and `modules` are
-- provided by tools/run_tests.py.
local SEED = 1
local MINUTES = 20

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
Config.INTERMISSION = 6 -- less standing in the lot, more dreams

task.spawn(modules.Main, mainScript)
local state = ReplicatedStorage:FindFirstChild("GameState")
local net = ReplicatedStorage:FindFirstChild("Net")
assert(state and net, "the server did not start")

local rng = Random.new(SEED)
local userIds = { Alice = 101, Bob = 102, Carol = 103, Dave = 104 }
local function addBot(name)
	local p = Instance.new("Player")
	p.Name = name
	p.DisplayName = name
	p.UserId = userIds[name]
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

-- Alice runs the real client script and never leaves; the others come and go.
local bots = {}
local respawn = {}
for _, name in { "Alice", "Bob", "Carol", "Dave" } do
	local p, again = addBot(name)
	bots[name] = p
	respawn[name] = again
end
local alice = bots.Alice
Players.LocalPlayer = alice
child("PlayerGui", "PlayerGui", alice)
task.spawn(modules.Client, clientScript)
local hud = alice.PlayerGui:FindFirstChild("EvermallHUD")
assert(hud, "the client did not build its HUD")

-- The last things done, to print if something breaks.
local log = {}
local function note(text)
	table.insert(log, string.format("%7.2f  %s", Mock.now(), text))
	if #log > 40 then
		table.remove(log, 1)
	end
end

local function pick(list)
	return list[rng:NextInteger(1, #list)]
end
local function chance(p)
	return rng:NextNumber() < p
end

-- Arguments a client might send: the ids the game knows, and rubbish.
local ids = {}
for _, list in { Config.Beams, Config.Titles, Config.Trails, Config.Jobs } do
	for _, entry in list do
		table.insert(ids, entry.id)
	end
end
for key in Config.Products do
	table.insert(ids, key)
end
for key in Config.Passes do
	table.insert(ids, key)
end
for _, choice in Config.FEEDBACK.choices do
	table.insert(ids, choice.id)
end
table.insert(ids, Config.DEAL.fallback)
local rubbish = { false, true, 0, -1, 3, 1e9, 0 / 0, math.huge, "", "x", "title_nope", string.rep("A", 400), {}, { 1, 2 }, { id = "beam_classic" }, Vector3.new(1, 2, 3) }
local function argument()
	local roll = rng:NextNumber()
	if roll < 0.55 then
		return pick(ids)
	elseif roll < 0.65 then
		return nil
	elseif roll < 0.8 then
		return pick(Players:GetPlayers())
	end
	return pick(rubbish)
end
local kinds = { "ArcadeHit", "Buy", "Call", "Code", "Deal", "Equip", "Feedback", "Flash", "HoldElevator", "HostSpecial", "Map", "NewsSeen", "NightShift", "Pass", "Product", "Promo", "Revive", "ReviveTokens", "Scare", "ScareBuy", "ScareToggle", "Scratched", "SitOut", "Sprint", "WakeAll", "NotAKind" }
local tools = { "caught", "close", "deeper", "flood", "manager", "modifier", "puzzles", "skip", "stamp", "stamp", "stamp", "tokens" }

local function everything(className)
	local out = {}
	for _, root in { workspace:FindFirstChild("Mall"), workspace:FindFirstChild("ParkingLot") } do
		for _, d in root:GetDescendants() do
			if d.ClassName == className then
				table.insert(out, d)
			end
		end
	end
	return out
end

local counts = { messages = 0, prompts = 0, clicks = 0, moves = 0, leaves = 0, respawns = 0, dreams = 0, touches = 0 }
local function act(name)
	local p = bots[name]
	if not p then
		-- Away: maybe come back, with the same account.
		if chance(0.05) then
			bots[name], respawn[name] = addBot(name)
			note(name .. " joins")
		end
		return
	end
	local roll = rng:NextNumber()
	if name ~= "Alice" and roll >= 0.72 and roll < 0.9 then
		roll = rng:NextNumber() * 0.72 -- only Alice has a HUD to press: the others do something else
	end
	if roll < 0.3 then
		-- A message to the server.
		local kind = pick(kinds)
		local a, b = argument(), nil
		if chance(0.12) then
			kind, a = "Debug", pick(tools)
		elseif kind == "Sprint" or kind == "ScareToggle" then
			a = chance(0.5)
		elseif chance(0.1) then
			b = argument()
		end
		note(string.format("%s sends %s %s", name, kind, tostring(a)))
		counts.messages += 1
		net.OnServerEvent:Fire(p, kind, a, b)
	elseif roll < 0.5 then
		-- Use something with a prompt on it, standing next to it.
		local prompts = everything("ProximityPrompt")
		if #prompts > 0 and p.Character then
			local prompt = pick(prompts)
			local part = prompt.Parent
			if part and part:IsA("BasePart") then
				p.Character:PivotTo(CFrame.new(part.Position.X, 3, part.Position.Z))
			end
			note(string.format("%s uses %s", name, tostring(part and part.Name)))
			counts.prompts += 1
			prompt.Triggered:Fire(p)
		end
	elseif roll < 0.68 then
		-- Walk somewhere: next to any part of the mall, or back out to the lot.
		local mall = workspace:FindFirstChild("Mall")
		local parts = if mall then mall:GetDescendants() else {}
		if #parts > 0 and p.Character and chance(0.9) then
			local part = pick(parts)
			if part:IsA("BasePart") then
				p.Character:PivotTo(CFrame.new(part.Position.X + rng:NextNumber(-4, 4), 3, part.Position.Z + rng:NextNumber(-4, 4)))
				counts.moves += 1
				if part.Name == "ExitLight" or chance(0.02) then
					note(name .. " touches " .. part.Name)
					counts.touches += 1
					part.Touched:Fire(p.Character:FindFirstChild("HumanoidRootPart"))
				end
			end
		end
	elseif roll < 0.72 then
		-- Walk into the exit, if there is one.
		local mall = workspace:FindFirstChild("Mall")
		local exit = mall and mall:FindFirstChild("ExitLight", true)
		if exit and p.Character then
			p.Character:PivotTo(CFrame.new(exit.Position.X, 3, exit.Position.Z))
			note(name .. " walks into the exit")
			counts.touches += 1
			exit.Touched:Fire(p.Character:FindFirstChild("HumanoidRootPart"))
		end
	elseif roll < 0.9 and name == "Alice" then
		-- Press a button on the HUD, whatever it is.
		local buttons = {}
		for _, d in hud:GetDescendants() do
			if d.ClassName == "TextButton" then
				table.insert(buttons, d)
			end
		end
		if #buttons > 0 then
			local button = pick(buttons)
			note("Alice presses " .. button.Name .. " '" .. tostring(button.Text) .. "'")
			counts.clicks += 1
			button.MouseButton1Click:Fire()
		end
	elseif roll < 0.92 then
		note(name .. " respawns")
		counts.respawns += 1
		respawn[name]()
	elseif roll < 0.93 and name ~= "Alice" then
		note(name .. " leaves")
		counts.leaves += 1
		Players.PlayerRemoving:Fire(p)
		if p.Character then
			p.Character:Destroy()
		end
		p.Parent = nil
		bots[name] = nil
	end
end

local wasDream = false
local steps = MINUTES * 60 * 4
for _ = 1, steps do
	for _, name in { "Alice", "Bob", "Carol", "Dave" } do
		if chance(0.35) then
			act(name)
			if #Mock.failures > 0 then
				break
			end
		end
	end
	Mock.advance(0.25)
	local isDream = state:GetAttribute("Phase") == "Dream"
	if isDream and not wasDream then
		counts.dreams += 1
	end
	wasDream = isDream
	if #Mock.failures > 0 or state:GetAttribute("LastError") ~= nil then
		break
	end
end

-- What the random play got as far as: a line the server only sends when that feature has run.
local reached = {
	{ "a stamp", "Stamp:" },
	{ "a wake-up", "woke up." },
	{ "Lost & Found", "was helped to Lost & Found" },
	{ "the form", "form came through" },
	{ "a Wake-Up Token", "used a Wake-Up Token" },
	{ "a security camera", "A security camera picked you up" },
	{ "the photo puzzle", "had a photo taken" },
	{ "the Night Shift", "Assistant Night Manager" },
	{ "holding the elevator", "held the elevator" },
	{ "Employee of the Night", "Employee of the Night:" },
	{ "payday", "Payday:" },
	{ "staff training", "Staff training:" },
	{ "a scratch card", "Receipt", "card" },
	{ "calling out", "Called" },
}
local seen, missed = {}, {}
for _, entry in reached do
	local found = false
	for _, message in Mock.sent do
		local args = message.args
		local field = entry[3]
		if field then
			-- A message of that kind carrying that field.
			found = args[1] == entry[2] and type(args[2]) == "table" and args[2][field] ~= nil
		elseif (args[1] == "Toast" and type(args[2]) == "string" and string.find(args[2], entry[2], 1, true)) or args[1] == entry[2] then
			found = true
		end
		if found then
			break
		end
	end
	table.insert(if found then seen else missed, entry[1])
end
print("reached: " .. table.concat(seen, ", "))
print("not reached this time: " .. (if #missed > 0 then table.concat(missed, ", ") else "nothing"))

local lastError = state:GetAttribute("LastError")
print(string.format(
	"seed %d: %.0f s of random play, %d dreams, %d messages, %d prompts, %d HUD presses, %d moves, %d touches, %d respawns, %d leaves",
	SEED, Mock.now(), counts.dreams, counts.messages, counts.prompts, counts.clicks, counts.moves, counts.touches, counts.respawns, counts.leaves
))
if #Mock.failures > 0 or lastError ~= nil then
	print("SOAK FAILED" .. (if lastError then ": the server reported " .. tostring(lastError) else ""))
	print("the last things done:")
	for _, line in log do
		print("  " .. line)
	end
	error("soak test failed")
end
print("SOAK OK")

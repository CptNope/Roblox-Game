--!strict
-- The Night Manager: the one thing in the mall that is still on shift.
-- It glides between cell centres using the layout graph (so shutters and doors
-- are respected), hunts by line of sight, and "helps" any shopper it reaches.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Layout = require(Shared:WaitForChild("Layout"))
local Build = require(script.Parent:WaitForChild("Build"))
local Mall = require(script.Parent:WaitForChild("Mall"))

local Manager = {}

export type Handle = {
	alert: (pos: Vector3) -> (),
	setClosed: (closed: { [string]: boolean }) -> (),
	setBoost: (on: boolean) -> (),
	position: () -> Vector3,
	isHunting: (player: Player) -> boolean,
	destroy: () -> (),
}

local SUIT = Color3.fromRGB(20, 20, 24)
local SKIN = Color3.fromRGB(236, 231, 221)

local function buildModel(parent: Instance): Model
	local m = Instance.new("Model")
	m.Name = "NightManager"
	local function part(name: string, size: Vector3, offset: Vector3, color: Color3): Part
		local p = Build.block(m, name, size, CFrame.new(offset), color)
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		return p
	end
	local torso = part("Torso", Vector3.new(2.4, 3.2, 1.2), Vector3.new(0, 5.6, 0), SUIT)
	torso.PivotOffset = CFrame.new(0, -5.6, 0)
	part("LegL", Vector3.new(0.9, 4, 0.9), Vector3.new(-0.6, 2, 0), SUIT)
	part("LegR", Vector3.new(0.9, 4, 0.9), Vector3.new(0.6, 2, 0), SUIT)
	part("ArmL", Vector3.new(0.6, 4.6, 0.6), Vector3.new(-1.6, 4.9, 0), SUIT)
	part("ArmR", Vector3.new(0.6, 4.6, 0.6), Vector3.new(1.6, 4.9, 0), SUIT)
	-- The face is in shadow whatever the light: only the eyes and the smile show.
	local head = part("Head", Vector3.new(1.5, 1.5, 1.5), Vector3.new(0, 8.1, 0), Color3.fromRGB(30, 27, 32))
	head.Shape = Enum.PartType.Ball
	-- A manager's uniform: wide shoulders, a dark red tie, pale hands that hang too low.
	part("Shoulders", Vector3.new(3.3, 0.5, 1.3), Vector3.new(0, 7.2, 0), SUIT)
	part("Tie", Vector3.new(0.35, 1.7, 0.1), Vector3.new(0, 6.0, -0.64), Color3.fromRGB(110, 18, 24))
	part("HandL", Vector3.new(0.55, 0.7, 0.55), Vector3.new(-1.6, 2.3, 0), SKIN)
	part("HandR", Vector3.new(0.55, 0.7, 0.55), Vector3.new(1.6, 2.3, 0), SKIN)
	local tag = part("NameTag", Vector3.new(0.8, 0.4, 0.1), Vector3.new(0.6, 6.4, -0.65), Color3.fromRGB(255, 244, 224))
	tag.Material = Enum.Material.Neon
	Build.light(tag, Color3.fromRGB(255, 236, 210), 0.7, 10, false)
	-- The customer-service face: two pinpoint eyes and a fixed smile that glow,
	-- so players know what is at the end of a dark corridor before they can see
	-- the rest of it.
	for _, x in { -0.3, 0.3 } do
		local eye = part("Eye", Vector3.new(0.17, 0.17, 0.17), Vector3.new(x, 8.3, -0.68), Color3.fromRGB(255, 250, 240))
		eye.Shape = Enum.PartType.Ball
		eye.Material = Enum.Material.Neon
	end
	local smile = part("Smile", Vector3.new(0.78, 0.07, 0.08), Vector3.new(0, 7.78, -0.7), Color3.fromRGB(255, 250, 240))
	smile.Material = Enum.Material.Neon
	for _, x in { -0.42, 0.42 } do
		local corner = part("SmileCorner", Vector3.new(0.07, 0.2, 0.08), Vector3.new(x, 7.86, -0.68), Color3.fromRGB(255, 250, 240))
		corner.Material = Enum.Material.Neon
	end
	-- Hair parted flat, a collar, and a ring of keys on the belt.
	part("Hair", Vector3.new(1.56, 0.5, 1.56), Vector3.new(0, 8.72, 0.06), Color3.fromRGB(16, 14, 16))
	part("Collar", Vector3.new(1.3, 0.3, 1.25), Vector3.new(0, 7.35, 0), Color3.fromRGB(226, 224, 216))
	local keys = part("Keys", Vector3.new(0.3, 0.7, 0.12), Vector3.new(-1.05, 3.9, -0.62), Color3.fromRGB(230, 200, 110))
	keys.Material = Enum.Material.Metal
	keys.Reflectance = 0.3
	-- The keys are how he is heard: the sound comes from the belt and fades
	-- with distance, so it replicates to every player from one place.
	if Config.Sounds.Keys > 0 then
		local jingle = Instance.new("Sound")
		jingle.Name = "KeysJingle"
		jingle.SoundId = "rbxassetid://" .. tostring(Config.Sounds.Keys)
		jingle.Looped = true
		jingle.Volume = Config.SOUND.keysVolume * Config.SOUND.keysStill
		jingle.RollOffMode = Enum.RollOffMode.InverseTapered
		jingle.RollOffMinDistance = Config.SOUND.keysNear
		jingle.RollOffMaxDistance = Config.SOUND.keysFar
		jingle.Playing = true
		jingle.Parent = keys
	end
	m.PrimaryPart = torso
	m.Parent = parent
	return m
end

function Manager.spawn(
	mall: Mall.Built,
	startKey: string,
	canTarget: (player: Player) -> boolean,
	onCatch: (player: Player) -> (),
	speedScale: number?
): Handle
	local layout = mall.layout
	local settings = Config.MANAGER
	local scale = speedScale or 1 -- patrol and chase only; the exit sprint is not scaled
	local rng = Random.new()

	local function centerOf(key: string): Vector3
		local c = layout.cells[key]
		local wx, wz = Layout.center(c.x, c.z)
		return Vector3.new(wx, 0, wz)
	end
	local function keyAt(p: Vector3): string?
		local x, z = Layout.cellAt(p.X, p.Z)
		local key = Layout.key(x, z)
		if layout.cells[key] then
			return key
		end
		return nil
	end

	-- Everywhere it is allowed to wander.
	local haunts: { string } = {}
	for key, c in layout.cells do
		if c.kind == "corridor" or c.kind == "store" or c.kind == "super" or c.kind == "maint" then
			table.insert(haunts, key)
		end
	end
	table.sort(haunts)

	local model = buildModel(mall.folder)
	local pos = centerOf(startKey)
	local facing = Vector3.new(0, 0, 1)
	local state = "patrol" -- "patrol" | "investigate" | "chase"
	local target: Player? = nil
	local lastSeen = 0
	local waypoints: { Vector3 } = {}
	local closed: { [string]: boolean } = {}
	local boosted = false
	local pausedUntil = os.clock() + 8 -- give players a head start
	local thinkAt = 0
	local destroyed = false

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	-- Only solid things block its view: not signs, trims, open doors or lamps.
	rayParams.RespectCanCollide = true
	rayParams.FilterDescendantsInstances = { model }

	local function rootOf(player: Player): BasePart?
		local character = player.Character
		if not character then
			return nil
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			return root
		end
		return nil
	end

	local function flat(a: Vector3, b: Vector3): number
		return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
	end

	local function canSee(root: BasePart): boolean
		local eye = pos + Vector3.new(0, 7.5, 0)
		local hit = workspace:Raycast(eye, root.Position - eye, rayParams)
		if not hit then
			return true
		end
		local owner = hit.Instance:FindFirstAncestorOfClass("Model")
		return owner ~= nil and Players:GetPlayerFromCharacter(owner) ~= nil
	end

	-- Turn a path of cells into points to walk through: each doorway or cell
	-- boundary in turn, then the destination. Moving boundary to boundary keeps
	-- every leg inside one cell, so it never cuts through a wall.
	local function route(fromKey: string, toKey: string, final: Vector3): { Vector3 }?
		local path = Layout.path(layout, fromKey, toKey, closed)
		if not path then
			return nil
		end
		local points: { Vector3 } = {}
		for i = 1, #path - 1 do
			table.insert(points, (centerOf(path[i]) + centerOf(path[i + 1])) / 2)
		end
		table.insert(points, final)
		return points
	end

	local function think(now: number)
		local here = keyAt(pos)
		if not here then
			pos = centerOf(layout.atrium)
			here = layout.atrium
			waypoints = {}
		end

		-- Look for shoppers.
		local best: Player? = nil
		local bestDist = math.huge
		for _, player in Players:GetPlayers() do
			if canTarget(player) and not player:GetAttribute("Hidden") then
				local root = rootOf(player)
				if root then
					local d = flat(root.Position, pos)
					if d < settings.catchRadius and math.abs(root.Position.Y - pos.Y) < 9 and canSee(root) then
						state = "patrol"
						target = nil
						waypoints = {}
						pausedUntil = now + 2.5
						onCatch(player)
						return
					end
					local range = if player:GetAttribute("FlashOn") then settings.sightLit else settings.sightDark
					if d < range and d < bestDist and canSee(root) then
						best = player
						bestDist = d
					end
				end
			end
		end

		if best then
			state = "chase"
			target = best
			lastSeen = now
		elseif state == "chase" then
			local t = target
			if not t or not canTarget(t) or now - lastSeen > settings.loseAfter then
				state = "patrol"
				target = nil
				waypoints = {}
			end
		end

		if state == "chase" and target then
			local root = rootOf(target)
			local there = if root then keyAt(root.Position) else nil
			if root and there then
				if there == here then
					waypoints = { root.Position }
				else
					local points = route(here :: string, there, root.Position)
					if points then
						waypoints = points
					else
						state = "patrol" -- the shopper is somewhere it cannot follow
						target = nil
						waypoints = {}
					end
				end
			else
				state = "patrol"
				target = nil
				waypoints = {}
			end
		end

		if state ~= "chase" and #waypoints == 0 then
			state = "patrol"
			for _ = 1, 6 do
				local goal = haunts[rng:NextInteger(1, #haunts)]
				if goal ~= here then
					local points = route(here :: string, goal, centerOf(goal))
					if points then
						waypoints = points
						break
					end
				end
			end
		end
	end

	local keyRing = model:FindFirstChild("Keys")
	local found = if keyRing then keyRing:FindFirstChild("KeysJingle") else nil
	local jingle: Sound? = if found and found:IsA("Sound") then found else nil
	local wasWalking = false
	local wasHurried = false
	local connection = RunService.Heartbeat:Connect(function(dt: number)
		if destroyed then
			return
		end
		local now = os.clock()
		if now < pausedUntil then
			return
		end
		if now >= thinkAt then
			thinkAt = now + 0.2
			think(now)
		end

		local speed = settings.patrolSpeed * scale
		if state == "chase" then
			speed = if boosted then settings.exitSpeed else settings.chaseSpeed * scale
		elseif state == "investigate" then
			speed = settings.chaseSpeed * scale
		elseif boosted then
			speed = settings.patrolSpeed * scale + 3
		end

		local goal = waypoints[1]
		-- Keys: loud while he walks, quicker while he is after someone. Written
		-- only when one of the two changes, so nothing replicates every frame.
		local walking = goal ~= nil
		local hurried = state == "chase" or state == "investigate"
		if jingle and (walking ~= wasWalking or hurried ~= wasHurried) then
			wasWalking = walking
			wasHurried = hurried
			jingle.Volume = Config.SOUND.keysVolume * (if walking then 1 else Config.SOUND.keysStill)
			jingle.PlaybackSpeed = if hurried then Config.SOUND.keysChaseSpeed else 1
		end
		if goal then
			local delta = Vector3.new(goal.X - pos.X, 0, goal.Z - pos.Z)
			local dist = delta.Magnitude
			local stride = speed * math.min(dt, 0.1)
			if dist <= stride then
				pos = Vector3.new(goal.X, 0, goal.Z)
				table.remove(waypoints, 1)
			else
				facing = delta.Unit
				pos += facing * stride
			end
		end
		model:PivotTo(CFrame.lookAt(pos, pos + facing))
	end)

	local handle: Handle = {
		alert = function(where: Vector3)
			if state == "chase" then
				return
			end
			local here = keyAt(pos)
			local there = keyAt(where)
			if here and there then
				local points = route(here, there, Vector3.new(where.X, 0, where.Z))
				if points then
					state = "investigate"
					waypoints = points
				end
			end
		end,
		setClosed = function(newClosed: { [string]: boolean })
			closed = newClosed
			waypoints = {}
		end,
		setBoost = function(on: boolean)
			boosted = on
		end,
		position = function(): Vector3
			return pos
		end,
		isHunting = function(player: Player): boolean
			return state == "chase" and target == player
		end,
		destroy = function()
			destroyed = true
			connection:Disconnect()
			model:Destroy()
		end,
	}
	return handle
end

return Manager

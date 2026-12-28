--!strict
-- Builds one dream's mall out of parts, from a Layout. Everything is generated,
-- so each dream has different stores, doors, puzzle locations and codes.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Layout = require(Shared:WaitForChild("Layout"))
local Build = require(script.Parent:WaitForChild("Build"))
local Decor = require(script.Parent:WaitForChild("Decor"))

local Mall = {}

local CELL = Layout.CELL
local HALF = CELL / 2
local H = Config.WALL_HEIGHT

-- `sign` and `flash` are set on the lit booths of the photo puzzle only.
export type Booth = { prompt: ProximityPrompt, inside: CFrame, outside: CFrame, occupant: Player?, sign: Part?, flash: PointLight? }
export type Mannequin = { model: Model, spots: { CFrame }, origin: Vector3 }
-- A security camera: the head that sweeps, the floor point under it, its resting direction and its place in the swing.
export type Camera = { head: Part, light: SpotLight, base: Vector3, yaw: number, phase: number }
export type Product = { name: string, label: string, part: Part, prompt: ProximityPrompt }
export type Shutter = { part: Part, open: CFrame, closed: CFrame }
-- Something a player can carry: lost property, or a returns parcel (which names its store).
export type LostItem = { name: string, part: Part, prompt: ProximityPrompt, store: string? }
-- A returns hatch on a store wall.
export type Hatch = { store: string, part: Part, light: PointLight, prompt: ProximityPrompt, done: boolean }
-- A pay phone or a time clock: a post, its light, its prompt, and (phones) where it is.
export type Station = { part: Part, light: Part, prompt: ProximityPrompt, hint: string }
-- A vending machine: which Config.Vending item it sells, and its prompt.
export type Vendor = { item: Config.Vend, part: Part, prompt: ProximityPrompt }
-- A staff memo lying on the floor.
export type MemoSheet = { memo: Config.Memo, part: Part, prompt: ProximityPrompt }
-- A playable arcade cabinet.
export type Cabinet = { part: Part, screen: Part, light: PointLight, prompt: ProximityPrompt, done: boolean }
-- A torn piece of the dream map.
export type MapSheet = { piece: Config.MapPiece, part: Part, prompt: ProximityPrompt }
export type Built = {
	folder: Folder,
	layout: Layout.MallLayout,
	shutters: { [string]: Shutter },
	products: { Product },
	registers: { ProximityPrompt },
	keypad: ProximityPrompt,
	keypadPos: Vector3,
	securityDoor: Part,
	stampDesk: ProximityPrompt,
	fuses: { ProximityPrompt },
	breaker: ProximityPrompt,
	breakerLabel: TextLabel,
	batteries: { ProximityPrompt },
	lostPrompt: ProximityPrompt,
	lostInside: Vector3,
	lostOutside: Vector3,
	exitDoor: Part,
	exitLabel: TextLabel,
	exitTrigger: Part,
	booths: { Booth },
	mannequins: { Mannequin },
	cameras: { Camera },
	lostItems: { LostItem },
	parcels: { LostItem },
	hatches: { Hatch },
	vending: { Vendor },
	memos: { MemoSheet },
	cabinets: { Cabinet },
	mapSheet: MapSheet?,
	coins: { Part },
	dispenser: ProximityPrompt?,
	dispenserPos: Vector3,
	cartPos: Vector3,
	phones: { Station },
	timeclocks: { Station },
	spawn: Vector3,
	code: string,
}

local CORNERS = {
	Vector3.new(13, 0, 13),
	Vector3.new(-13, 0, 13),
	Vector3.new(13, 0, -13),
	Vector3.new(-13, 0, -13),
}

local WALL = Color3.fromRGB(176, 170, 160)
local CEILING = Color3.fromRGB(168, 162, 156) -- pale tiles: unlit they pick up the violet of the dark, and the beams show against them
local DARK = Color3.fromRGB(24, 24, 28)
local FLUORESCENT = Color3.fromRGB(214, 232, 226)

local function originOf(c: Layout.Cell): Vector3
	local wx, wz = Layout.center(c.x, c.z)
	return Vector3.new(wx, 0, wz)
end

-- A frame centred on an edge whose X axis runs along the wall.
local function wallFrame(mid: Vector3, alongX: boolean): CFrame
	if alongX then
		return CFrame.new(mid)
	end
	return CFrame.new(mid) * CFrame.Angles(0, math.rad(90), 0)
end

local function solidWall(parent: Instance, mid: Vector3, alongX: boolean, color: Color3)
	Build.block(parent, "Wall", Vector3.new(CELL, H, 1), wallFrame(mid, alongX) * CFrame.new(0, H / 2, 0), color)
end

local function doorway(parent: Instance, mid: Vector3, alongX: boolean, color: Color3, w: number, h: number): CFrame
	local f = wallFrame(mid, alongX)
	local side = (CELL - w) / 2
	Build.block(parent, "Wall", Vector3.new(side, H, 1), f * CFrame.new(-(w + side) / 2, H / 2, 0), color)
	Build.block(parent, "Wall", Vector3.new(side, H, 1), f * CFrame.new((w + side) / 2, H / 2, 0), color)
	Build.block(parent, "Lintel", Vector3.new(w, H - h, 1), f * CFrame.new(0, h + (H - h) / 2, 0), color)
	return f
end

local function displayTable(parent: Instance, pos: Vector3, accent: Color3, rng: Random)
	Build.block(parent, "Table", Vector3.new(7, 3, 7), CFrame.new(pos + Vector3.new(0, 1.5, 0)), Color3.fromRGB(62, 52, 46), Enum.Material.Wood)
	for i = 1, 4 do
		local s = Vector3.new(rng:NextNumber(1, 2.2), rng:NextNumber(0.8, 2.4), rng:NextNumber(1, 2.2))
		local off = Vector3.new((i % 2 == 0 and 1.7 or -1.7), 3 + s.Y / 2, (i > 2 and 1.7 or -1.7))
		local tint = accent:Lerp(Color3.fromHSV(rng:NextNumber(), 0.35, 0.8), 0.45)
		Build.block(parent, "Merchandise", s, CFrame.new(pos + off) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), tint)
	end
end

local function lamp(parent: Instance, pos: Vector3, color: Color3)
	Build.block(parent, "LampPole", Vector3.new(0.4, 6, 0.4), CFrame.new(pos + Vector3.new(0, 3, 0)), DARK, Enum.Material.Metal)
	local shade = Build.neon(parent, "LampShade", Vector3.new(2, 1.5, 2), CFrame.new(pos + Vector3.new(0, 6.6, 0)), color)
	Build.light(shade, color, 0.8, 14, true):SetAttribute("Lit", true)
end

local function bed(parent: Instance, pos: Vector3, accent: Color3)
	Build.block(parent, "Mattress", Vector3.new(8, 2, 12), CFrame.new(pos + Vector3.new(0, 1, 0)), Color3.fromRGB(236, 236, 240), Enum.Material.Fabric)
	Build.block(parent, "Pillow", Vector3.new(5, 0.8, 2.4), CFrame.new(pos + Vector3.new(0, 2.4, -4)), accent, Enum.Material.Fabric)
end

local function arcadeCabinet(parent: Instance, pos: Vector3, center: Vector3, accent: Color3)
	local f = CFrame.lookAt(pos, center)
	Build.block(parent, "Cabinet", Vector3.new(3.5, 7, 3), f * CFrame.new(0, 3.5, 0), DARK)
	local screen = Build.neon(parent, "Screen", Vector3.new(2.6, 2, 0.2), f * CFrame.new(0, 4.6, -1.55), accent)
	Build.light(screen, accent, 0.6, 10, true):SetAttribute("Lit", true)
end

-- A cabinet that can be played (the arcade puzzle). Returns the cabinet, its screen and its prompt.
local function arcadeGame(parent: Instance, pos: Vector3, center: Vector3, accent: Color3, number: number): Cabinet
	local f = CFrame.lookAt(pos, center)
	local body = Build.block(parent, "ArcadeGame", Vector3.new(3.5, 7, 3), f * CFrame.new(0, 3.5, 0), DARK)
	body:SetAttribute("Cabinet", number)
	local screen = Build.neon(parent, "ArcadeScreen", Vector3.new(2.6, 2, 0.2), f * CFrame.new(0, 4.6, -1.55), accent)
	Build.label(screen, Enum.NormalId.Front, "INSERT\nTOKEN", Color3.fromRGB(12, 12, 16), nil)
	local glow = Build.light(screen, accent, 0.8, 12, false)
	local play = Build.prompt(body, "Play (1 token)", "Arcade cabinet " .. tostring(number), 0, 9)
	return { part = body, screen = screen, light = glow, prompt = play, done = false }
end

-- The restrooms (Chloe's): a row of stalls against the wall that has no door
-- in it. Low partitions, no doors. The middle of the room stays clear.
local function restroomStalls(parent: Instance, o: Vector3, dir: Vector3, theme: Config.Theme)
	local grime = theme.wall:Lerp(Color3.fromRGB(60, 70, 50), 0.35)
	local tangent = Vector3.new(-dir.Z, 0, dir.X)
	local high, deepness = 4.6, 5.5
	for i = -2, 2 do
		Build.block(parent, "StallWall", Vector3.new(0.4, high, deepness), Build.facing(o + dir * (HALF - 0.5 - deepness / 2) + tangent * (i * 4) + Vector3.new(0, high / 2, 0), -dir), grime, Enum.Material.Metal)
	end
	for i = 1, 4 do
		Build.block(parent, "Toilet", Vector3.new(1.6, 1.7, 2.2), Build.facing(o + dir * (HALF - 1.9) + tangent * (-10 + i * 4) + Vector3.new(0, 0.85, 0), -dir), Color3.fromRGB(226, 226, 214), Enum.Material.SmoothPlastic)
	end
	local header = Build.block(parent, "StallHeader", Vector3.new(16.4, 0.9, 0.3), Build.facing(o + dir * (HALF - 0.5 - deepness) + Vector3.new(0, high + 1.6, 0), -dir), grime, Enum.Material.Metal)
	header.CanCollide = false
	Build.label(header, Enum.NormalId.Front, "OCCUPIED     OUT OF ORDER     OCCUPIED     NO DOORS", theme.accent, nil)
	local spill = Build.block(parent, "RestroomSpill", Vector3.new(9, 0.06, 5), CFrame.new(o + Vector3.new(0, 0.04, 0)), Color3.fromRGB(92, 104, 70), Enum.Material.Glass)
	spill.CanCollide = false
	spill.Transparency = 0.4
end

-- A sink with a cracked mirror, for the corners of the restrooms.
local function sink(parent: Instance, pos: Vector3, center: Vector3)
	local f = CFrame.lookAt(pos, center)
	Build.block(parent, "Sink", Vector3.new(4, 3, 2), f * CFrame.new(0, 1.5, 0), Color3.fromRGB(214, 214, 204), Enum.Material.SmoothPlastic)
	local mirror = Build.block(parent, "Mirror", Vector3.new(3.4, 3, 0.2), f * CFrame.new(0, 5.4, 0.8), Color3.fromRGB(150, 170, 175), Enum.Material.Glass)
	mirror.CanCollide = false
	mirror.Reflectance = 0.4
end

local function mannequin(parent: Instance, cf: CFrame): Model
	local m = Instance.new("Model")
	m.Name = "Mannequin"
	local color = Color3.fromRGB(226, 221, 211)
	local torso = Build.block(m, "Torso", Vector3.new(2, 2.4, 1), cf * CFrame.new(0, 3.9, 0), color)
	torso.PivotOffset = CFrame.new(0, -3.9, 0)
	Build.block(m, "Hips", Vector3.new(1.8, 0.7, 1), cf * CFrame.new(0, 2.45, 0), color)
	Build.block(m, "LegL", Vector3.new(0.8, 2.2, 0.8), cf * CFrame.new(-0.5, 1.1, 0), color)
	Build.block(m, "LegR", Vector3.new(0.8, 2.2, 0.8), cf * CFrame.new(0.5, 1.1, 0), color)
	Build.block(m, "ArmL", Vector3.new(0.6, 2.4, 0.6), cf * CFrame.new(-1.35, 3.9, 0), color)
	Build.block(m, "ArmR", Vector3.new(0.6, 2.4, 0.6), cf * CFrame.new(1.35, 3.9, 0), color)
	local head = Build.block(m, "Head", Vector3.new(1.3, 1.3, 1.3), cf * CFrame.new(0, 5.85, 0), color)
	head.Shape = Enum.PartType.Ball
	for _, piece in m:GetChildren() do
		if piece:IsA("BasePart") then
			piece.CanCollide = false -- they move, and must never trap or push a player
		end
	end
	m.PrimaryPart = torso
	m.Parent = parent
	return m
end

local function booth(parent: Instance, pos: Vector3, center: Vector3): Booth
	local f = CFrame.lookAt(pos, center)
	local shell = Color3.fromRGB(58, 44, 40)
	Build.block(parent, "BoothBack", Vector3.new(5, 8, 0.4), f * CFrame.new(0, 4, 2.5), shell)
	Build.block(parent, "BoothSide", Vector3.new(0.4, 8, 5), f * CFrame.new(-2.5, 4, 0), shell)
	Build.block(parent, "BoothSide", Vector3.new(0.4, 8, 5), f * CFrame.new(2.5, 4, 0), shell)
	Build.block(parent, "BoothTop", Vector3.new(5.4, 0.4, 5.4), f * CFrame.new(0, 8.2, 0), shell)
	local curtain = Build.block(parent, "BoothCurtain", Vector3.new(4.6, 8, 0.2), f * CFrame.new(0, 4, -2.5), Color3.fromRGB(96, 24, 30), Enum.Material.Fabric)
	curtain.CanCollide = false
	curtain.Transparency = 0.25
	local prompt = Build.prompt(curtain, "Hide", "Photo booth", 0, 8)
	return { prompt = prompt, inside = f * CFrame.new(0, 3, 0.4), outside = f * CFrame.new(0, 3, -6), occupant = nil }
end

-- A pedestal with something to take on top. Returns the pickup's prompt.
local function pickup(parent: Instance, pos: Vector3, object: string, color: Color3): ProximityPrompt
	Build.block(parent, "Pedestal", Vector3.new(3, 3, 3), CFrame.new(pos + Vector3.new(0, 1.5, 0)), Color3.fromRGB(70, 70, 76))
	local item = Build.neon(parent, object, Vector3.new(0.8, 1.6, 0.8), CFrame.new(pos + Vector3.new(0, 3.8, 0)), color)
	Build.light(item, color, 0.7, 8, false)
	-- 6.5 studs: far enough to reach across the pedestal, too short to reach through the wall behind it.
	return Build.prompt(item, "Take", object, 0, 6.5)
end

local DOOR_SIZE: { [string]: { number } } = {
	door = { 12, 10 },
	wide = { 24, 12 },
	locked = { 8, 10 },
	bars = { 12, 10 },
	exit = { 20, 12 },
}

-- `active` says which stamp puzzles this dream uses; pieces of the others are
-- left out so nothing in the mall is a red herring. nil builds everything.
function Mall.build(seed: number, active: { [string]: boolean }?, depth: number?): Built
	local deep = depth or 0
	local function uses(kind: string): boolean
		return active == nil or active[kind] == true
	end
	local rng = Random.new(seed)
	local layout = Layout.generate(rng :: any, #Config.Themes)
	-- Dressing draws from its own stream, so adding to it never moves anything else.
	local dressRng = Random.new(seed + 104729)

	-- The arcade puzzle needs an arcade: if no store drew that theme, the last store becomes one.
	if uses("arcade") then
		local arcadeTheme, present = 0, false
		for i, theme in Config.Themes do
			if theme.kind == "arcade" then
				arcadeTheme = i
			end
		end
		for _, c in layout.stores do
			present = present or c.theme == arcadeTheme
		end
		if not present and arcadeTheme > 0 then
			layout.stores[#layout.stores].theme = arcadeTheme
		end
	end

	-- Deeper levels have restrooms: the restroom theme is one past the normal
	-- list, and takes over the last store that is not the arcade.
	local themes = table.clone(Config.Themes)
	table.insert(themes, Config.Restroom)
	if deep >= Config.DEPTH.restroomsAt then
		for i = #layout.stores, 1, -1 do
			local held = themes[layout.stores[i].theme]
			if held and held.kind ~= "arcade" then
				layout.stores[i].theme = #themes
				break
			end
		end
	end

	local folder = Instance.new("Folder")
	folder.Name = "Mall"

	-- The sale-code puzzle: one digit per colour, read in the order the directory shows.
	local order: { number } = { 1, 2, 3, 4 }
	Layout.shuffle(order, rng :: any)
	local digits: { number } = {}
	for i = 1, 4 do
		digits[i] = rng:NextInteger(0, 9)
	end
	local code = ""
	for _, colorIndex in order do
		code ..= tostring(digits[colorIndex])
	end

	local shutters: { [string]: Shutter } = {}
	local products: { Product } = {}
	local registers: { ProximityPrompt } = {}
	local fuses: { ProximityPrompt } = {}
	local batteries: { ProximityPrompt } = {}
	local booths: { Booth } = {}
	local mannequins: { Mannequin } = {}
	local lostItems: { LostItem } = {}
	local parcels: { LostItem } = {}
	local vending: { Vendor } = {}
	local memos: { MemoSheet } = {}
	local cabinets: { Cabinet } = {}
	local mapSheet: MapSheet? = nil
	local coins: { Part } = {}
	local cameras: { Camera } = {}
	local dispenser: ProximityPrompt? = nil
	local dispenserPos = Vector3.zero
	local hatches: { Hatch } = {}
	local phones: { Station } = {}
	local timeclocks: { Station } = {}
	local keypad: ProximityPrompt? = nil
	local keypadPos = Vector3.zero
	local securityDoor: Part? = nil
	local lostPrompt: ProximityPrompt? = nil
	local exitDoor: Part? = nil
	local exitLabel: TextLabel? = nil

	local function themeOf(c: Layout.Cell): Config.Theme?
		if c.kind == "store" and c.theme > 0 then
			return themes[c.theme]
		end
		return nil
	end

	-- A wall side of this room that has no door in it, and the direction to it.
	local function freeWall(c: Layout.Cell): Vector3
		for _, d in Layout.DIRS do
			if not layout.doors[Layout.edge(c.x, c.z, c.x + d[1], c.z + d[2])] then
				return Vector3.new(d[1], 0, d[2])
			end
		end
		return Vector3.new(1, 0, 0)
	end

	---------------------------------------------------------------------------
	-- Floors and ceilings
	---------------------------------------------------------------------------
	for _, c in layout.cells do
		local o = originOf(c)
		local floorColor = Color3.fromRGB(198, 190, 172)
		local material = Enum.Material.Marble
		local theme = themeOf(c)
		if c.kind == "corridor" then
			if (c.x + c.z) % 2 == 0 then
				floorColor = Color3.fromRGB(184, 176, 160)
			end
		elseif c.kind == "super" then
			floorColor = if (c.x + c.z) % 2 == 0 then Color3.fromRGB(236, 234, 226) else Color3.fromRGB(214, 222, 220)
			material = Enum.Material.SmoothPlastic
		elseif theme then
			floorColor = theme.floor
			material = if theme.kind == "restroom" then Enum.Material.Slate else Enum.Material.Fabric
		else
			floorColor = Color3.fromRGB(72, 74, 80)
			material = Enum.Material.Concrete
		end
		Build.block(folder, "Floor", Vector3.new(CELL, 1, CELL), CFrame.new(o + Vector3.new(0, -0.5, 0)), floorColor, material)
		Build.block(folder, "Ceiling", Vector3.new(CELL, 1, CELL), CFrame.new(o + Vector3.new(0, H + 0.5, 0)), CEILING)
	end

	---------------------------------------------------------------------------
	-- Walls, doorways and their signs
	---------------------------------------------------------------------------
	local built: { [string]: boolean } = {}
	for _, c in layout.cells do
		local o = originOf(c)
		for _, d in Layout.DIRS do
			local nx, nz = c.x + d[1], c.z + d[2]
			local e = Layout.edge(c.x, c.z, nx, nz)
			if not built[e] then
				built[e] = true
				local n = layout.cells[Layout.key(nx, nz)]
				local mid = o + Vector3.new(d[1] * HALF, 0, d[2] * HALF)
				local alongX = d[2] ~= 0
				local doorKind = layout.doors[e]

				if n == nil then
					solidWall(folder, mid, alongX, WALL)
				elseif (c.kind == "corridor" and n.kind == "corridor") or (c.kind == "super" and n.kind == "super") then
					-- open floor
				elseif doorKind then
					local room = if c.kind == "corridor" then n else c
					local corridor = if c.kind == "corridor" then c else n
					local toCorridor = (originOf(corridor) - mid).Unit
					local theme = themeOf(room)
					local size = DOOR_SIZE[doorKind]
					local w, h = size[1], size[2]
					local wallColor = if theme then theme.wall else WALL
					local f = doorway(folder, mid, alongX, wallColor, w, h)

					local signText = "STORE"
					local signColor = Color3.fromRGB(240, 236, 220)
					if theme then
						signText = theme.name
						signColor = theme.accent
					elseif room.kind == "maint" then
						signText = "MAINTENANCE · STAFF ONLY"
					elseif room.kind == "security" then
						signText = "MALL SECURITY"
					elseif room.kind == "lost" then
						signText = "LOST & FOUND"
					elseif room.kind == "exit" then
						signText = "EXIT · PARKING"
						signColor = Color3.fromRGB(120, 255, 150)
					elseif room.kind == "super" then
						signText = Config.SUPERMARKET_NAME
						signColor = Color3.fromRGB(255, 230, 120)
					end
					local signPos = mid + toCorridor * 0.75 + Vector3.new(0, h + 2.5, 0)
					local sign = Build.block(folder, "StoreSign", Vector3.new(math.min(CELL - 4, w + 14), 3, 0.4), Build.facing(signPos, toCorridor), DARK)
					sign.CanCollide = false
					if theme then
						-- A lit edge behind a store's sign, in the store's own colour.
						local glow = Build.neon(folder, "SignGlow", Vector3.new(sign.Size.X + 0.5, 3.5, 0.04), Build.facing(mid + toCorridor * 0.53 + Vector3.new(0, h + 2.5, 0), toCorridor), theme.accent)
						glow.CanQuery = false
					end
					Build.label(sign, Enum.NormalId.Front, signText, signColor, nil)

					-- Storefront dressing on the corridor side: a glowing frame round the
					-- opening, and a display case either side of a store's door. None of
					-- it collides, so it cannot narrow a doorway.
					local sideWidth = (CELL - w) / 2
					local front = mid + toCorridor * 0.65
					Build.neon(folder, "DoorTrim", Vector3.new(w + 0.6, 0.3, 0.3), Build.facing(front + Vector3.new(0, h + 0.15, 0), toCorridor), signColor)
					for _, way in { -1, 1 } do
						Build.neon(folder, "DoorTrim", Vector3.new(0.3, h, 0.3), CFrame.new(front + f.RightVector * (way * (w / 2 + 0.15)) + Vector3.new(0, h / 2, 0)), signColor)
						if theme and sideWidth > 8 then
							local casePos = front + f.RightVector * (way * (w / 2 + sideWidth / 2)) + Vector3.new(0, 4.6, 0)
							local case = Build.block(folder, "DisplayCase", Vector3.new(sideWidth - 5, 6, 0.3), Build.facing(casePos, toCorridor), theme.floor:Lerp(theme.accent, 0.3), Enum.Material.Glass)
							case.CanCollide = false
							local shelf = Build.block(folder, "DisplayShelf", Vector3.new(sideWidth - 5, 0.3, 0.8), Build.facing(casePos + Vector3.new(0, -3.1, 0) + toCorridor * 0.3, toCorridor), DARK)
							shelf.CanCollide = false
							-- The window is lit from the top in the store's colour, and
							-- there is stock on the ledge: what kind depends on the store.
							local caseLight = Build.neon(folder, "CaseLight", Vector3.new(sideWidth - 5, 0.15, 0.25), Build.facing(casePos + Vector3.new(0, 3.1, 0) + toCorridor * 0.2, toCorridor), theme.accent)
							caseLight.CanQuery = false
							local ledge = casePos + Vector3.new(0, -2.95, 0) + toCorridor * 0.35
							for slot = -1, 1 do
								local at = ledge + f.RightVector * (slot * (sideWidth - 7) / 3 + dressRng:NextNumber(-0.4, 0.4))
								local tall = dressRng:NextNumber(0.7, 1.5)
								local stock: Part
								if theme.kind == "lamps" or theme.kind == "arcade" then
									stock = Build.neon(folder, "WindowStock", Vector3.new(0.6, tall * 0.7, 0.5), CFrame.new(at + Vector3.new(0, tall * 0.35, 0)), theme.accent:Lerp(Color3.new(1, 1, 1), dressRng:NextNumber(0, 0.5)))
								elseif theme.kind == "clocks" then
									stock = Build.block(folder, "WindowStock", Vector3.new(0.9, 0.9, 0.9), CFrame.new(at + Vector3.new(0, 0.45, 0)), theme.accent)
									stock.Shape = Enum.PartType.Ball
								elseif theme.kind == "mannequins" then
									stock = Build.block(folder, "WindowStock", Vector3.new(0.45, tall + 0.6, 0.35), CFrame.new(at + Vector3.new(0, (tall + 0.6) / 2, 0)), Color3.fromRGB(226, 220, 210))
								else
									stock = Build.block(folder, "WindowStock", Vector3.new(dressRng:NextNumber(0.6, 1.1), tall, 0.55), CFrame.new(at + Vector3.new(0, tall / 2, 0)) * CFrame.Angles(0, dressRng:NextNumber(-0.4, 0.4), 0), theme.accent:Lerp(theme.wall, dressRng:NextNumber(0, 0.7)))
								end
								stock.CanCollide = false
								stock.CanQuery = false
								stock.CastShadow = false
							end
						end
					end

					if theme then
						-- A mat in the store's colour across its doorway.
						local mat = Build.block(folder, "DoorMat", Vector3.new(w, 0.07, 3.4), Build.facing(mid + toCorridor * 2.4 + Vector3.new(0, 0.035, 0), toCorridor), theme.accent:Lerp(Color3.new(0, 0, 0), 0.45), Enum.Material.Fabric)
						mat.CanCollide = false
						mat.CanQuery = false
						mat.CastShadow = false
					end

					-- A small panel on the corridor side, beside the door.
					local function sidePanel(name: string, text: string, color: Color3): Part
						local pos = mid + toCorridor * 0.75 + f.RightVector * (w / 2 + 2.5) + Vector3.new(0, 5, 0)
						local panel = Build.block(folder, name, Vector3.new(2.6, 3.4, 0.4), Build.facing(pos, toCorridor), DARK)
						Build.label(panel, Enum.NormalId.Front, text, color, nil)
						Build.light(panel, color, 0.5, 8, false)
						return panel
					end

					if doorKind == "locked" then
						securityDoor = Build.block(folder, "SecurityDoor", Vector3.new(w, h, 0.6), f * CFrame.new(0, h / 2, 0), Color3.fromRGB(64, 70, 84), Enum.Material.Metal)
						local panel = sidePanel("Keypad", if uses("security") then "CODE" else "SHUT", Color3.fromRGB(120, 220, 255))
						local keypadPrompt = Build.prompt(panel, "Enter code", "Keypad", 0, 9)
						keypadPrompt.Enabled = uses("security")
						keypad = keypadPrompt
						keypadPos = panel.Position
					elseif doorKind == "bars" then
						local bars = Build.block(folder, "LostBars", Vector3.new(w, h, 0.6), f * CFrame.new(0, h / 2, 0), Color3.fromRGB(120, 120, 126), Enum.Material.DiamondPlate)
						bars.Transparency = 0.45
						local panel = sidePanel("ClaimDesk", "CLAIM", Color3.fromRGB(255, 200, 110))
						lostPrompt = Build.prompt(panel, "Claim lost shoppers", "Lost & Found", 3, 10)
					elseif doorKind == "exit" then
						local door = Build.block(folder, "ExitDoor", Vector3.new(w, h, 0.6), f * CFrame.new(0, h / 2, 0), Color3.fromRGB(110, 170, 190), Enum.Material.Glass)
						door.Transparency = 0.3
						exitDoor = door
						local face = if f.LookVector:Dot(toCorridor) > 0 then Enum.NormalId.Front else Enum.NormalId.Back
						exitLabel = Build.label(door, face, "LOCKED\n3 STAMPS REQUIRED", Color3.fromRGB(255, 255, 255), nil)
					end
				else
					local theme = themeOf(c) or themeOf(n)
					solidWall(folder, mid, alongX, if theme then theme.wall else WALL)
				end
			end
		end
	end

	---------------------------------------------------------------------------
	-- Security shutters (start open, tucked above the ceiling)
	---------------------------------------------------------------------------
	for _, g in layout.gates do
		local ax, az = Layout.center(g.ax, g.az)
		local bx, bz = Layout.center(g.bx, g.bz)
		local mid = Vector3.new((ax + bx) / 2, 0, (az + bz) / 2)
		local f = wallFrame(mid, g.az ~= g.bz)
		local closedCF = f * CFrame.new(0, H / 2, 0)
		local openCF = f * CFrame.new(0, H / 2 + H + 0.4, 0)
		local part = Build.block(folder, "Shutter", Vector3.new(CELL, H, 1.2), openCF, Color3.fromRGB(92, 96, 102), Enum.Material.DiamondPlate)
		shutters[g.edge] = { part = part, open = openCF, closed = closedCF }
	end

	---------------------------------------------------------------------------
	-- Corridors
	---------------------------------------------------------------------------
	for _, c in layout.corridors do
		local o = originOf(c)
		local isAtrium = c.key == layout.atrium
		local lit = isAtrium or rng:NextNumber() < 0.7
		local panel = Build.block(folder, "LightPanel", Vector3.new(8, 0.3, 8), CFrame.new(o + Vector3.new(0, H - 0.2, 0)), if lit then FLUORESCENT else DARK, if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic)
		panel.CanCollide = false
		local light = Build.light(panel, FLUORESCENT, if isAtrium then 1.3 else 0.9, if isAtrium then 44 else 34, true)
		light.Enabled = lit
		light:SetAttribute("Lit", lit)

		for i, corner in CORNERS do
			if isAtrium and i <= 2 then
				continue -- the directory and the returns cart stand here
			end
			if rng:NextNumber() < 0.35 then
				local p = o + corner * (15 / 13)
				local pick = rng:NextInteger(1, 3)
				if pick == 1 then
					Build.block(folder, "Planter", Vector3.new(4, 2, 4), CFrame.new(p + Vector3.new(0, 1, 0)), Color3.fromRGB(96, 72, 56))
					Build.block(folder, "Plant", Vector3.new(3, 4, 3), CFrame.new(p + Vector3.new(0, 4, 0)), Color3.fromRGB(52, 92, 58), Enum.Material.Grass)
				elseif pick == 2 then
					Build.block(folder, "Bench", Vector3.new(6, 0.6, 2), CFrame.new(p + Vector3.new(0, 1.6, 0)), Color3.fromRGB(104, 78, 58), Enum.Material.Wood)
					Build.block(folder, "BenchLeg", Vector3.new(0.6, 1.3, 2), CFrame.new(p + Vector3.new(-2.4, 0.65, 0)), DARK)
					Build.block(folder, "BenchLeg", Vector3.new(0.6, 1.3, 2), CFrame.new(p + Vector3.new(2.4, 0.65, 0)), DARK)
				else
					Build.block(folder, "Bin", Vector3.new(2, 3, 2), CFrame.new(p + Vector3.new(0, 1.5, 0)), Color3.fromRGB(70, 80, 78), Enum.Material.Metal)
				end
			end
		end
	end

	-- Hanging signs. They hang above head height and do not collide.
	local function hangingSign(name: string, pos: Vector3, alongX: boolean, width: number, text: string, color: Color3)
		local frame = CFrame.new(pos) * (if alongX then CFrame.new() else CFrame.Angles(0, math.rad(90), 0))
		local board = Build.block(folder, name, Vector3.new(width, 2.4, 0.4), frame, DARK)
		board.CanCollide = false
		Build.label(board, Enum.NormalId.Front, text, color, nil)
		Build.label(board, Enum.NormalId.Back, text, color, nil)
		for _, sign in { -1, 1 } do
			local rod = Build.block(folder, "SignRod", Vector3.new(0.15, H - pos.Y - 1.2, 0.15), frame * CFrame.new(sign * (width / 2 - 1), (H - pos.Y + 1.2) / 2, 0), DARK)
			rod.CanCollide = false
		end
	end
	do
		local directions = {
			"<-  FOOD COURT (MOVED)",
			"RESTROOMS  ->  ->  ->",
			"EXIT (NOT THIS ONE)",
			"LEVEL 2  (THERE IS NO LEVEL 2)",
			"YOU ARE HERE",
			"<-  PARKING  ->",
			"CUSTOMER SERVICE AHEAD",
			"ELEVATORS (DECORATIVE)",
		}
		Layout.shuffle(directions, rng :: any)
		local used = 0
		for _, c in layout.corridors do
			if c.x % 2 == 0 and c.z % 2 == 0 and c.key ~= layout.atrium then
				used += 1
				hangingSign("HangingSign", originOf(c) + Vector3.new(0, 12.6, 0), rng:NextNumber() < 0.5, 14, directions[used], Color3.fromRGB(200, 230, 210))
			end
		end

		-- The atrium's landmark: a four-sided sign under the brightest light.
		local a = originOf(layout.cells[layout.atrium])
		local pink = Color3.fromRGB(255, 120, 170)
		local cube = Build.block(folder, "AtriumSign", Vector3.new(11, 3, 11), CFrame.new(a + Vector3.new(0, 12.8, 0)), DARK)
		cube.CanCollide = false
		cube.CastShadow = false -- it hangs right under the atrium's lamp and would put the whole floor in shadow
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
			Build.label(cube, face, Config.GAME_NAME, pink, nil)
		end
		-- Clients turn the sign and its frame slowly (the "Turning" tag).
		CollectionService:AddTag(cube, "Turning")
		-- The mall's music comes from the sign: loud in the atrium, gone a few
		-- corridors away. It starts somewhere different every dream.
		if Config.Sounds.Muzak > 0 then
			local muzak = Instance.new("Sound")
			muzak.Name = "Muzak"
			muzak.SoundId = "rbxassetid://" .. tostring(Config.Sounds.Muzak)
			muzak.Looped = true
			muzak.Volume = Config.SOUND.muzakVolume
			muzak.PlaybackSpeed = Config.SOUND.muzakSpeed
			muzak.RollOffMode = Enum.RollOffMode.InverseTapered
			muzak.RollOffMinDistance = Config.SOUND.muzakNear
			muzak.RollOffMaxDistance = Config.SOUND.muzakFar
			muzak.TimePosition = dressRng:NextNumber(0, 120)
			muzak.Playing = true
			muzak.Parent = cube
		end
		-- A thin glowing frame under the sign (four bars, not a plate, so the sign stays readable from below).
		for _, way in { -1, 1 } do
			CollectionService:AddTag(Build.neon(folder, "AtriumTrim", Vector3.new(11.6, 0.25, 0.25), CFrame.new(a + Vector3.new(0, 11.2, way * 5.7)), pink), "Turning")
			CollectionService:AddTag(Build.neon(folder, "AtriumTrim", Vector3.new(0.25, 0.25, 11.6), CFrame.new(a + Vector3.new(way * 5.7, 11.2, 0)), pink), "Turning")
		end
	end

	-- Lost property for the bonus job, dropped in corridors away from the atrium.
	do
		local spots: { Layout.Cell } = {}
		for _, c in layout.corridors do
			if c.key ~= layout.atrium then
				table.insert(spots, c)
			end
		end
		Layout.shuffle(spots, rng :: any)
		for i, item in Config.LostItems do
			local corner = CORNERS[rng:NextInteger(1, #CORNERS)]
			local pos = originOf(spots[i]) + corner * (9 / 13) + Vector3.new(0, 0.9, 0)
			local part = Build.block(folder, "LostItem", Vector3.new(1.6, 1.6, 1.6), CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), item.color)
			part.CanCollide = false
			Build.light(part, item.color, 0.4, 7, false)
			local prompt = Build.prompt(part, "Pick up", item.name, 0, 8)
			table.insert(lostItems, { name = item.name, part = part, prompt = prompt })
		end

		-- A post with a light on top. Phones and time clocks are both built from it.
		local function station(name: string, pos: Vector3, color: Color3, action: string, object: string, hint: string): Station
			local post = Build.block(folder, name, Vector3.new(1.4, 6, 1.4), CFrame.new(pos + Vector3.new(0, 3, 0)), DARK, Enum.Material.Metal)
			local lamp = Build.block(folder, name .. "Light", Vector3.new(1.6, 0.8, 1.6), CFrame.new(pos + Vector3.new(0, 6.4, 0)), color)
			lamp.CanCollide = false
			local glow = Build.light(lamp, color, 1.2, 16, false)
			glow.Enabled = false
			local prompt = Build.prompt(post, action, object, 0, 9)
			return { part = post, light = lamp, prompt = prompt, hint = hint }
		end

		-- Pay phones go in corridor cells the lost property did not use.
		if uses("phones") then
			for i = #Config.LostItems + 1, #Config.LostItems + 6 do
				local c = spots[i]
				local near = "the atrium"
				for _, d in Layout.DIRS do
					local n = layout.cells[Layout.key(c.x + d[1], c.z + d[2])]
					local theme = if n then themeOf(n) else nil
					if theme then
						near = theme.name
						break
					elseif n and n.kind == "super" then
						near = Config.SUPERMARKET_NAME
					end
				end
				local corner = CORNERS[rng:NextInteger(1, #CORNERS)]
				local phone = station("Phone", originOf(c) + corner * (9 / 13), Color3.fromRGB(70, 60, 30), "Answer", "Pay phone", near)
				CollectionService:AddTag(phone.light, "PayPhone") -- clients ring the one whose Ringing attribute is set
				table.insert(phones, phone)
			end
		end

		-- Vending machines take the next corridor cells, backs to a corner, facing the middle.
		for i, item in Config.Vending do
			local c = spots[#Config.LostItems + 6 + i]
			local o = originOf(c)
			local corner = CORNERS[rng:NextInteger(1, #CORNERS)]
			local pos = o + corner * (9 / 13)
			local frame = CFrame.lookAt(pos + Vector3.new(0, 3.3, 0), Vector3.new(o.X, 3.3, o.Z))
			local body = Build.block(folder, "VendingMachine", Vector3.new(3.6, 6.6, 2.4), frame, DARK, Enum.Material.Metal)
			body:SetAttribute("Item", item.id)
			local front = Build.neon(folder, "VendingFront", Vector3.new(3, 4.4, 0.2), frame * CFrame.new(0, 0.7, -1.25), item.color)
			front.CanCollide = false
			Build.label(front, Enum.NormalId.Front, string.format("%s\n%s\n%d TOKENS", item.name, item.pitch, item.cost), Color3.fromRGB(16, 16, 18), nil)
			Build.light(front, item.color, 0.7, 12, false)
			local buy = Build.prompt(body, string.format("Buy (%d Mall Tokens)", item.cost), item.name, 0.5, 9)
			table.insert(vending, { item = item, part = body, prompt = buy })
		end

		-- Staff memos: sheets of paper on the floor of the next corridor cells.
		local sheets = table.clone(Config.Memos)
		Layout.shuffle(sheets, rng :: any)
		for i = 1, math.min(Config.MEMOS_PER_DREAM, #sheets) do
			local c = spots[#Config.LostItems + 6 + #Config.Vending + i]
			local corner = CORNERS[rng:NextInteger(1, #CORNERS)]
			local pos = originOf(c) + corner * (4 / 13) + Vector3.new(0, 0.12, 0)
			local sheet = Build.neon(folder, "Memo", Vector3.new(1.7, 0.08, 2.2), CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), Color3.fromRGB(240, 236, 220))
			sheet.CanCollide = false
			sheet:SetAttribute("Memo", sheets[i].id)
			Build.light(sheet, Color3.fromRGB(240, 236, 220), 0.5, 8, false)
			local read = Build.prompt(sheet, "Read", "Staff memo", 0, 8)
			table.insert(memos, { memo = sheets[i], part = sheet, prompt = read })
		end

		-- The arcade's token dispenser stands in a corridor, away from the arcade.
		if uses("arcade") then
			local c = spots[#Config.LostItems + 6 + #Config.Vending + Config.MEMOS_PER_DREAM + 1]
			local corner = CORNERS[rng:NextInteger(1, #CORNERS)]
			dispenserPos = originOf(c) + corner * (9 / 13)
			local unit = station("TokenDispenser", dispenserPos, Color3.fromRGB(255, 60, 200), "Take a token", "Arcade token dispenser", "")
			unit.light.Material = Enum.Material.Neon
			dispenser = unit.prompt
		end

		-- Loose change: coins on the floor near the middle of random corridor cells.
		for _ = 1, Config.COINS do
			local c = spots[rng:NextInteger(1, #spots)]
			local pos = originOf(c) + Vector3.new(rng:NextNumber(-7, 7), 0.15, rng:NextNumber(-7, 7))
			local coin = Build.neon(folder, "Coin", Vector3.new(0.9, 0.16, 0.9), CFrame.new(pos), Color3.fromRGB(255, 214, 70))
			coin.CanCollide = false
			table.insert(coins, coin)
		end

		-- The photo puzzle: lit photo booths in corners of the corridor cells nothing
		-- else was dealt, placed with a generator of their own.
		if uses("photos") and Config.PHOTOS.enabled then
			local photoRng = Random.new(seed + 4421)
			for i = 1, math.min(Config.PHOTOS.booths, #spots) do
				local o = originOf(spots[#spots - i + 1])
				local photoBooth = booth(folder, o + CORNERS[photoRng:NextInteger(1, #CORNERS)], o)
				local top = photoBooth.inside * CFrame.new(0, 6.1, -0.4)
				local sign = Build.neon(folder, "PhotoSign", Vector3.new(5.4, 1.4, 5.4), top, Color3.fromRGB(255, 236, 150))
				sign.CanCollide = false
				Build.label(sign, Enum.NormalId.Front, "PHOTOS", Color3.fromRGB(255, 236, 150), Color3.fromRGB(34, 26, 12))
				Build.light(sign, Color3.fromRGB(255, 236, 150), 1.4, 18, false).Name = "Glow"
				local flash = Instance.new("PointLight")
				flash.Name = "Flash"
				flash.Color = Color3.new(1, 1, 1)
				flash.Brightness = 12
				flash.Range = 30
				flash.Shadows = false
				flash.Enabled = false
				flash.Parent = sign
				photoBooth.sign = sign
				photoBooth.flash = flash
				table.insert(booths, photoBooth)
			end
		end

		-- Security cameras on corridor ceilings, more of them the further down. They
		-- draw from a generator of their own, so the rest of the mall is laid out
		-- the same with or without them.
		local wanted = math.min(Config.cameraCount(deep), #spots)
		if wanted > 0 then
			local camRng = Random.new(seed + 7919)
			local cells = table.clone(spots)
			Layout.shuffle(cells, camRng :: any)
			for i = 1, wanted do
				local base = originOf(cells[i])
				local yaw = camRng:NextInteger(0, 3) * math.pi / 2 + math.pi / 4
				local phase = camRng:NextNumber(0, 2 * math.pi)
				Build.block(folder, "CameraMount", Vector3.new(0.6, 1.4, 0.6), CFrame.new(base + Vector3.new(0, H - 0.7, 0)), DARK, Enum.Material.Metal).CanCollide = false
				-- Pitched so the middle of the light lands about half way out along its reach.
				local headAt = base + Vector3.new(0, H - 1.8, 0)
				local pitch = math.atan2(H - 1.8, Config.CAMERAS.range * 0.55)
				local head = Build.block(folder, "SecurityCamera", Vector3.new(1.1, 1.1, 2.2), CFrame.new(headAt) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(-pitch, 0, 0), DARK, Enum.Material.Metal)
				head.CanCollide = false
				head.CastShadow = false
				head:SetAttribute("Yaw", yaw)
				head:SetAttribute("Phase", phase)
				head:SetAttribute("Pitch", pitch)
				head:SetAttribute("RestUntil", 0)
				local light = Instance.new("SpotLight")
				light.Name = "Sweep"
				light.Face = Enum.NormalId.Front
				light.Color = Color3.fromRGB(255, 40, 40)
				light.Brightness = 6
				light.Range = 34
				light.Angle = Config.CAMERAS.lightAngle
				light.Shadows = false
				light.Parent = head
				CollectionService:AddTag(head, "SecurityCamera") -- clients swing the head; the server only does the sums
				table.insert(cameras, { head = head, light = light, base = base, yaw = yaw, phase = phase })
			end
		end

		-- Deep levels: one corridor cell is a hospital ward and one a school hallway.
		if deep >= Config.DEPTH.wingsAt then
			local wings = {
				{ name = "Hospital", sign = "WARD B" .. tostring(deep) .. "\nQUIET PLEASE", floor = Color3.fromRGB(214, 230, 224), material = Enum.Material.SmoothPlastic, accent = Color3.fromRGB(150, 230, 200) },
				{ name = "School", sign = "ROOM 104\nTEST IN PROGRESS", floor = Color3.fromRGB(176, 146, 100), material = Enum.Material.WoodPlanks, accent = Color3.fromRGB(255, 214, 110) },
			}
			-- Deeper still: an airport gate nobody has flown from in years, with the plants winning (Chloe's).
			if deep >= Config.DEPTH.terminalAt then
				table.insert(wings, { name = "Terminal", sign = "GATE C17\nDEPARTURES", floor = Color3.fromRGB(150, 140, 170), material = Enum.Material.Fabric, accent = Color3.fromRGB(120, 235, 200) })
			end
			-- Which sides of a corridor cell are solid wall (no opening, no door).
			local function wallSides(c: Layout.Cell): { Vector3 }
				local sides: { Vector3 } = {}
				for _, d in Layout.DIRS do
					local n = layout.cells[Layout.key(c.x + d[1], c.z + d[2])]
					if n == nil or (n.kind ~= "corridor" and not layout.doors[Layout.edge(c.x, c.z, c.x + d[1], c.z + d[2])]) then
						table.insert(sides, Vector3.new(d[1], 0, d[2]))
					end
				end
				return sides
			end
			-- The two wings take the corridor cells with the most wall to dress.
			-- Their props sit against the walls, clear of anything in the corners.
			local byWalls = table.clone(spots)
			table.sort(byWalls, function(a: Layout.Cell, b: Layout.Cell)
				local wa, wb = #wallSides(a), #wallSides(b)
				if wa ~= wb then
					return wa > wb
				end
				return a.key < b.key
			end)
			for i, wing in wings do
				local c = byWalls[i]
				if c then
					local o = originOf(c)
					local floor = Build.block(folder, wing.name .. "Floor", Vector3.new(CELL - 0.4, 0.06, CELL - 0.4), CFrame.new(o + Vector3.new(0, 0.03, 0)), wing.floor, wing.material)
					floor.CanCollide = false
					hangingSign(wing.name .. "Sign", o + Vector3.new(0, 12.6, 8), true, 14, wing.sign, wing.accent)
					for _, dir in wallSides(c) do
						do
							local tangent = Vector3.new(-dir.Z, 0, dir.X)
							local stripe = Build.block(folder, wing.name .. "Stripe", Vector3.new(30, 0.7, 0.2), Build.facing(o + dir * (HALF - 0.65) + Vector3.new(0, 4.2, 0), -dir), wing.accent)
							stripe.CanCollide = false
							if wing.name == "Terminal" then
								-- A row of gate seats, a departures board that has given up, and ivy up the wall.
								Build.block(folder, "GateSeats", Vector3.new(7, 1.6, 2.6), Build.facing(o + dir * (HALF - 2.2) + tangent * 3 + Vector3.new(0, 0.8, 0), -dir), Color3.fromRGB(96, 104, 160), Enum.Material.Fabric)
								local back = Build.block(folder, "GateSeatBack", Vector3.new(7, 2.2, 0.4), Build.facing(o + dir * (HALF - 1.1) + tangent * 3 + Vector3.new(0, 2.6, 0), -dir), Color3.fromRGB(80, 88, 140), Enum.Material.Fabric)
								back.CanCollide = false
								local board = Build.block(folder, "DeparturesBoard", Vector3.new(7, 4, 0.3), Build.facing(o + dir * (HALF - 0.7) - tangent * 9 + Vector3.new(0, 6.2, 0), -dir), DARK)
								board.CanCollide = false
								local times = Build.label(board, Enum.NormalId.Front, "DEPARTURES\nNOWHERE  ·  DELAYED\nYESTERDAY  ·  BOARDING\nHOME  ·  CANCELLED\nGATE C17  ·  NOW", Color3.fromRGB(255, 190, 70), nil)
								times.Font = Enum.Font.Code
								-- The gate has a lamp of its own, so it shows even where the corridor's light is out.
								local lamp = Build.neon(folder, "GateLamp", Vector3.new(4, 0.25, 0.8), Build.facing(o + dir * (HALF - 6) + Vector3.new(0, H - 0.3, 0), -dir), Color3.fromRGB(200, 255, 235))
								Build.light(lamp, Color3.fromRGB(200, 255, 235), 1, 23, false)
								-- Ivy: strands of leaf clumps hanging from the ceiling, each a little
								-- out of line with the last. Pale greens, so they still read as
								-- plants under the red and amber lights of the deep levels.
								for _, at in { -13, 8.5, 14 } do
									local drop = 1.2
									for _ = 1, 6 do
										local wide, tall = dressRng:NextNumber(0.8, 1.6), dressRng:NextNumber(1.1, 2.1)
										local sway = dressRng:NextNumber(-0.6, 0.6)
										local green = if dressRng:NextNumber() < 0.5 then Color3.fromRGB(128, 190, 112) else Color3.fromRGB(96, 158, 98)
										local clump = Build.block(folder, "IvyLeaf", Vector3.new(wide, tall, 0.25), Build.facing(o + dir * (HALF - 0.64) + tangent * (at + sway) + Vector3.new(0, H - drop, 0), -dir) * CFrame.Angles(0, 0, dressRng:NextNumber(-0.6, 0.6)), green, Enum.Material.Grass)
										clump.CanCollide = false
										clump.CanQuery = false
										clump.CastShadow = false
										drop += tall * dressRng:NextNumber(0.75, 1.05)
									end
								end
								local bush = Build.block(folder, "Overgrowth", Vector3.new(3, 3, 3), CFrame.new(o + dir * (HALF - 2) - tangent * 9 + Vector3.new(0, 1.3, 0)), Color3.fromRGB(120, 176, 96), Enum.Material.Grass)
								bush.Shape = Enum.PartType.Ball
								bush.CanCollide = false
							elseif wing.name == "School" then
								-- A row of lockers along the wall.
								for k = -3, 3 do
									local tint = if k % 2 == 0 then Color3.fromRGB(70, 110, 150) else Color3.fromRGB(150, 70, 70)
									Build.block(folder, "Locker", Vector3.new(1.9, 6.4, 1.4), Build.facing(o + dir * (HALF - 1.3) + tangent * (k * 2) + Vector3.new(0, 3.2, 0), -dir), tint, Enum.Material.Metal)
								end
							else
								-- A gurney and a drip stand against the wall.
								Build.block(folder, "Gurney", Vector3.new(7, 2.6, 3), Build.facing(o + dir * (HALF - 2.2) + tangent * 3 + Vector3.new(0, 1.3, 0), -dir), Color3.fromRGB(226, 232, 236), Enum.Material.SmoothPlastic)
								Build.block(folder, "DripStand", Vector3.new(0.3, 6.5, 0.3), CFrame.new(o + dir * (HALF - 2.2) - tangent * 2.5 + Vector3.new(0, 3.25, 0)), Color3.fromRGB(190, 196, 200), Enum.Material.Metal)
							end
						end
					end
				end
			end
		end

		-- Time clocks stand at the four corner junctions, so punching them all means crossing the mall.
		if uses("timeclock") then
			for _, key in { "2,2", "6,2", "2,6", "6,6" } do
				local corner = CORNERS[rng:NextInteger(1, #CORNERS)]
				table.insert(timeclocks, station("TimeClock", originOf(layout.cells[key]) + corner * (5.5 / 13), Color3.fromRGB(90, 60, 20), "Punch in", "Staff time clock", ""))
			end
		end
	end

	-- Atrium directory: shows the colour order for the security code.
	do
		local o = originOf(layout.cells[layout.atrium])
		local pos = o + Vector3.new(12, 4.5, 12)
		local kiosk = Build.block(folder, "Directory", Vector3.new(7, 9, 1.2), CFrame.lookAt(pos, o + Vector3.new(0, 4.5, 0)), DARK)
		Build.light(kiosk, Color3.fromRGB(255, 255, 255), 0.9, 16, false)
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 24
		gui.LightInfluence = 0
		gui.Parent = kiosk
		local title = Instance.new("TextLabel")
		title.Size = UDim2.fromScale(1, 0.36)
		title.BackgroundTransparency = 1
		title.Text = if uses("security") then "DIRECTORY\nTODAY'S SALE ORDER" else "DIRECTORY\nALL STORES CLOSED"
		title.TextColor3 = Color3.fromRGB(240, 236, 220)
		title.TextScaled = true
		title.Font = Enum.Font.GothamBold
		title.Parent = gui
		for slot, colorIndex in if uses("security") then order else {} do
			local swatch = Instance.new("TextLabel")
			swatch.Size = UDim2.fromScale(0.2, 0.26)
			swatch.Position = UDim2.fromScale(0.04 + (slot - 1) * 0.24, 0.42)
			swatch.BackgroundColor3 = Config.SaleColors[colorIndex].color
			swatch.BorderSizePixel = 0
			swatch.Text = tostring(slot)
			swatch.TextColor3 = Color3.fromRGB(10, 10, 10)
			swatch.TextScaled = true
			swatch.Font = Enum.Font.GothamBold
			swatch.Parent = gui
		end
		local footer = Instance.new("TextLabel")
		footer.Size = UDim2.fromScale(1, 0.2)
		footer.Position = UDim2.fromScale(0, 0.76)
		footer.BackgroundTransparency = 1
		footer.Text = if uses("security") then "find each sale tag\nenter at MALL SECURITY" else "thank you for shopping"
		footer.TextColor3 = Color3.fromRGB(160, 160, 150)
		footer.TextScaled = true
		footer.Font = Enum.Font.Gotham
		footer.Parent = gui
	end

	---------------------------------------------------------------------------
	-- Stores
	---------------------------------------------------------------------------
	local mapStore = rng:NextInteger(1, #layout.stores)
	for index, c in layout.stores do
		local theme = themes[c.theme]
		local o = originOf(c)

		local lit = rng:NextNumber() < 0.6
		local panel = Build.block(folder, "StoreLight", Vector3.new(6, 0.3, 6), CFrame.new(o + Vector3.new(0, H - 0.2, 0)), if lit then theme.accent else DARK, if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic)
		panel.CanCollide = false
		local light = Build.light(panel, theme.accent:Lerp(Color3.new(1, 1, 1), 0.5), 0.55, 28, true)
		light.Enabled = lit
		light:SetAttribute("Lit", lit)

		if theme.kind == "restroom" then
			restroomStalls(folder, o, freeWall(c), theme)
		else
			local rug = Build.block(folder, "Rug", Vector3.new(20, 0.1, 20), CFrame.new(o + Vector3.new(0, 0.05, 0)), theme.accent:Lerp(Color3.new(0, 0, 0), 0.6), Enum.Material.Fabric)
			rug.CanCollide = false
		end

		-- A torn piece of the dream map lies on the floor of one store.
		if index == mapStore and #Config.MapPieces > 0 then
			local piece = Config.MapPieces[rng:NextInteger(1, #Config.MapPieces)]
			local side = if rng:NextNumber() < 0.5 then Vector3.new(10, 0.12, 0) else Vector3.new(-10, 0.12, 0)
			local sheet = Build.neon(folder, "MapPiece", Vector3.new(2.4, 0.08, 2), CFrame.new(o + side) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), Color3.fromRGB(150, 205, 255))
			sheet.CanCollide = false
			sheet:SetAttribute("Piece", piece.id)
			Build.light(sheet, Color3.fromRGB(150, 205, 255), 0.5, 8, false)
			mapSheet = { piece = piece, part = sheet, prompt = Build.prompt(sheet, "Pick up", "Torn piece of a map", 0, 8) }
		end

		local slots = table.clone(CORNERS)
		Layout.shuffle(slots, rng :: any)
		local function take(): Vector3?
			return table.remove(slots)
		end

		-- Puzzle contents, spread over the shuffled store list.
		if index <= 4 and not uses("security") then
			-- no sale tag this dream; the corners below get ordinary fixtures
		elseif index <= 7 and index > 4 and not uses("fuses") then
			-- no fuse this dream
		elseif index <= 4 then
			local sale = Config.SaleColors[index]
			local dir = freeWall(c)
			local tag = Build.neon(folder, "SaleTag", Vector3.new(7, 5, 0.4), Build.facing(o + dir * (HALF - 0.8) + Vector3.new(0, 7, 0), -dir), sale.color)
			Build.label(tag, Enum.NormalId.Front, "SALE\n" .. tostring(digits[index]), Color3.fromRGB(12, 12, 12), nil)
			Build.light(tag, sale.color, 0.8, 14, false)
		elseif index <= 7 then
			local slot = take()
			if slot then
				table.insert(fuses, pickup(folder, o + slot, "Fuse", Color3.fromRGB(255, 214, 70)))
			end
		elseif index <= 12 then
			local slot = take()
			if slot then
				table.insert(batteries, pickup(folder, o + slot, "Battery", Color3.fromRGB(110, 255, 150)))
			end
		else
			local slot = take()
			if slot then
				table.insert(booths, booth(folder, o + slot, o))
			end
		end

		-- Fixtures fill whatever corners are left.
		local placed = 0
		while #slots > 0 do
			local slot = take() :: Vector3
			local pos = o + slot
			placed += 1
			local kind = theme.kind
			local needsGame = kind == "arcade" and uses("arcade") and #cabinets < 3
			if kind ~= "mannequins" and #slots == 0 and not needsGame and rng:NextNumber() < 0.35 then
				kind = "mannequins"
			end
			if kind == "lamps" then
				lamp(folder, pos, theme.accent)
				lamp(folder, pos + Vector3.new(3, 0, -2), theme.accent:Lerp(Color3.new(1, 1, 1), 0.4))
				lamp(folder, pos + Vector3.new(-2, 0, 3), theme.accent)
			elseif kind == "beds" then
				bed(folder, pos, theme.accent)
			elseif needsGame then
				table.insert(cabinets, arcadeGame(folder, pos, o, theme.accent, #cabinets + 1))
			elseif kind == "arcade" then
				arcadeCabinet(folder, pos, o, theme.accent)
			elseif kind == "mannequins" then
				-- A mannequin has two places to stand: its corner, and one step out of it.
				local model = mannequin(folder, CFrame.lookAt(pos, o))
				local spots = { CFrame.lookAt(pos, o), CFrame.lookAt(o + slot * 0.55, o) }
				table.insert(mannequins, { model = model, spots = spots, origin = o })
			elseif kind == "restroom" then
				sink(folder, pos, o)
			elseif kind == "booths" and placed <= 2 then
				table.insert(booths, booth(folder, pos, o))
			else
				displayTable(folder, pos, theme.accent, rng)
			end
		end

		-- Returns puzzle: three stores get a hatch low on a wall with no door.
		if uses("returns") and index > 7 and #hatches < 3 and theme.kind ~= "clocks" and theme.kind ~= "restroom" then
			local dir = freeWall(c)
			local hatch = Build.block(folder, "ReturnsHatch", Vector3.new(6, 3.4, 0.5), Build.facing(o + dir * (HALF - 0.8) + Vector3.new(0, 3, 0), -dir), DARK, Enum.Material.Metal)
			hatch.CanCollide = false
			hatch:SetAttribute("Store", theme.name)
			Build.label(hatch, Enum.NormalId.Front, "RETURNS\n" .. theme.name, theme.accent, nil)
			local glow = Build.light(hatch, theme.accent, 0.8, 12, false)
			local put = Build.prompt(hatch, "Put the parcel in", "Returns hatch", 0, 9)
			table.insert(hatches, { store = theme.name, part = hatch, light = glow, prompt = put, done = false })
		end

		if theme.kind == "clocks" then
			local dir = freeWall(c)
			local tangent = Vector3.new(-dir.Z, 0, dir.X)
			for i, offset in { -13, -7, 7, 13 } do
				local pos = o + dir * (HALF - 0.8) + tangent * offset + Vector3.new(0, 6 + (i % 2) * 3, 0)
				local clock = Build.block(folder, "Clock", Vector3.new(3.4, 2, 0.3), Build.facing(pos, -dir), DARK)
				clock.CanCollide = false
				local text = string.format("%d:%02d", rng:NextInteger(1, 12), rng:NextInteger(0, 59))
				Build.label(clock, Enum.NormalId.Front, text, Color3.fromRGB(255, 80, 70), nil)
			end
		end
	end

	---------------------------------------------------------------------------
	-- Maintenance room and the breaker box
	---------------------------------------------------------------------------
	local breaker: ProximityPrompt
	local breakerLabel: TextLabel
	do
		local c = layout.maint
		local o = originOf(c)
		local dir = freeWall(c)
		local box = Build.block(folder, "Breaker", Vector3.new(6, 7, 1), Build.facing(o + dir * (HALF - 1.1) + Vector3.new(0, 5, 0), -dir), Color3.fromRGB(70, 84, 72), Enum.Material.Metal)
		breakerLabel = Build.label(box, Enum.NormalId.Front, if uses("fuses") then "MAIN BREAKER\n0 / 3 FUSES" else "MAIN BREAKER\nLOCKED OUT", Color3.fromRGB(255, 214, 70), nil)
		breaker = Build.prompt(box, "Insert fuses", "Main breaker", 1, 10)
		breaker.Enabled = uses("fuses")
		local lightPart = Build.neon(folder, "WorkLight", Vector3.new(2, 0.3, 2), CFrame.new(o + Vector3.new(0, H - 0.2, 0)), Color3.fromRGB(255, 160, 80))
		Build.light(lightPart, Color3.fromRGB(255, 160, 80), 0.7, 30, true):SetAttribute("Lit", true)
		displayTable(folder, o + CORNERS[1], Color3.fromRGB(110, 110, 110), rng)
		displayTable(folder, o + CORNERS[4], Color3.fromRGB(110, 110, 110), rng)
	end

	---------------------------------------------------------------------------
	-- Security office (opened by the sale code)
	---------------------------------------------------------------------------
	local stampDesk: ProximityPrompt
	do
		local o = originOf(layout.cells[layout.securityKey])
		Build.block(folder, "Desk", Vector3.new(4, 3, 9), CFrame.new(o + Vector3.new(-9, 1.5, 0)), Color3.fromRGB(70, 60, 52), Enum.Material.Wood)
		local machine = Build.neon(folder, "StampMachine", Vector3.new(1.6, 1.4, 1.6), CFrame.new(o + Vector3.new(-9, 3.7, 0)), Color3.fromRGB(120, 220, 255))
		stampDesk = Build.prompt(machine, "Stamp loyalty card", "Security stamp", 0.5, 10)
		for row = 0, 1 do
			for col = -1, 1 do
				local pos = o + Vector3.new(-HALF + 0.8, 6 + row * 3.4, col * 5)
				local screen = Build.neon(folder, "Monitor", Vector3.new(4.4, 3, 0.3), Build.facing(pos, Vector3.new(1, 0, 0)), Color3.fromRGB(28, 44, 80))
				Build.label(screen, Enum.NormalId.Front, if (row + col) % 2 == 0 then "NO SIGNAL" else "CAM " .. tostring(rng:NextInteger(10, 99)), Color3.fromRGB(150, 190, 255), nil)
			end
		end
		local lightPart = Build.neon(folder, "OfficeLight", Vector3.new(2, 0.3, 2), CFrame.new(o + Vector3.new(0, H - 0.2, 0)), Color3.fromRGB(110, 150, 255))
		Build.light(lightPart, Color3.fromRGB(110, 150, 255), 0.7, 30, false)
	end

	---------------------------------------------------------------------------
	-- Lost and Found (where caught players wait)
	---------------------------------------------------------------------------
	local lostInside: Vector3
	local lostOutside: Vector3
	do
		local c = layout.cells[layout.lostKey]
		local o = originOf(c)
		lostInside = o
		lostOutside = o
		for _, d in Layout.DIRS do
			if layout.doors[Layout.edge(c.x, c.z, c.x + d[1], c.z + d[2])] then
				lostOutside = o + Vector3.new(d[1] * (CELL - 8), 0, d[2] * (CELL - 8))
			end
		end
		displayTable(folder, o + CORNERS[1], Color3.fromRGB(200, 170, 110), rng)
		displayTable(folder, o + CORNERS[2], Color3.fromRGB(200, 170, 110), rng)
		displayTable(folder, o + CORNERS[3], Color3.fromRGB(200, 170, 110), rng)
		local lightPart = Build.neon(folder, "LostLight", Vector3.new(2, 0.3, 2), CFrame.new(o + Vector3.new(0, H - 0.2, 0)), Color3.fromRGB(255, 200, 110))
		Build.light(lightPart, Color3.fromRGB(255, 200, 110), 0.8, 32, false)
	end

	---------------------------------------------------------------------------
	-- Exit vestibule
	---------------------------------------------------------------------------
	local exitTrigger: Part
	do
		local c = layout.cells[layout.exitKey]
		local o = originOf(c)
		local away = Vector3.new(0, 0, 1)
		for _, d in Layout.DIRS do
			if layout.doors[Layout.edge(c.x, c.z, c.x + d[1], c.z + d[2])] then
				away = Vector3.new(-d[1], 0, -d[2])
			end
		end
		exitTrigger = Build.neon(folder, "ExitLight", Vector3.new(16, 12, 1), Build.facing(o + away * (HALF - 1.5) + Vector3.new(0, 6, 0), -away), Color3.fromRGB(235, 245, 255))
		Build.label(exitTrigger, Enum.NormalId.Front, "WAKE UP", Color3.fromRGB(40, 60, 80), nil)
		Build.light(exitTrigger, Color3.fromRGB(235, 245, 255), 1.4, 40, false)
	end

	---------------------------------------------------------------------------
	-- Supermarket: x = 3..5, z = 0..1. Local coordinates run 0..120 by 0..80.
	---------------------------------------------------------------------------
	do
		local base = Vector3.new(2 * CELL, 0, 0)
		local function at(lx: number, y: number, lz: number): CFrame
			return CFrame.new(base + Vector3.new(lx, y, lz))
		end
		local white = Color3.fromRGB(232, 232, 226)

		for _, key in { "3,0", "4,0", "5,0", "3,1", "4,1", "5,1" } do
			local o = originOf(layout.cells[key])
			local panel = Build.neon(folder, "MarketLight", Vector3.new(10, 0.3, 10), CFrame.new(o + Vector3.new(0, H - 0.2, 0)), Color3.fromRGB(255, 255, 250))
			Build.light(panel, Color3.fromRGB(255, 255, 250), 1.4, 46, false)
		end

		-- Six gondolas. The aisles between them line up with the cell centres,
		-- which is where the Night Manager walks.
		local slots: { CFrame } = {}
		for _, gx in { 10, 30, 50, 70, 90, 110 } do
			Build.block(folder, "Gondola", Vector3.new(4, 6, 28), at(gx, 3, 40), white)
			for _, side in { -1, 1 } do
				for level = 0, 1 do
					for seg = 0, 2 do
						local hue = rng:NextNumber()
						Build.block(folder, "Stock", Vector3.new(0.9, 1.3, 8), at(gx + side * 2.45, 1.6 + level * 2.4, 31 + seg * 9), Color3.fromHSV(hue, 0.45, 0.85))
					end
				end
				for _, lz in { 31, 40, 49 } do
					table.insert(slots, at(gx + side * 1, 7.25, lz))
				end
			end
		end
		Layout.shuffle(slots, rng :: any)
		for i, item in Config.Groceries do
			local part = Build.block(folder, "Grocery", Vector3.new(1.6, 2.5, 1.6), slots[i], Color3.fromHSV(rng:NextNumber(), 0.7, 0.95))
			Build.label(part, Enum.NormalId.Left, item.name, Color3.fromRGB(15, 15, 15), nil)
			Build.label(part, Enum.NormalId.Right, item.name, Color3.fromRGB(15, 15, 15), nil)
			local prompt = Build.prompt(part, "Add to cart", item.name, 0, 10)
			prompt.Enabled = uses("groceries")
			table.insert(products, { name = item.name, label = item.label, part = part, prompt = prompt })
		end

		for i, label in { "ECHOES & SILENCE", "THINGS YOU FORGOT", "SEASONAL REGRET", "WATER, VARIOUS", "LEFT SOCKS" } do
			hangingSign("AisleSign", base + Vector3.new(i * 20, 12.6, 40), true, 10, "AISLE " .. tostring(i) .. "\n" .. label, Color3.fromRGB(255, 230, 120))
		end

		Build.block(folder, "Freezers", Vector3.new(112, 7, 3), at(60, 3.5, 2.5), Color3.fromRGB(208, 224, 234))
		local glow = Build.neon(folder, "FreezerGlow", Vector3.new(112, 0.4, 0.4), at(60, 6.6, 4.2), Color3.fromRGB(150, 230, 255))
		Build.light(glow, Color3.fromRGB(150, 230, 255), 0.6, 20, false)
		Build.block(folder, "WallShelf", Vector3.new(2, 6, 50), at(1.6, 3, 40), white)
		Build.block(folder, "WallShelf", Vector3.new(2, 6, 50), at(118.4, 3, 40), white)

		for _, rx in { 38, 82 } do
			Build.block(folder, "Checkout", Vector3.new(8, 3.5, 4), at(rx, 1.75, 70), Color3.fromRGB(96, 100, 110))
			local till = Build.neon(folder, "Register", Vector3.new(2, 1.5, 2), at(rx, 4.25, 70), Color3.fromRGB(120, 255, 150))
			local registerPrompt = Build.prompt(till, "Check out", "Register", 0.5, 10)
			registerPrompt.Enabled = uses("groceries")
			table.insert(registers, registerPrompt)
		end
	end

	assert(keypad and securityDoor and lostPrompt and exitDoor and exitLabel, "mall is missing a special room")
	assert(not uses("arcade") or (#cabinets == 3 and dispenser ~= nil), "mall is missing an arcade cabinet or the token dispenser")

	local spawn = originOf(layout.cells[layout.atrium])

	-- Returns puzzle: a cart in the atrium with one parcel for each hatch.
	local cartPos = spawn + Vector3.new(-12, 0, 12)
	if uses("returns") then
		assert(#hatches == 3, "mall is missing a returns hatch")
		Build.block(folder, "ReturnsCart", Vector3.new(7, 1.4, 3), CFrame.new(cartPos + Vector3.new(0, 1.3, 0)), Color3.fromRGB(120, 124, 132), Enum.Material.Metal)
		local board = Build.block(folder, "ReturnsSign", Vector3.new(7, 2.2, 0.3), CFrame.new(cartPos + Vector3.new(0, 5.4, 1.4)), DARK)
		board.CanCollide = false
		Build.label(board, Enum.NormalId.Front, "RETURNS\nput each one back", Color3.fromRGB(255, 214, 70), nil)
		Build.label(board, Enum.NormalId.Back, "RETURNS\nput each one back", Color3.fromRGB(255, 214, 70), nil)
		local shuffled = table.clone(hatches)
		Layout.shuffle(shuffled, rng :: any)
		for i, hatch in shuffled do
			local color = hatch.part:FindFirstChildOfClass("PointLight")
			local box = Build.block(folder, "Parcel", Vector3.new(1.7, 1.5, 1.7), CFrame.new(cartPos + Vector3.new((i - 2) * 2.2, 2.75, 0)), Color3.fromRGB(176, 136, 92), Enum.Material.Cardboard)
			box.CanCollide = false
			box:SetAttribute("Store", hatch.store)
			Build.label(box, Enum.NormalId.Top, hatch.store, Color3.fromRGB(20, 20, 20), nil)
			Build.label(box, Enum.NormalId.Front, hatch.store, Color3.fromRGB(20, 20, 20), nil)
			Build.label(box, Enum.NormalId.Back, hatch.store, Color3.fromRGB(20, 20, 20), nil)
			Build.light(box, if color then color.Color else Color3.new(1, 1, 1), 0.4, 6, false)
			local take = Build.prompt(box, "Pick up", "Parcel for " .. hatch.store, 0, 8)
			table.insert(parcels, { name = "parcel for " .. hatch.store, part = box, prompt = take, store = hatch.store })
		end
	end
	Decor.dress(folder, layout, seed, deep)

	-- Tag what Dream Soda shows through walls.
	for _, item in folder:GetChildren() do
		if item:IsA("BasePart") and table.find(Config.Findable, item.Name) then
			CollectionService:AddTag(item, "Findable")
		end
	end
	folder.Parent = workspace

	return {
		folder = folder,
		layout = layout,
		shutters = shutters,
		products = products,
		registers = registers,
		keypad = keypad,
		keypadPos = keypadPos,
		securityDoor = securityDoor,
		stampDesk = stampDesk,
		fuses = fuses,
		breaker = breaker,
		breakerLabel = breakerLabel,
		batteries = batteries,
		lostPrompt = lostPrompt,
		lostInside = lostInside,
		lostOutside = lostOutside,
		exitDoor = exitDoor,
		exitLabel = exitLabel,
		exitTrigger = exitTrigger,
		booths = booths,
		mannequins = mannequins,
		cameras = cameras,
		lostItems = lostItems,
		parcels = parcels,
		hatches = hatches,
		vending = vending,
		memos = memos,
		cabinets = cabinets,
		mapSheet = mapSheet,
		coins = coins,
		dispenser = dispenser,
		dispenserPos = dispenserPos,
		cartPos = cartPos,
		phones = phones,
		timeclocks = timeclocks,
		spawn = spawn,
		code = code,
	}
end

return Mall

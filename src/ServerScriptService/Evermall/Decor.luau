--!strict
-- Dressing for the corridors: floor inlays, wall trim, ceiling beams, and the
-- signs that should not be there (Chloe's idea). Everything here is for looks
-- only. Nothing collides, so none of it can block a path, and it draws from its
-- own random stream, so adding to it never changes where anything else goes.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Layout = require(Shared:WaitForChild("Layout"))
local Build = require(script.Parent:WaitForChild("Build"))

local Decor = {}

local CELL = Layout.CELL
local HALF = CELL / 2
local H = Config.WALL_HEIGHT

local TRIM = Color3.fromRGB(46, 44, 50)
local BEAM = Color3.fromRGB(28, 28, 32)
local TILE_DARK = Color3.fromRGB(122, 114, 104)
local BLACK = Color3.fromRGB(10, 10, 14)

-- Somewhere a sign can go: flat on a solid corridor wall, or hung from the
-- ceiling beam where two corridor tiles meet.
type Wall = { mid: Vector3, normal: Vector3, alongX: boolean, hung: boolean }

local function originOf(c: Layout.Cell): Vector3
	local wx, wz = Layout.center(c.x, c.z)
	return Vector3.new(wx, 0, wz)
end

local function quiet(part: BasePart): BasePart
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

-- A strip lying along the face of a wall, centred at height y.
local function strip(folder: Instance, name: string, wall: Wall, length: number, height: number, depth: number, y: number, color: Color3, material: Enum.Material?): Part
	local pos = wall.mid + wall.normal * (0.5 + depth / 2) + Vector3.new(0, y, 0)
	local frame = CFrame.new(pos) * (if wall.alongX then CFrame.new() else CFrame.Angles(0, math.rad(90), 0))
	local part = Build.block(folder, name, Vector3.new(length, height, depth), frame, color, material)
	quiet(part)
	return part
end

-- One sign that should not be there: mounted high on a corridor wall, or hung
-- under a beam and readable from both sides.
local function poster(folder: Instance, spot: Wall, sign: Config.Sign, upsideDown: boolean)
	local style = Config.SignStyles[sign.style] or Config.SignStyles.pink
	local pos = if spot.hung then spot.mid + Vector3.new(0, 12.6, 0) else spot.mid + spot.normal * 0.64 + Vector3.new(0, 10.4, 0)
	local frame = Build.facing(pos, spot.normal)
	if upsideDown then
		frame *= CFrame.Angles(0, 0, math.rad(180))
	end
	-- A glowing edge round a dark board, so the sign reads in an unlit corridor.
	quiet(Build.neon(folder, "PosterGlow", Vector3.new(9.5, 4.7, 0.08), frame, style.glow))
	local board = Build.block(folder, "Poster", Vector3.new(9, 4.2, 0.2), frame, style.board)
	quiet(board)
	local text = sign.text
	if sign.style == "terminal" then
		-- The same line, over and over.
		local line = "[" .. text .. "]"
		text = string.rep(line .. "\n", 3) .. line
	end
	for _, face in if spot.hung then { Enum.NormalId.Front, Enum.NormalId.Back } else { Enum.NormalId.Front } do
		-- The board's colour sits behind the text as part of the sign, so a pale
		-- sign with dark lettering still reads in a corridor with its lamp out.
		local label = Build.label(board, face, text, style.ink, style.board)
		label.Font = style.font
	end
	if spot.hung then
		for _, side in { -1, 1 } do
			quiet(Build.block(folder, "SignRod", Vector3.new(0.15, 0.7, 0.15), CFrame.new(pos + frame.RightVector * (side * 3.6) + Vector3.new(0, 2.4, 0)), BLACK))
		end
	end
end

-- The scrolling ticker by the atrium. Clients move the text (see the client's
-- "Ticker" tag); here it is one long line that starts off the board's right edge.
local function ticker(folder: Instance, pos: Vector3, facing: Vector3)
	local board = Build.block(folder, "Ticker", Vector3.new(22, 1.6, 0.5), Build.facing(pos, facing), BLACK)
	quiet(board)
	local message = table.concat(Config.Ticker, "      ///      ") .. "      ///      "
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Name = "Sign"
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 24
		gui.LightInfluence = 0
		gui.ClipsDescendants = true
		gui.Parent = board
		local label = Instance.new("TextLabel")
		label.Name = "Text"
		label.BackgroundTransparency = 1
		label.BorderSizePixel = 0
		label.Font = Enum.Font.Code
		label.TextSize = 30
		label.TextColor3 = Color3.fromRGB(255, 170, 40)
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Text = message
		-- Wide enough for the whole line at about 16 px a character.
		label.Size = UDim2.new(0, #message * 16, 1, 0)
		label.Position = UDim2.fromScale(1, 0)
		label:SetAttribute("Span", #message * 16)
		label:SetAttribute("Window", 22 * 24)
		label.Parent = gui
		CollectionService:AddTag(label, "Ticker")
	end
	for _, side in { -1, 1 } do
		local rod = Build.block(folder, "SignRod", Vector3.new(0.15, H - pos.Y - 0.8, 0.15), Build.facing(pos, facing) * CFrame.new(side * 10, (H - pos.Y + 0.8) / 2, 0), BLACK)
		quiet(rod)
	end
end

function Decor.dress(folder: Instance, layout: Layout.MallLayout, seed: number, depth: number)
	local rng = Random.new(seed + 7919)
	local look = Config.LOOK
	local atriumCell = layout.cells[layout.atrium]
	local walls: { Wall } = {}
	-- Shutters come down where corridor tiles meet, so nothing hangs there.
	local gated: { [string]: boolean } = {}
	for _, g in layout.gates do
		gated[g.edge] = true
	end

	for _, c in layout.corridors do
		local o = originOf(c)
		local isAtrium = c.key == layout.atrium
		local accent = if isAtrium then look.atriumAccent else look.corridorAccent

		-- Floor: a diamond inlay in the middle of every corridor tile, and dark
		-- joint lines between tiles, so the floor reads as tiled instead of poured.
		local turned = CFrame.new(o) * CFrame.Angles(0, math.rad(45), 0)
		local outer = quiet(Build.block(folder, "FloorInlay", Vector3.new(9, 0.06, 9), turned * CFrame.new(0, 0.03, 0), TILE_DARK, Enum.Material.Marble))
		outer.Reflectance = 0.12
		local inner = quiet(Build.block(folder, "FloorInlay", Vector3.new(4.5, 0.08, 4.5), turned * CFrame.new(0, 0.04, 0), accent:Lerp(TILE_DARK, 0.45), Enum.Material.Marble))
		inner.Reflectance = 0.2

		-- Where two corridor tiles meet: a dark joint in the floor and a beam on
		-- the ceiling, so the open floor reads as a grid of bays.
		for _, d in { { 1, 0 }, { 0, 1 } } do
			local neighbour = layout.cells[Layout.key(c.x + d[1], c.z + d[2])]
			if neighbour and neighbour.kind == "corridor" then
				local across = d[1] == 0
				local at = o + Vector3.new(d[1] * HALF, 0, d[2] * HALF)
				quiet(Build.block(folder, "FloorJoint", if across then Vector3.new(CELL, 0.05, 0.5) else Vector3.new(0.5, 0.05, CELL), CFrame.new(at + Vector3.new(0, 0.025, 0)), TILE_DARK))
				quiet(Build.block(folder, "CeilingBeam", if across then Vector3.new(CELL, 0.7, 1.8) else Vector3.new(1.8, 0.7, CELL), CFrame.new(at + Vector3.new(0, H - 0.35, 0)), BEAM))
				if not gated[Layout.edge(c.x, c.z, c.x + d[1], c.z + d[2])] then
					table.insert(walls, { mid = at, normal = Vector3.new(d[1], 0, d[2]), alongX = across, hung = true })
				end
			end
		end

		-- Solid walls round this tile get trim. A wall with a door in it is a
		-- storefront, which the mall builder dresses itself.
		for _, d in Layout.DIRS do
			local nx, nz = c.x + d[1], c.z + d[2]
			local neighbour = layout.cells[Layout.key(nx, nz)]
			local edge = Layout.edge(c.x, c.z, nx, nz)
			if (neighbour == nil or neighbour.kind ~= "corridor") and layout.doors[edge] == nil then
				local wall: Wall = {
					mid = o + Vector3.new(d[1] * HALF, 0, d[2] * HALF),
					normal = Vector3.new(-d[1], 0, -d[2]),
					alongX = d[2] ~= 0,
					hung = false,
				}
				table.insert(walls, wall)
				strip(folder, "Baseboard", wall, CELL - 1, 0.9, 0.25, 0.45, TRIM)
				strip(folder, "WallStripe", wall, CELL - 1, 0.35, 0.15, 4.2, accent:Lerp(TRIM, 0.35))
				-- A thin line of light where the wall meets the ceiling.
				local cove = strip(folder, "CoveLight", wall, CELL - 1, 0.2, 0.2, H - 0.6, accent, Enum.Material.Neon)
				cove.Transparency = look.coveTransparency
				-- A pilaster at each end, so a long wall is not one flat sheet.
				for _, way in { -1, 1 } do
					local along = if wall.alongX then Vector3.new(way * (HALF - 0.9), 0, 0) else Vector3.new(0, 0, way * (HALF - 0.9))
					local pos = wall.mid + wall.normal * 0.7 + along + Vector3.new(0, H / 2, 0)
					quiet(Build.block(folder, "Pilaster", if wall.alongX then Vector3.new(1.8, H, 0.4) else Vector3.new(0.4, H, 1.8), CFrame.new(pos), TRIM))
				end
			end
		end
	end

	-- Signs that should not be there: a few on the ground floor, more and
	-- stranger further down.
	local signs: { Config.Sign } = {}
	for _, sign in Config.Signs do
		if sign.depth <= depth then
			table.insert(signs, sign)
		end
	end
	Layout.shuffle(signs, rng :: any)
	local spots = table.clone(walls)
	Layout.shuffle(spots, rng :: any)
	for i = 1, math.min(#spots, #signs, look.signs + depth * look.signsPerLevel) do
		poster(folder, spots[i], signs[i], rng:NextNumber() < depth * look.upsideDownPerLevel)
	end

	-- A ticker in the first corridor tile off the atrium, facing it.
	for _, d in Layout.DIRS do
		local n = layout.cells[Layout.key(atriumCell.x + d[1], atriumCell.z + d[2])]
		if n and n.kind == "corridor" then
			local away = Vector3.new(d[1], 0, d[2])
			ticker(folder, originOf(n) + Vector3.new(0, 9.6, 0), -away)
			break
		end
	end

	-- A few tubes are on their way out (clients make them stutter), and dust
	-- drifts under some of the others.
	for _, item in folder:GetChildren() do
		if item.Name == "LightPanel" and item:IsA("BasePart") then
			local light = item:FindFirstChildOfClass("PointLight")
			if light == nil or light:GetAttribute("Lit") ~= true then
				continue
			end
			local away = (item.Position - originOf(atriumCell)) * Vector3.new(1, 0, 1)
			if away.Magnitude > 1 and rng:NextNumber() < look.faultyTubes then
				CollectionService:AddTag(light, "Faulty")
			elseif rng:NextNumber() < look.dust then
				local dust = Instance.new("ParticleEmitter")
				dust.Name = "Dust"
				dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
				dust.EmissionDirection = Enum.NormalId.Bottom
				dust.Rate = 5
				dust.Lifetime = NumberRange.new(7, 11)
				dust.Speed = NumberRange.new(0.5, 1.1)
				dust.SpreadAngle = Vector2.new(25, 25)
				dust.Size = NumberSequence.new(0.07) -- specks: any bigger and they read as snow
				dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.55), NumberSequenceKeypoint.new(0.8, 0.6), NumberSequenceKeypoint.new(1, 1) })
				dust.Color = ColorSequence.new(Color3.fromRGB(255, 244, 225))
				dust.LightEmission = 0.35
				dust.LightInfluence = 1
				dust.Rotation = NumberRange.new(0, 360)
				dust.Acceleration = Vector3.new(0, -0.04, 0)
				dust.Parent = item
				CollectionService:AddTag(dust, "Dust")
			end
		end
	end
end

return Decor

--!strict
-- The lobby: a parking lot outside the mall at night. Players spawn here, shop
-- here, and fall asleep here. It is built once and never regenerated.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Build = require(script.Parent:WaitForChild("Build"))

local Lobby = {}

export type Built = {
	spawn: Vector3,
	doors: ProximityPrompt,
	status: TextLabel,
	board: TextLabel,
	weekBoard: TextLabel,
}

function Lobby.build(): Built
	local c = Config.LOBBY_CENTER
	local folder = Instance.new("Folder")
	folder.Name = "ParkingLot"

	-- Night lighting for the whole experience. The mall is lit by its own lamps.
	Lighting.ClockTime = 0
	Lighting.Brightness = 0.4
	Lighting.Ambient = Config.LOOK.ambient
	Lighting.OutdoorAmbient = Color3.fromRGB(16, 18, 26)
	local look = Config.LOOK
	Lighting.FogColor = look.fogColor
	Lighting.FogStart = look.fogStart
	Lighting.FogEnd = look.fogEnd
	Lighting.GlobalShadows = true
	Lighting.EnvironmentDiffuseScale = 0
	Lighting.EnvironmentSpecularScale = 0

	-- Grading: neon blooms, and enough colour is left in for pink and teal to read.
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = look.bloom.intensity
	bloom.Size = look.bloom.size
	bloom.Threshold = look.bloom.threshold
	bloom.Parent = Lighting
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Saturation = look.grade.saturation
	grade.Contrast = look.grade.contrast
	grade.Brightness = look.grade.brightness
	grade.TintColor = look.grade.tint
	grade.Parent = Lighting

	local asphalt = Color3.fromRGB(34, 35, 40)
	Build.block(folder, "Asphalt", Vector3.new(240, 2, 160), CFrame.new(c + Vector3.new(0, -1, 0)), asphalt, Enum.Material.Asphalt)

	-- Parking bays and a few cars.
	for i = -5, 5 do
		Build.block(folder, "BayLine", Vector3.new(0.5, 0.1, 16), CFrame.new(c + Vector3.new(i * 12, 0.05, -40)), Color3.fromRGB(190, 190, 180))
	end
	local carColors = { Color3.fromRGB(110, 40, 40), Color3.fromRGB(50, 70, 110), Color3.fromRGB(150, 150, 140), Color3.fromRGB(40, 80, 60) }
	for i, bay in { -4, -1, 2, 4 } do
		local base = c + Vector3.new(bay * 12 + 6, 0, -40)
		Build.block(folder, "CarBody", Vector3.new(7, 2.4, 13), CFrame.new(base + Vector3.new(0, 2, 0)), carColors[i], Enum.Material.Metal)
		Build.block(folder, "CarCabin", Vector3.new(6.4, 2, 7), CFrame.new(base + Vector3.new(0, 4.2, 0.5)), Color3.fromRGB(20, 24, 30), Enum.Material.Glass)
	end

	-- Lamp posts. None stands on the centre line: that is the view from where
	-- players arrive to the sign and the doors.
	for _, x in { -84, -28, 28, 84 } do
		for _, z in { -55, -5 } do
			local base = c + Vector3.new(x, 0, z)
			Build.block(folder, "LampPost", Vector3.new(0.8, 22, 0.8), CFrame.new(base + Vector3.new(0, 11, 0)), Color3.fromRGB(50, 50, 54), Enum.Material.Metal)
			local head = Build.neon(folder, "LampHead", Vector3.new(4, 0.6, 2), CFrame.new(base + Vector3.new(0, 22, 0)), Color3.fromRGB(255, 190, 110))
			Build.light(head, Color3.fromRGB(255, 190, 110), 1.6, 60, false)
		end
	end

	-- The mall's front.
	local facadeZ = 40
	Build.block(folder, "Facade", Vector3.new(240, 44, 4), CFrame.new(c + Vector3.new(0, 22, facadeZ + 2)), Color3.fromRGB(150, 144, 134), Enum.Material.Concrete)
	local outward = Vector3.new(0, 0, -1)
	local sign = Build.block(folder, "MallSign", Vector3.new(90, 12, 0.6), Build.facing(c + Vector3.new(0, 32, facadeZ - 0.4), outward), Color3.fromRGB(18, 18, 22))
	local name = Build.label(sign, Enum.NormalId.Front, Config.GAME_NAME, Color3.fromRGB(255, 120, 170), nil)
	-- Scaled text stops growing at 100 px, so a sign this size needs fewer pixels
	-- per stud for the name to fill it.
	local nameGui = name.Parent
	if nameGui and nameGui:IsA("SurfaceGui") then
		nameGui.PixelsPerStud = 8
	end
	Build.light(sign, Color3.fromRGB(255, 120, 170), 1.2, 60, false)

	-- Neon on the front: a frame round the sign, a line along the roof, and a
	-- lit canopy over the doors, so the way in is the brightest thing in the lot.
	local pink = Config.LOOK.atriumAccent
	local teal = Config.LOOK.corridorAccent
	local face = c + Vector3.new(0, 0, facadeZ - 0.5)
	for _, way in { -1, 1 } do
		Build.neon(folder, "SignFrame", Vector3.new(92, 0.5, 0.4), CFrame.new(face + Vector3.new(0, 32 + way * 6.5, 0)), pink)
		Build.neon(folder, "SignFrame", Vector3.new(0.5, 13.5, 0.4), CFrame.new(face + Vector3.new(way * 45.75, 32, 0)), pink)
		Build.neon(folder, "DoorFrame", Vector3.new(0.4, 14.4, 0.4), CFrame.new(face + Vector3.new(way * 12.4, 7.2, 0)), teal)
	end
	Build.neon(folder, "DoorFrame", Vector3.new(25.2, 0.4, 0.4), CFrame.new(face + Vector3.new(0, 14.4, 0)), teal)
	Build.neon(folder, "Roofline", Vector3.new(236, 0.6, 0.4), CFrame.new(face + Vector3.new(0, 43.2, 0)), teal)
	local canopy = Build.block(folder, "Canopy", Vector3.new(36, 0.8, 9), CFrame.new(c + Vector3.new(0, 16, facadeZ - 4.5)), Color3.fromRGB(18, 18, 22))
	canopy.CanCollide = false
	Build.neon(folder, "CanopyEdge", Vector3.new(36.4, 0.3, 0.3), CFrame.new(c + Vector3.new(0, 15.8, facadeZ - 9.1)), pink)
	local glow = Build.neon(folder, "CanopyLight", Vector3.new(30, 0.2, 5), CFrame.new(c + Vector3.new(0, 15.5, facadeZ - 4.5)), Color3.fromRGB(235, 245, 255))
	Build.light(glow, Color3.fromRGB(210, 240, 255), 1.4, 40, false)

	local status = Build.block(folder, "StatusBoard", Vector3.new(44, 4, 0.6), Build.facing(c + Vector3.new(0, 19, facadeZ - 0.4), outward), Color3.fromRGB(18, 18, 22))
	local statusLabel = Build.label(status, Enum.NormalId.Front, "DOORS OPEN SOON", Color3.fromRGB(240, 236, 220), nil)

	local doors = Build.block(folder, "Doors", Vector3.new(24, 14, 0.8), Build.facing(c + Vector3.new(0, 7, facadeZ - 0.2), outward), Color3.fromRGB(120, 180, 200), Enum.Material.Glass)
	doors.Transparency = 0.35
	Build.light(doors, Color3.fromRGB(190, 230, 255), 1.2, 36, false)
	local prompt = Build.prompt(doors, "Fall asleep", "Join the dream in progress", 0.6, 16)
	prompt.Enabled = false

	local hint = Build.block(folder, "ShopHint", Vector3.new(20, 5, 0.6), Build.facing(c + Vector3.new(-34, 6, facadeZ - 0.4), outward), Color3.fromRGB(18, 18, 22))
	Build.label(hint, Enum.NormalId.Front, "MEMBER SERVICES\nopen SHOP (top right) or press B", Color3.fromRGB(255, 214, 70), nil)
	Build.light(hint, Color3.fromRGB(255, 214, 70), 0.8, 20, false)

	local how = Build.block(folder, "HowTo", Vector3.new(26, 9, 0.6), Build.facing(c + Vector3.new(38, 7, facadeZ - 0.4), outward), Color3.fromRGB(18, 18, 22))
	Build.label(
		how,
		Enum.NormalId.Front,
		"HOW TO WAKE UP\n1  Collect 3 loyalty stamps\n2  Reach the EXIT before closing\n3  Do not let the Night Manager help you\nF = flashlight",
		Color3.fromRGB(240, 236, 220),
		nil
	)
	Build.light(how, Color3.fromRGB(240, 236, 220), 0.7, 22, false)

	-- Global leaderboard.
	local boardTitle = Build.block(folder, "TopShoppersTitle", Vector3.new(30, 3, 0.6), Build.facing(c + Vector3.new(76, 15.5, facadeZ - 0.4), outward), Color3.fromRGB(18, 18, 22))
	Build.label(boardTitle, Enum.NormalId.Front, "MOST ESCAPES", Color3.fromRGB(255, 120, 170), nil)
	local boardPart = Build.block(folder, "TopShoppers", Vector3.new(30, 12, 0.6), Build.facing(c + Vector3.new(76, 8, facadeZ - 0.4), outward), Color3.fromRGB(18, 18, 22))
	local boardLabel = Build.label(boardPart, Enum.NormalId.Front, "Nobody has woken up yet.", Color3.fromRGB(240, 236, 220), nil)
	boardLabel.Font = Enum.Font.GothamMedium
	Build.light(boardPart, Color3.fromRGB(255, 120, 170), 0.7, 24, false)

	local spawnPos = c + Vector3.new(0, 0, -10)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Size = Vector3.new(24, 1, 16)
	spawn.CFrame = CFrame.new(spawnPos + Vector3.new(0, 0.5, 0))
	spawn.Parent = folder

	folder.Parent = workspace
	-- This week's deepest wake-ups, on the other side of the doors.
	local weekTitle = Build.block(folder, "DeepestTitle", Vector3.new(30, 3, 0.6), Build.facing(c + Vector3.new(-76, 15.5, facadeZ - 0.4), outward), Color3.fromRGB(18, 18, 22))
	Build.label(weekTitle, Enum.NormalId.Front, "DEEPEST THIS WEEK", Color3.fromRGB(70, 214, 200), nil)
	local weekPart = Build.block(folder, "Deepest", Vector3.new(30, 12, 0.6), Build.facing(c + Vector3.new(-76, 8, facadeZ - 0.4), outward), Color3.fromRGB(18, 18, 22))
	local weekLabel = Build.label(weekPart, Enum.NormalId.Front, "Nobody has woken up this week.", Color3.fromRGB(240, 236, 220), nil)
	weekLabel.Font = Enum.Font.GothamMedium
	Build.light(weekPart, Color3.fromRGB(70, 214, 200), 0.7, 24, false)
	return { spawn = spawnPos, doors = prompt, status = statusLabel, board = boardLabel, weekBoard = weekLabel }
end

return Lobby

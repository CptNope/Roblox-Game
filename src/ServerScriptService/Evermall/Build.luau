--!strict
-- Small helpers for building the world out of anchored parts.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Build = {}

function Build.block(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- A part that glows and never blocks movement.
function Build.neon(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3): Part
	local p = Build.block(parent, name, size, cf, color, Enum.Material.Neon)
	p.CanCollide = false
	p.CastShadow = false
	return p
end

-- Text on one face of a part. Returns the label so the text can change later.
function Build.label(part: BasePart, face: Enum.NormalId, text: string, textColor: Color3, bg: Color3?): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Sign"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 24
	gui.LightInfluence = 0
	gui.Brightness = 1
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BorderSizePixel = 0
	if bg then
		label.BackgroundColor3 = bg
		label.BackgroundTransparency = 0
	else
		label.BackgroundTransparency = 1
	end
	label.Text = text
	label.TextColor3 = textColor
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Parent = gui

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.04, 0)
	pad.PaddingRight = UDim.new(0.04, 0)
	pad.PaddingTop = UDim.new(0.08, 0)
	pad.PaddingBottom = UDim.new(0.08, 0)
	pad.Parent = label
	return label
end

function Build.prompt(part: BasePart, action: string, object: string, hold: number?, distance: number?): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = hold or 0
	prompt.MaxActivationDistance = distance or 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	return prompt
end

-- A point light. Lights tagged "MallLight" flicker on every client when the mall shifts.
function Build.light(part: BasePart, color: Color3, brightness: number, range: number, flickers: boolean?): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = brightness
	light.Range = range
	-- The big ceiling lights cast shadows, so walls stop their light instead of
	-- letting it leak into the next room. The part holding the lamp must not
	-- shadow it.
	light.Shadows = Config.LIGHT_SHADOWS and range >= 24
	if light.Shadows then
		part.CastShadow = false
	end
	light.Parent = part
	if flickers then
		CollectionService:AddTag(light, "MallLight")
	end
	return light
end

-- A frame whose Front face (the side a SurfaceGui on Enum.NormalId.Front shows on)
-- points along `normal`. Used for anything mounted on a wall.
function Build.facing(pos: Vector3, normal: Vector3): CFrame
	return CFrame.lookAt(pos, pos + normal)
end

return Build

--!strict
-- EVERMALL client: HUD, shop, keypad, flashlight input and screen effects.
-- The client never decides anything; it shows state the server replicates
-- through attributes and sends requests over the Net remote.

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SocialService = game:GetService("SocialService")
local SoundService = game:GetService("SoundService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local HudLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HudLayout"))
local Layout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Layout"))
local state = ReplicatedStorage:WaitForChild("GameState")
local net = ReplicatedStorage:WaitForChild("Net") :: RemoteEvent

local BG = Color3.fromRGB(14, 14, 18)
local INK = Color3.fromRGB(240, 236, 220)
local DIM = Color3.fromRGB(150, 148, 140)
local PINK = Color3.fromRGB(255, 120, 170)
local GOOD = Color3.fromRGB(120, 255, 150)
local BAD = Color3.fromRGB(255, 96, 96)
local GOLD = Color3.fromRGB(255, 214, 70)
local PALE = Color3.fromRGB(200, 220, 255)

-------------------------------------------------------------------------------
-- Built-in sound effects
-- Roblox ships a few sounds inside the client (rbxasset://sounds/...). Their
-- file extension has changed over the years, so each one is tried as .mp3,
-- .wav and .ogg and the first that loads is used. If none load, the effect is
-- simply silent.
-------------------------------------------------------------------------------
local BUILT_IN: { [string]: { string } } = {
	Click = { "switch", "clickfast", "button" },
	Chime = { "electronicpingshort" },
	Thump = { "bass" },
	Rumble = { "collide", "hit" },
	Take = { "snap", "Kerplunk" },
	Wake = { "victory" },
}
local sfx: { [string]: Sound } = {}
for effect, stems in BUILT_IN do
	task.spawn(function()
		for _, stem in stems do
			for _, extension in { ".mp3", ".wav", ".ogg" } do
				local sound = Instance.new("Sound")
				sound.Name = effect
				sound.SoundId = "rbxasset://sounds/" .. stem .. extension
				local loaded = false
				pcall(function()
					ContentProvider:PreloadAsync({ sound }, function(_: string, status: Enum.AssetFetchStatus)
						if status == Enum.AssetFetchStatus.Success then
							loaded = true
						end
					end)
				end)
				if loaded then
					sound.Parent = SoundService
					sfx[effect] = sound
					return
				end
				sound:Destroy()
			end
		end
	end)
end

local function play(effect: string, speed: number?, volume: number?)
	local sound = sfx[effect]
	if sound then
		sound.PlaybackSpeed = speed or 1
		sound.Volume = volume or 0.6
		sound:Play()
	end
end

-------------------------------------------------------------------------------
-- UI building blocks
-------------------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "EvermallHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 5
gui.Parent = player:WaitForChild("PlayerGui")

-- Everything the player sees sits on the stage. It normally fills the screen;
-- the Studio phone preview shrinks it to a phone's size (see the test panel).
local stage = Instance.new("Frame")
stage.Name = "Stage"
stage.Size = UDim2.fromScale(1, 1)
stage.BackgroundTransparency = 1
stage.BorderSizePixel = 0
stage.Parent = gui
local preview: { number }? = nil -- Studio phone preview: { width, height }

local scales: { UIScale } = {}

local function round(inst: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = inst
end

local function panel(parent: Instance, size: UDim2, pos: UDim2, anchor: Vector2, scaled: boolean): Frame
	local f = Instance.new("Frame")
	f.Size = size
	f.Position = pos
	f.AnchorPoint = anchor
	f.BackgroundColor3 = BG
	f.BackgroundTransparency = 0.18
	f.BorderSizePixel = 0
	round(f, 8)
	if scaled then
		local scale = Instance.new("UIScale")
		scale.Parent = f
		table.insert(scales, scale)
	end
	f.Parent = parent
	return f
end

local function text(parent: Instance, size: UDim2, pos: UDim2, str: string, px: number, color: Color3, align: Enum.TextXAlignment?): TextLabel
	local t = Instance.new("TextLabel")
	t.Size = size
	t.Position = pos
	t.BackgroundTransparency = 1
	t.Text = str
	t.TextSize = px
	t.TextColor3 = color
	t.Font = Enum.Font.GothamMedium
	t.TextXAlignment = align or Enum.TextXAlignment.Left
	t.TextYAlignment = Enum.TextYAlignment.Center
	t.TextWrapped = true
	t.Parent = parent
	return t
end

local function button(parent: Instance, size: UDim2, pos: UDim2, str: string, bg: Color3): TextButton
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = pos
	b.BackgroundColor3 = bg
	b.BorderSizePixel = 0
	b.Text = str
	b.TextSize = 15
	b.TextColor3 = Color3.fromRGB(12, 12, 14)
	b.Font = Enum.Font.GothamBold
	b.AutoButtonColor = true
	round(b, 6)
	b.MouseButton1Click:Connect(function()
		play("Click", 1.3, 0.3)
	end)
	b.Parent = parent
	return b
end

local function attr(inst: Instance, name: string): any
	return inst:GetAttribute(name)
end

-------------------------------------------------------------------------------
-- Screen effects (behind everything else)
-------------------------------------------------------------------------------
local tint = Instance.new("Frame")
tint.Name = "Fear"
tint.Size = UDim2.fromScale(1, 1)
tint.BackgroundColor3 = Color3.fromRGB(150, 0, 20)
tint.BackgroundTransparency = 1
tint.BorderSizePixel = 0
tint.Active = false
tint.Parent = stage

-------------------------------------------------------------------------------
-- HUD
-------------------------------------------------------------------------------
local top = panel(stage, UDim2.fromOffset(340, 84), UDim2.new(0.5, 0, 0, 14), Vector2.new(0.5, 0), true)
top.Name = "Top"
local phaseLabel = text(top, UDim2.new(1, 0, 0, 22), UDim2.fromOffset(0, 6), "PARKING LOT", 14, DIM, Enum.TextXAlignment.Center)
local clockLabel = text(top, UDim2.new(1, 0, 0, 34), UDim2.fromOffset(0, 27), "0:00", 30, INK, Enum.TextXAlignment.Center)
clockLabel.Font = Enum.Font.GothamBold
phaseLabel.Name = "Phase"
local tonightLabel = text(top, UDim2.new(1, 0, 0, 18), UDim2.fromOffset(0, 62), "", 12, PINK, Enum.TextXAlignment.Center)
tonightLabel.Name = "Tonight"
clockLabel.Name = "Clock"

-- Right-hand column: wallet on top, loyalty card under it. The left side of the
-- screen is left free for Roblox chat, and the default player list is hidden
-- because it would sit on top of this column.
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
end)
local side = Instance.new("Frame")
side.Name = "Side"
side.Size = UDim2.fromOffset(300, 430)
side.Position = UDim2.new(1, -14, 0, 66)
side.AnchorPoint = Vector2.new(1, 0)
side.BackgroundTransparency = 1
side.Parent = stage
local sideScale = Instance.new("UIScale")
sideScale.Parent = side
table.insert(scales, sideScale)

local card = panel(side, UDim2.new(1, 0, 0, 322), UDim2.fromOffset(0, 104), Vector2.new(0, 0), false)
card.Name = "Card"
text(card, UDim2.new(1, -24, 0, 22), UDim2.fromOffset(12, 8), "LOYALTY CARD", 14, PINK)
local stampBoxes: { Frame } = {}
local stampTexts: { TextLabel } = {}
for i = 1, 3 do
	local y = 36 + (i - 1) * 34
	local box = Instance.new("Frame")
	box.Size = UDim2.fromOffset(22, 22)
	box.Position = UDim2.fromOffset(12, y)
	box.BackgroundColor3 = Color3.fromRGB(40, 40, 46)
	box.BorderSizePixel = 0
	round(box, 4)
	box.Parent = card
	box.Name = "StampBox" .. tostring(i)
	stampBoxes[i] = box
	stampTexts[i] = text(card, UDim2.new(1, -56, 0, 30), UDim2.fromOffset(44, y - 4), "", 13, INK)
	stampTexts[i].Name = "StampText" .. tostring(i)
	-- Two lines must always fit: a line that runs long shrinks instead of being cut off.
	stampTexts[i].TextScaled = true
	local fit = Instance.new("UITextSizeConstraint")
	fit.MaxTextSize = 13
	fit.MinTextSize = 9
	fit.Parent = stampTexts[i]
end
local listTitle = text(card, UDim2.new(1, -24, 0, 20), UDim2.fromOffset(12, 142), "SHOPPING LIST", 14, PINK)
listTitle.Name = "ListTitle"
local listLabel = text(card, UDim2.new(1, -24, 0, 96), UDim2.fromOffset(12, 162), "", 13, INK)
listLabel.TextYAlignment = Enum.TextYAlignment.Top
listLabel.Name = "List"
local bonusLabel = text(card, UDim2.new(1, -24, 0, 52), UDim2.fromOffset(12, 262), "", 13, GOLD)
bonusLabel.TextYAlignment = Enum.TextYAlignment.Top
bonusLabel.Name = "Bonus"

-- Guide: one on-screen marker pointing at the nearest place a stamp is handed
-- in. On by default for a player's first few dreams; the button turns it off.
local guideChoice: boolean? = nil -- nil until the player presses the button
local guideButton = button(card, UDim2.fromOffset(96, 22), UDim2.new(1, -108, 0, 8), "GUIDE: ON", PALE)
guideButton.Name = "GuideButton"
guideButton.TextSize = 12
-- On a phone the card starts folded to its three stamps; this unfolds the
-- shopping list and the bonus line.
local cardOpen = false
local foldButton = button(card, UDim2.fromOffset(52, 22), UDim2.new(1, -166, 0, 8), "MORE", GOLD)
foldButton.Name = "FoldButton"
foldButton.TextSize = 12
foldButton.Visible = false
-- False while the card is folded: the shopping list and bonus line are hidden.
local cardDetails = true
local guideMarker = Instance.new("TextLabel")
guideMarker.Name = "Guide"
guideMarker.Size = UDim2.fromOffset(150, 40)
guideMarker.AnchorPoint = Vector2.new(0.5, 0.5)
guideMarker.BackgroundColor3 = BG
guideMarker.BackgroundTransparency = 0.25
guideMarker.BorderSizePixel = 0
guideMarker.TextColor3 = PALE
guideMarker.TextSize = 13
guideMarker.Font = Enum.Font.GothamBold
guideMarker.Visible = false
round(guideMarker, 6)
guideMarker.Parent = stage

local GUIDE_NAMES: { [string]: string } = {
	groceries = "REGISTER",
	security = "SECURITY",
	fuses = "BREAKER",
	phones = "PHONE",
	timeclock = "TIME CLOCK",
	returns = "RETURNS CART",
	photos = "PHOTO BOOTH",
	arcade = "ARCADE",
}
local function guideOn(): boolean
	if guideChoice ~= nil then
		return guideChoice
	end
	local dreams = player:GetAttribute("Dreams")
	return type(dreams) ~= "number" or dreams <= 3
end
guideButton.MouseButton1Click:Connect(function()
	guideChoice = not guideOn()
end)

local COVERING_PANELS = { "Shop", "Map", "Arcade", "Keypad", "Lost" }

-- Called every frame: keep the marker over its target, or pinned to the screen
-- edge in the target's direction when it is off screen or behind the camera.
local function updateGuide()
	local camera = workspace.CurrentCamera
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local on = guideOn()
	guideButton.Text = if on then "GUIDE: ON" else "GUIDE: OFF"
	if not (on and camera and root and root:IsA("BasePart") and player:GetAttribute("Status") == "Active" and state:GetAttribute("Phase") == "Dream") then
		guideMarker.Visible = false
		return
	end
	if preview then
		-- The marker follows the real screen, which the phone preview is not.
		guideMarker.Visible = false
		return
	end
	-- Not over a panel the player has opened.
	for _, panelName in COVERING_PANELS do
		local open = stage:FindFirstChild(panelName)
		if open and open:IsA("GuiObject") and open.Visible then
			guideMarker.Visible = false
			return
		end
	end
	local target: Vector3? = nil
	local name = ""
	local exit = state:GetAttribute("GuideExit")
	if typeof(exit) == "Vector3" then
		target = exit
		name = "EXIT"
	else
		local best = math.huge
		for i = 1, 3 do
			local pos = state:GetAttribute("Guide" .. tostring(i))
			local kind = state:GetAttribute("Obj" .. tostring(i))
			if typeof(pos) == "Vector3" and type(kind) == "string" then
				local distance = (pos - root.Position).Magnitude
				if distance < best then
					best = distance
					target = pos
					name = if kind == "arcade" and state:GetAttribute("ArcadeNeedsToken") == true then "ARCADE TOKENS" else GUIDE_NAMES[kind] or "STAMP"
				end
			end
		end
	end
	if not target then
		guideMarker.Visible = false
		return
	end
	local view = camera.ViewportSize
	local point, onScreen = camera:WorldToViewportPoint(target + Vector3.new(0, 5, 0))
	local x, y = point.X, point.Y
	if not onScreen or point.Z < 0 then
		-- Off screen: push the marker out to the edge along the direction to the target.
		local dx, dy = x - view.X / 2, y - view.Y / 2
		if point.Z < 0 then
			dx, dy = -dx, -dy
		end
		local length = math.max(math.sqrt(dx * dx + dy * dy), 1)
		x = view.X / 2 + dx / length * view.X * 0.42
		y = view.Y / 2 + dy / length * view.Y * 0.38
	end
	local markX: number = math.clamp(x, 90, view.X - 90)
	local markY: number = math.clamp(y, 110, view.Y - 90)
	-- Keep it off the wallet and loyalty card: slide it to their left edge.
	local sideLeft = view.X - 14 - side.Size.X.Offset * sideScale.Scale
	local sideBottom = side.Position.Y.Offset + side.Size.Y.Offset * sideScale.Scale
	if markX + 75 > sideLeft - 8 and markY - 20 < sideBottom + 8 then
		markX = math.max(90, sideLeft - 8 - 75)
	end
	guideMarker.Position = UDim2.fromOffset(markX, markY)
	guideMarker.Text = string.format("%s\n%d studs", name, math.floor((target - root.Position).Magnitude))
	guideMarker.Visible = true
end

local wallet = panel(side, UDim2.new(1, 0, 0, 96), UDim2.fromOffset(0, 0), Vector2.new(0, 0), false)
local tokensLabel = text(wallet, UDim2.new(1, -24, 0, 22), UDim2.fromOffset(12, 8), "0 Mall Tokens", 15, GOLD)
local revivesLabel = text(wallet, UDim2.new(1, -24, 0, 20), UDim2.fromOffset(12, 30), "0 Wake-Up Tokens", 13, INK)
local shopButton = button(wallet, UDim2.new(0.62, -16, 0, 30), UDim2.fromOffset(12, 56), "SHOP  [B]", PINK)
local mapButton = button(wallet, UDim2.new(0.38, -12, 0, 30), UDim2.new(0.62, 0, 0, 56), "MAP  [M]", PALE)
mapButton.Name = "MapButton"
-- Jump scares (Chloe's idea): only there with a scare in the pocket and a teammate in the dream.
local scareButton = button(wallet, UDim2.new(0.28, -8, 0, 30), UDim2.new(0.72, 0, 0, 56), "SCARE", Color3.fromRGB(255, 150, 90))
scareButton.Name = "ScareButton"
scareButton.Visible = false
scareButton.TextSize = 12
-- Out in the lot the same slot holds INVITE, which opens Roblox's own invite window.
local inviteButton = button(wallet, UDim2.new(0.28, -8, 0, 30), UDim2.new(0.72, 0, 0, 56), "INVITE", Color3.fromRGB(120, 200, 255))
inviteButton.Name = "InviteButton"
inviteButton.Visible = false
inviteButton.TextSize = 12
local walletButtonY, walletButtonHeight = 56, 30
-- Shop and map share the row; the scare or invite button takes a slice of it when it shows.
local function placeWalletButtons()
	local three = scareButton.Visible or inviteButton.Visible
	shopButton.Position = UDim2.fromOffset(12, walletButtonY)
	shopButton.Size = UDim2.new(if three then 0.42 else 0.62, -16, 0, walletButtonHeight)
	mapButton.Position = UDim2.new(if three then 0.42 else 0.62, 0, 0, walletButtonY)
	mapButton.Size = UDim2.new(if three then 0.28 else 0.38, if three then -4 else -12, 0, walletButtonHeight)
	scareButton.Position = UDim2.new(0.7, 0, 0, walletButtonY)
	scareButton.Size = UDim2.new(0.3, -12, 0, walletButtonHeight)
	inviteButton.Position = scareButton.Position
	inviteButton.Size = scareButton.Size
end
wallet.Name = "Wallet"
tokensLabel.Name = "Tokens"
revivesLabel.Name = "Revives"
shopButton.Name = "ShopButton"

local power = panel(stage, UDim2.fromOffset(260, 86), UDim2.new(0.5, 0, 1, -18), Vector2.new(0.5, 1), true)
local flashButton = button(power, UDim2.fromOffset(110, 34), UDim2.fromOffset(10, 10), "LIGHT  [F]", INK)
power.Name = "Power"
flashButton.Name = "FlashButton"
local batteryBack = Instance.new("Frame")
batteryBack.Size = UDim2.fromOffset(118, 14)
batteryBack.Position = UDim2.fromOffset(132, 26)
batteryBack.BackgroundColor3 = Color3.fromRGB(40, 40, 46)
batteryBack.BorderSizePixel = 0
round(batteryBack, 4)
batteryBack.Parent = power
local batteryFill = Instance.new("Frame")
batteryFill.Size = UDim2.fromScale(1, 1)
batteryFill.BackgroundColor3 = GOOD
batteryFill.BorderSizePixel = 0
round(batteryFill, 4)
batteryFill.Name = "BatteryFill"
batteryFill.Parent = batteryBack
local batteryLabel = text(power, UDim2.fromOffset(118, 16), UDim2.fromOffset(132, 7), "BATTERY", 11, DIM)
-- Running: hold Shift, or the button (it toggles, for touch screens).
local runButton = button(power, UDim2.fromOffset(110, 28), UDim2.fromOffset(10, 50), "RUN  [Shift]", INK)
runButton.Name = "RunButton"
runButton.TextSize = 13
local staminaBack = Instance.new("Frame")
staminaBack.Name = "StaminaBack"
staminaBack.Size = UDim2.fromOffset(118, 10)
staminaBack.Position = UDim2.fromOffset(132, 66)
staminaBack.BackgroundColor3 = Color3.fromRGB(40, 40, 46)
staminaBack.BorderSizePixel = 0
round(staminaBack, 4)
staminaBack.Parent = power
local staminaFill = Instance.new("Frame")
staminaFill.Size = UDim2.fromScale(1, 1)
staminaFill.BackgroundColor3 = GOLD
staminaFill.BorderSizePixel = 0
round(staminaFill, 4)
staminaFill.Name = "StaminaFill"
staminaFill.Parent = staminaBack
local staminaLabel = text(power, UDim2.fromOffset(118, 16), UDim2.fromOffset(132, 48), "STAMINA", 11, DIM)
local wantRun = false
local function setRun(on: boolean)
	if wantRun ~= on then
		wantRun = on
		net:FireServer("Sprint", on)
	end
end
runButton.MouseButton1Click:Connect(function()
	setRun(not wantRun)
end)
-- Touch screens: two round buttons beside Roblox's jump button, sized for a
-- thumb. The small buttons in the power panel are hidden there.
local function touchButton(name: string, label: string): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Text = label
	b.TextSize = 13
	b.Font = Enum.Font.GothamBold
	b.TextColor3 = Color3.fromRGB(12, 12, 14)
	b.BackgroundColor3 = INK
	b.BackgroundTransparency = 0.15
	b.BorderSizePixel = 0
	b.AutoButtonColor = true
	b.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = b
	b.Parent = stage
	return b
end
local touchLight = touchButton("TouchLight", "LIGHT")
local touchRun = touchButton("TouchRun", "RUN")
local touchCall = touchButton("TouchCall", "CALL")
touchCall.BackgroundColor3 = GOLD
touchCall.MouseButton1Click:Connect(function()
	net:FireServer("Call")
end)
touchLight.MouseButton1Click:Connect(function()
	net:FireServer("Flash")
end)
touchRun.MouseButton1Click:Connect(function()
	setRun(not wantRun)
end)
UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.ButtonL3 then
		setRun(false)
	end
end)

-- Toasts
local toasts = Instance.new("Frame")
toasts.Name = "Toasts"
toasts.Size = UDim2.fromOffset(560, 220)
toasts.Position = UDim2.new(0.5, 0, 0, 110)
toasts.AnchorPoint = Vector2.new(0.5, 0)
toasts.BackgroundTransparency = 1
toasts.ZIndex = 40 -- above the shop and other panels, below the fade
toasts.Parent = stage
do
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 6)
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = toasts
	local scale = Instance.new("UIScale")
	scale.Parent = toasts
	table.insert(scales, scale)
end
local toastCount = 0

local function showToast(str: string, tone: string?)
	toastCount += 1
	local color = INK
	if tone == "good" then
		color = GOOD
	elseif tone == "bad" then
		color = BAD
	elseif tone == "pa" then
		color = PALE
	elseif tone == "tip" then
		color = GOLD
	end
	local t = Instance.new("TextLabel")
	t.LayoutOrder = toastCount
	t.Size = UDim2.new(1, 0, 0, 0)
	t.AutomaticSize = Enum.AutomaticSize.Y
	t.BackgroundColor3 = BG
	t.BackgroundTransparency = 0.15
	t.BorderSizePixel = 0
	t.Text = if tone == "pa" then "PA: " .. str else str
	t.TextSize = 16
	t.TextColor3 = color
	t.Font = if tone == "pa" then Enum.Font.Gotham else Enum.Font.GothamMedium
	t.TextWrapped = true
	round(t, 6)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 12)
	pad.Parent = t
	t.Parent = toasts

	local showing: { TextLabel } = {}
	for _, child in toasts:GetChildren() do
		if child:IsA("TextLabel") then
			table.insert(showing, child)
		end
	end
	table.sort(showing, function(a: TextLabel, b: TextLabel)
		return a.LayoutOrder < b.LayoutOrder
	end)
	while #showing > 4 do
		local oldest = table.remove(showing, 1)
		if oldest then
			oldest:Destroy()
		end
	end

	task.delay(5.5, function()
		if t.Parent then
			local tween = TweenService:Create(t, TweenInfo.new(0.6), { TextTransparency = 1, BackgroundTransparency = 1 })
			tween:Play()
			tween.Completed:Wait()
			t:Destroy()
		end
	end)
end

-- Lost & Found panel
local lostPanel = panel(stage, UDim2.fromOffset(440, 128), UDim2.new(0.5, 0, 1, -86), Vector2.new(0.5, 1), true)
lostPanel.Visible = false
local lostText = text(lostPanel, UDim2.new(1, -24, 0, 62), UDim2.fromOffset(12, 8), "", 14, INK, Enum.TextXAlignment.Center)
local reviveButton = button(lostPanel, UDim2.fromOffset(204, 34), UDim2.fromOffset(12, 82), "USE WAKE-UP TOKEN", GOOD)
local moreButton = button(lostPanel, UDim2.fromOffset(106, 34), UDim2.fromOffset(222, 82), "GET TOKENS", GOLD)
local watchButton = button(lostPanel, UDim2.fromOffset(94, 34), UDim2.fromOffset(334, 82), "WATCH", PALE)
watchButton.Name = "WatchButton"
reviveButton.TextSize = 13
moreButton.TextSize = 13

-- Watching teammates while waiting in Lost & Found.
local watching: Player? = nil
local watchIndex = 0
local function setWatching(target: Player?)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	watching = target
	local character = if target then target.Character else player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid then
		camera.CameraSubject = humanoid
	end
end
lostPanel.Name = "Lost"
lostText.Name = "LostText"
reviveButton.Name = "ReviveButton"
moreButton.Name = "MoreButton"

-------------------------------------------------------------------------------
-- Shop
-------------------------------------------------------------------------------
local shop = panel(stage, UDim2.fromOffset(580, 460), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), true)
shop.Name = "Shop"
shop.Visible = false
shop.BackgroundTransparency = 0.04
text(shop, UDim2.new(1, -330, 0, 30), UDim2.fromOffset(16, 10), "MEMBER SERVICES", 18, PINK).Font = Enum.Font.GothamBold
local closeShop = button(shop, UDim2.fromOffset(34, 30), UDim2.new(1, -46, 0, 10), "X", INK)

-- Promo codes
local codeBox = Instance.new("TextBox")
codeBox.Name = "Code"
codeBox.Size = UDim2.fromOffset(150, 30)
codeBox.Position = UDim2.new(1, -306, 0, 10)
codeBox.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
codeBox.BorderSizePixel = 0
codeBox.PlaceholderText = "promo code"
codeBox.Text = ""
codeBox.TextSize = 14
codeBox.TextColor3 = INK
codeBox.Font = Enum.Font.GothamMedium
codeBox.ClearTextOnFocus = false
round(codeBox, 6)
codeBox.Parent = shop
local redeemButton = button(shop, UDim2.fromOffset(92, 30), UDim2.new(1, -148, 0, 10), "REDEEM", GOLD)
redeemButton.Name = "Redeem"
redeemButton.MouseButton1Click:Connect(function()
	if #codeBox.Text > 0 and #codeBox.Text <= 40 then
		net:FireServer("Promo", codeBox.Text)
		codeBox.Text = ""
	end
end)
local shopList = Instance.new("ScrollingFrame")
shopList.Size = UDim2.new(1, -24, 1, -94)
shopList.Position = UDim2.fromOffset(12, 84)
shopList.BackgroundTransparency = 1
shopList.BorderSizePixel = 0
shopList.ScrollBarThickness = 6
shopList.AutomaticCanvasSize = Enum.AutomaticSize.Y
shopList.CanvasSize = UDim2.new(0, 0, 0, 0)
shopList.Name = "Items"
shopList.Parent = shop
do
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 6)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = shopList
end

local function ownedSet(): { [string]: boolean }
	local raw = attr(player, "Owned")
	if type(raw) == "string" then
		local ok, decoded = pcall(function()
			return HttpService:JSONDecode(raw)
		end)
		if ok and type(decoded) == "table" then
			return decoded
		end
	end
	return {}
end

-- The shop's tabs. Every row is built on each rebuild and carries the tab it
-- belongs to; the tab in front decides which are shown. "ALL" shows in every tab.
local SHOP_TABS = { "EARN", "STORE", "SHIFT", "LOOKS" }
local shopTab = "EARN"
local showShopTab: (name: string) -> ()
do
	local tabButtons: { [string]: TextButton } = {}
	showShopTab = function(name: string)
		shopTab = name
		for id, b in tabButtons do
			b.BackgroundColor3 = if id == name then PINK else Color3.fromRGB(40, 40, 48)
			b.TextColor3 = if id == name then Color3.fromRGB(12, 12, 14) else INK
		end
		for _, child in shopList:GetChildren() do
			if child:IsA("GuiObject") then
				local tab = child:GetAttribute("Tab")
				child.Visible = tab == "ALL" or tab == name
			end
		end
		shopList.CanvasPosition = Vector2.new(0, 0)
	end
	for i, name in SHOP_TABS do
		local b = button(shop, UDim2.new(0.25, -10.5, 0, 28), UDim2.new((i - 1) * 0.25, 12 - (i - 1) * 4.5, 0, 48), name, PINK)
		b.Name = "Tab" .. name
		b.TextSize = 13
		tabButtons[name] = b
		b.MouseButton1Click:Connect(function()
			showShopTab(name)
		end)
	end
	showShopTab(shopTab)
end

local function rebuildShop()
	for _, child in shopList:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local order = 0
	local tabNow = "EARN"
	local function tab(name: string)
		tabNow = name
	end
	local owned = ownedSet()
	local tokens = attr(player, "Tokens")
	local balance: number = if type(tokens) == "number" then tokens else 0
	local dealDay = attr(player, "DealDay")
	local deal: Config.Deal? = if Config.DEAL.enabled then Config.deal(owned, if type(dealDay) == "number" then dealDay else nil) else nil

	local function heading(str: string)
		order += 1
		local h = text(shopList, UDim2.new(1, -8, 0, 26), UDim2.new(), str, 13, DIM)
		h.LayoutOrder = order
		h:SetAttribute("Tab", tabNow)
		h.Visible = tabNow == "ALL" or tabNow == shopTab
	end
	local function row(name: string, detail: string, action: string, color: Color3, enabled: boolean, onClick: () -> ())
		order += 1
		local f = Instance.new("Frame")
		f.Name = name
		f.LayoutOrder = order
		f.Size = UDim2.new(1, -8, 0, 46)
		f.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
		f.BorderSizePixel = 0
		f:SetAttribute("Tab", tabNow)
		f.Visible = tabNow == "ALL" or tabNow == shopTab
		round(f, 6)
		f.Parent = shopList
		text(f, UDim2.new(1, -170, 0, 22), UDim2.fromOffset(12, 3), name, 15, INK)
		local under = text(f, UDim2.new(1, -170, 0, 18), UDim2.fromOffset(12, 24), detail, 12, DIM)
		under.Name = "Detail"
		local b = button(f, UDim2.fromOffset(140, 32), UDim2.new(1, -150, 0, 7), action, color)
		b.Name = "Action"
		if enabled then
			b.MouseButton1Click:Connect(onClick)
		else
			b.AutoButtonColor = false
			b.BackgroundTransparency = 0.6
		end
	end

	-- The elevator: after a dream nobody woke from, the level can be bought back.
	local holdDepth = attr(state, "HoldDepth")
	local holdCost = attr(state, "HoldCost")
	if type(holdDepth) == "number" and holdDepth > 0 and type(holdCost) == "number" then
		tab("ALL")
		heading("THE ELEVATOR  ·  nobody woke up, so it is going back to the ground floor")
		row("Hold the elevator", string.format("Next dream on %s again  ·  one payment for everyone", Config.levelName(holdDepth)), string.format("HOLD  %d", holdCost), GOLD, balance >= holdCost, function()
			net:FireServer("HoldElevator")
		end)
	end

	-- Staff training, until every step is done.
	if Config.TRAINING.enabled then
		local raw = attr(player, "Training")
		local have = if type(raw) == "string" then string.split(raw, ",") else {}
		local left = 0
		for _, step in Config.TRAINING.steps do
			if not table.find(have, step.id) then
				left += 1
			end
		end
		if left > 0 then
			tab("EARN")
			heading(string.format("STAFF TRAINING  ·  do all %d inside the mall for %d Mall Tokens and a title", #Config.TRAINING.steps, Config.TRAINING.bonus))
			for _, step in Config.TRAINING.steps do
				local done = table.find(have, step.id) ~= nil
				row(step.text, string.format("%d Mall Tokens", step.tokens), if done then "DONE" else "TO DO", if done then GOOD else DIM, false, function() end)
			end
		end
	end

	-- Payday: the next pay packet for time in the game today.
	if Config.PAYDAY.enabled then
		local claimed = attr(player, "PayClaimed")
		local paid: number = if type(claimed) == "number" then claimed else 0
		local packets = Config.PAYDAY.packets
		local due = packets[paid + 1]
		tab("EARN")
		heading("PAYDAY  ·  paid for your time in the game today, in the lot or in a dream")
		if due then
			row(
				string.format("Pay packet %d of %d", paid + 1, #packets),
				string.format("At %d minutes today: %d Mall Tokens%s", due.minutes, due.tokens, if due.revives > 0 then " and a Wake-Up Token" else ""),
				"ON THE CLOCK",
				DIM,
				false,
				function() end
			)
		else
			row("Pay packets", "Today's pay is all collected. Back on the clock tomorrow.", "PAID", GOOD, false, function() end)
		end
	end

	local tasks = attr(player, "Tasks")
	if type(tasks) == "string" and tasks ~= "" then
		tab("EARN")
		heading("TODAY'S SHIFT TASKS  ·  paid the moment you finish one")
		for _, entry in string.split(tasks, ";") do
			local fields = string.split(entry, "|")
			if #fields == 5 then
				local done = fields[5] == "1"
				row(fields[1], string.format("%s of %s  ·  %s Mall Tokens", fields[2], fields[3], fields[4]), if done then "DONE" else "IN PROGRESS", if done then GOOD else DIM, false, function() end)
			end
		end
	end

	-- The Rewards Club: where the player stands, what the next tier pays, and the Gold Card.
	if Config.SEASON.enabled then
		local season = Config.SEASON
		local tierNow = attr(player, "SeasonTier")
		local intoNow = attr(player, "SeasonInto")
		local tier: number = if type(tierNow) == "number" then tierNow else 0
		local into: number = if type(intoNow) == "number" then intoNow else 0
		local gold = attr(player, "SeasonGold") == true
		tab("EARN")
		heading(string.format("REWARDS CLUB  ·  SEASON %d: %s  ·  climb it by playing", season.id, season.name))
		if tier >= season.tiers then
			row(string.format("Rewards Club tier %d of %d", tier, season.tiers), "Season complete. Every reward on your row is yours.", "COMPLETE", GOOD, false, function() end)
		else
			row(string.format("Rewards Club tier %d of %d", tier, season.tiers), string.format("%d of %d Club Points to tier %d", into, season.perTier, tier + 1), string.format("TIER %d", tier), DIM, false, function() end)
			row("Next free reward", string.format("Tier %d: %s", tier + 1, Config.seasonRewardText(Config.seasonReward(tier + 1, false))), "FREE", GOOD, false, function() end)
			row("Next Gold reward", string.format("Tier %d: %s", tier + 1, Config.seasonRewardText(Config.seasonReward(tier + 1, true))), if gold then "YOURS" else "GOLD ROW", GOLD, false, function() end)
		end
		local card = Config.Products.GoldCard
		row(card.name, card.desc or "Robux", if gold then "OWNED" elseif card.id > 0 then "BUY" else "SOON", GOLD, card.id > 0 and not gold, function()
			net:FireServer("Product", "GoldCard")
		end)
	end

	-- Today's deal: one thing marked down, once a day.
	if deal then
		tab("STORE")
		if deal.sold then
			heading("TODAY'S DEAL  ·  one a day")
			row("Deal: sold", string.format("You have had today's. The next one is put out in %s.", Config.dealEnds(deal.left)), "SOLD", DIM, false, function() end)
		else
			local dealId = deal.id
			heading(string.format("TODAY'S DEAL  ·  %d%% off  ·  ends in %s", Config.DEAL.off, Config.dealEnds(deal.left)))
			row("Deal: " .. deal.name, string.format("%d Mall Tokens  ·  was %d", deal.cost, deal.was), string.format("BUY  %d", deal.cost), GOLD, balance >= deal.cost, function()
				net:FireServer("Deal", dealId)
			end)
		end
	end
	if attr(player, "Starter") ~= true then
		local pack = Config.Products.StarterPack
		tab("STORE")
		heading("WELCOME PACK  ·  one per shopper")
		row(pack.name, pack.desc or "Robux", if pack.id > 0 then "BUY" else "SOON", GOOD, pack.id > 0, function()
			net:FireServer("Product", "StarterPack")
		end)
	end

	tab("STORE")
	heading("WAKE-UP TOKENS  ·  get back up when the Night Manager finds you")
	row("1 Wake-Up Token", string.format("%d Mall Tokens", Config.REVIVE_TOKEN_COST), "BUY WITH TOKENS", GOLD, balance >= Config.REVIVE_TOKEN_COST, function()
		net:FireServer("ReviveTokens")
	end)
	for _, key in Config.ProductOrder do
		local product = Config.Products[key]
		if product and product.revives > 0 then
			row(product.name, "Robux", if product.id > 0 then "BUY" else "SOON", GOOD, product.id > 0, function()
				net:FireServer("Product", key)
			end)
		end
	end

	do
		-- Wake Everyone: a charge in the pocket is used, otherwise it is bought first.
		local wake = Config.Products.WakeEveryone
		local chargesNow = attr(player, "WakeAll")
		local charges: number = if type(chargesNow) == "number" then chargesNow else 0
		row(wake.name, if charges > 0 then string.format("You have %d  ·  brings back everyone at Lost & Found", charges) else wake.desc or "Robux", if charges > 0 then "USE" elseif wake.id > 0 then "BUY" else "SOON", GOOD, charges > 0 or wake.id > 0, function()
			net:FireServer("WakeAll")
		end)
	end

	if Config.SCARE.enabled then
		local pocket = attr(player, "Scares")
		local off = attr(player, "ScaresOff") == true
		tab("STORE")
		heading("JUMP SCARES  ·  make a teammate in your dream jump")
		row("1 Jump Scare", string.format("%d Mall Tokens  ·  you have %d", Config.SCARE.cost, if type(pocket) == "number" then pocket else 0), "BUY WITH TOKENS", GOLD, balance >= Config.SCARE.cost, function()
			net:FireServer("ScareBuy")
		end)
		row("Scares from teammates", if off then "Off: nobody can scare you" else "On: a face and a sound, nothing else", if off then "TURN ON" else "TURN OFF", if off then GOOD else DIM, true, function()
			net:FireServer("ScareToggle")
		end)
	end

	tab("STORE")
	heading("MALL TOKENS  ·  spend on beams and titles")
	for _, key in Config.ProductOrder do
		local product = Config.Products[key]
		if product and product.tokens > 0 then
			row(product.name, "Robux", if product.id > 0 then "BUY" else "SOON", GOOD, product.id > 0, function()
				net:FireServer("Product", key)
			end)
		end
	end

	tab("STORE")
	heading("PASSES  ·  yours forever")
	for _, key in Config.PassOrder do
		local pass = Config.Passes[key]
		if pass then
			local has = attr(player, key) == true
			local label = if has then "OWNED" elseif pass.id > 0 then "BUY" else "SOON"
			row(pass.name, pass.desc, label, PINK, pass.id > 0 and not has, function()
				net:FireServer("Pass", key)
			end)
		end
	end

	local function cosmetic(id: string, name: string, cost: number, need: number, equipped: boolean, limited: string?)
		if owned[id] then
			row(name, if equipped then "In use" else "Owned", if equipped then "EQUIPPED" else "EQUIP", INK, not equipped, function()
				net:FireServer("Equip", id)
			end)
		elseif cost == -1 then
			row(name, "Lifetime Member pass", "PASS ONLY", PINK, false, function() end)
		elseif cost == -2 then
			row(name, string.format("Earned: escape %d time%s", need, if need == 1 then "" else "s"), "EARNED", DIM, false, function() end)
		elseif cost == -3 then
			row(name, "Rewards Club reward", "CLUB", GOLD, false, function() end)
		elseif cost == -4 then
			row(name, "Comes in the Welcome Pack", "PACK", GOOD, false, function() end)
		elseif cost == -5 then
			row(name, "Reward for finishing a collection", "SET", GOOD, false, function() end)
		elseif cost == -6 then
			row(name, "Wake up from the last floor, level B5", "ENDING", PINK, false, function() end)
		elseif cost == -7 then
			row(name, "Finish staff training", "TRAINING", GOOD, false, function() end)
		elseif cost == -8 then
			row(name, "Scratch card prize", "LUCKY", GOLD, false, function() end)
		elseif cost == -9 then
			local awards = attr(player, "Awards")
			row(name, string.format("Be Employee of the Night %d times (%d so far)", need, if type(awards) == "number" then awards else 0), "AWARD", GOLD, false, function() end)
		elseif deal and deal.id == id then
			-- Today's deal is marked down here too, and bought as the deal.
			row(name, string.format("Today's deal  ·  %d Mall Tokens  ·  was %d", deal.cost, deal.was), "BUY", GOLD, balance >= deal.cost, function()
				net:FireServer("Deal", id)
			end)
		else
			row(name, if limited then string.format("%s  ·  %d Mall Tokens", limited, cost) else string.format("%d Mall Tokens", cost), "BUY", GOLD, balance >= cost, function()
				net:FireServer("Buy", id)
			end)
		end
	end
	-- This week: the featured special and the cosmetic on sale until the week turns.
	if Config.WEEKLY.enabled then
		local week = Config.weekly()
		local days = string.format("%d day%s left", week.daysLeft, if week.daysLeft == 1 then "" else "s")
		tab("LOOKS")
		heading("THIS WEEK  ·  " .. days)
		for _, m in Config.Modifiers do
			if m.id == week.special then
				row("Featured: " .. m.name, string.format("Comes up more often. +%d%% Club Points in that dream.", math.floor((Config.WEEKLY.points - 1) * 100 + 0.5)), "FEATURED", PINK, false, function() end)
			end
		end
		for _, list in { Config.Beams, Config.Titles, Config.Trails } :: { any } do
			for _, entry in list do
				if entry.week == week.slot and not owned[entry.id] then
					cosmetic(entry.id, entry.name, entry.cost, 0, false, "This week only  ·  " .. days)
				end
			end
		end
	end

	-- Collections: how far along each set is and what is still missing.
	if Config.COLLECTIONS_ENABLED then
		-- Sent as "id=entry|entry;id=entry".
		local have: { [string]: { [string]: boolean } } = {}
		local raw = attr(player, "Collected")
		if type(raw) == "string" then
			for _, part in string.split(raw, ";") do
				local cut = string.find(part, "=", 1, true)
				if cut then
					local set: { [string]: boolean } = {}
					for _, entry in string.split(string.sub(part, cut + 1), "|") do
						set[entry] = true
					end
					have[string.sub(part, 1, cut - 1)] = set
				end
			end
		end
		tab("EARN")
		heading("COLLECTIONS  ·  finish a set for its reward")
		for _, collection in Config.Collections do
			local set = have[collection.id] or {}
			local count = 0
			local missing: string? = nil
			for _, entry in collection.entries do
				if set[entry] then
					count += 1
				elseif not missing then
					missing = entry
				end
			end
			local done = count == #collection.entries
			row(collection.name, if done then "Complete. " .. Config.cosmeticName(collection.item) .. " is yours." else string.format("Still missing: %s  ·  set pays %d + %s", missing or "", collection.tokens, Config.cosmeticName(collection.item)), if done then "COMPLETE" else string.format("%d / %d", count, #collection.entries), if done then GOOD else DIM, false, function() end)
		end
	end

	-- Sitting out: stay in the lot when the doors open.
	if Config.SITOUT.enabled and attr(player, "Status") == "Lobby" then
		local out = attr(player, "SitOut") == true
		tab("SHIFT")
		heading("TAKING A BREAK  ·  stay out here when the doors open")
		row("Sit this one out", if out then "You are staying in the lot. Walk through the doors to join in." else "Shop, change jobs or wait for a friend. No dream is missed for good.", if out then "JOIN IN" else "SIT OUT", if out then GOOD else INK, true, function()
			net:FireServer("SitOut")
		end)
	end
	if Config.NIGHTSHIFT.enabled then
		local signed = attr(player, "NightShift") == true
		tab("SHIFT")
		heading("THE NIGHT SHIFT  ·  be the one they hide from")
		row("Assistant Night Manager", string.format("Hunt in the next dream. %d Mall Tokens if you get the shift. Needs %d players.", Config.NIGHTSHIFT.cost, Config.NIGHTSHIFT.minPlayers), if signed then "SIGNED UP" else "SIGN UP", PINK, signed or balance >= Config.NIGHTSHIFT.cost, function()
			net:FireServer("NightShift")
		end)
	end
	-- Private servers: the host picks tonight's special for everyone.
	if Config.HOST.enabled then
		local picked = attr(state, "HostSpecial")
		local showing: string = if type(picked) == "string" and picked ~= "" then picked else "The usual draw"
		if attr(player, "Host") == true then
			tab("SHIFT")
			heading("PRIVATE SERVER  ·  you are the host")
			row("Tonight's special", showing .. "  ·  for everyone, from the next dream", "CHANGE", PINK, true, function()
				net:FireServer("HostSpecial")
			end)
		elseif Config.HOST.advertise then
			tab("SHIFT")
			heading("PRIVATE SERVERS  ·  from the game's page")
			row("Host your own mall", "On a private server the owner picks tonight's special.", "HOST PICKS", DIM, false, function() end)
		end
	end
	if Config.JOB.enabled then
		tab("SHIFT")
		heading("JOBS  ·  one perk each  ·  picked in the parking lot")
		for _, job in Config.Jobs do
			local inUse = attr(player, "Job") == job.id
			if owned[job.id] then
				row(job.name, job.perk, if inUse then "ON THE JOB" else "TAKE JOB", INK, not inUse, function()
					net:FireServer("Equip", job.id)
				end)
			else
				row(job.name, job.perk, string.format("BUY  %d", job.cost), GOLD, balance >= job.cost, function()
					net:FireServer("Buy", job.id)
				end)
			end
		end
	end
	-- A weekly cosmetic is listed with the others only once it is owned; while
	-- it is on sale it has a row of its own under THIS WEEK, above.
	local function listed(entry: any): boolean
		return entry.week == nil or owned[entry.id] == true
	end
	tab("LOOKS")
	heading("FLASHLIGHT BEAMS")
	for _, beam in Config.Beams do
		if listed(beam) then
			cosmetic(beam.id, beam.name, beam.cost, 0, attr(player, "Beam") == beam.id)
		end
	end
	tab("LOOKS")
	heading("TITLES  ·  shown over your head")
	for _, title in Config.Titles do
		if listed(title) then
			cosmetic(title.id, title.name, title.cost, title.need, attr(player, "Title") == title.id)
		end
	end
	tab("LOOKS")
	heading("TRAILS  ·  everyone in the mall sees these")
	for _, trail in Config.Trails do
		if listed(trail) then
			cosmetic(trail.id, trail.name, trail.cost, 0, attr(player, "Trail") == trail.id)
		end
	end
	-- Scratch cards: every prize and how often it comes up.
	if Config.SCRATCH.enabled then
		tab("EARN")
		heading(string.format("SCRATCH CARDS  ·  free with every wake-up  ·  drawn twice from %s down", Config.levelName(Config.SCRATCH.luckyFrom)))
		for _, prize in Config.SCRATCH.prizes do
			local odds = if prize.odds % 10 == 0 then string.format("%d%%", prize.odds // 10) else string.format("%.1f%%", prize.odds / 10)
			row(prize.text, if prize.item then string.format("%s of cards  ·  %d Mall Tokens if you own it", odds, prize.tokens) else odds .. " of cards", "PRIZE", DIM, false, function() end)
		end
	end
end

local function toggleShop(open: boolean?, onTab: string?)
	local show = if open == nil then not shop.Visible else open
	shop.Visible = show
	if show then
		if onTab then
			showShopTab(onTab)
		end
		rebuildShop()
	end
end
shopButton.MouseButton1Click:Connect(function()
	toggleShop(nil)
end)
closeShop.MouseButton1Click:Connect(function()
	toggleShop(false)
end)
moreButton.MouseButton1Click:Connect(function()
	toggleShop(true)
end)
reviveButton.MouseButton1Click:Connect(function()
	net:FireServer("Revive")
end)
watchButton.MouseButton1Click:Connect(function()
	local options: { Player } = {}
	for _, other in Players:GetPlayers() do
		if other ~= player and attr(other, "Status") == "Active" and other.Character then
			table.insert(options, other)
		end
	end
	if #options == 0 then
		setWatching(nil)
		showToast("Nobody is left in the mall to watch.", nil)
		return
	end
	watchIndex = watchIndex % #options + 1
	setWatching(options[watchIndex])
	showToast("Watching " .. options[watchIndex].DisplayName .. ". Press WATCH again for the next player.", nil)
end)

-------------------------------------------------------------------------------
-- Keypad
-------------------------------------------------------------------------------
-- Arcade mini-games (Chloe's). The server starts and ends games and says which
-- one a cabinet runs; while one is open its sound covers the heartbeat.
--   sweep and claw: a marker runs along a bar; stop it inside the target.
--   react: a lamp turns green after a wait; press before it goes out, not before it comes on.
local arcade: Frame
local arcadeOpen = false
local arcadePress: () -> ()
local updateArcade: () -> ()
local showArcade: (info: any) -> ()
do
	arcade = panel(stage, UDim2.fromOffset(340, 150), UDim2.new(0.5, 0, 1, -170), Vector2.new(0.5, 1), true)
	arcade.Name = "Arcade"
	arcade.Visible = false
	local arcadeTitle = text(arcade, UDim2.new(1, -24, 0, 22), UDim2.fromOffset(12, 8), "HIGH SCORE", 14, PINK, Enum.TextXAlignment.Center)
	arcadeTitle.Name = "Title"
	local arcadeBar = Instance.new("Frame")
	arcadeBar.Name = "Bar"
	arcadeBar.Size = UDim2.new(1, -24, 0, 26)
	arcadeBar.Position = UDim2.fromOffset(12, 42)
	arcadeBar.BackgroundColor3 = Color3.fromRGB(34, 34, 44)
	arcadeBar.BorderSizePixel = 0
	arcadeBar.Parent = arcade
	local arcadeZoneFrame = Instance.new("TextLabel")
	arcadeZoneFrame.Name = "Zone"
	arcadeZoneFrame.Size = UDim2.fromScale(0.2, 1)
	arcadeZoneFrame.BackgroundColor3 = Color3.fromRGB(110, 255, 150)
	arcadeZoneFrame.BorderSizePixel = 0
	arcadeZoneFrame.Text = ""
	arcadeZoneFrame.TextSize = 11
	arcadeZoneFrame.Font = Enum.Font.GothamBold
	arcadeZoneFrame.TextColor3 = Color3.fromRGB(16, 16, 20)
	arcadeZoneFrame.Parent = arcadeBar
	local arcadeMarker = Instance.new("Frame")
	arcadeMarker.Name = "Marker"
	arcadeMarker.Size = UDim2.new(0, 5, 1, 10)
	arcadeMarker.AnchorPoint = Vector2.new(0.5, 0.5)
	arcadeMarker.Position = UDim2.fromScale(0, 0.5)
	arcadeMarker.BackgroundColor3 = INK
	arcadeMarker.BorderSizePixel = 0
	arcadeMarker.Parent = arcadeBar
	local arcadeLamp = Instance.new("TextLabel")
	arcadeLamp.Name = "Lamp"
	arcadeLamp.Size = UDim2.new(1, -24, 0, 40)
	arcadeLamp.Position = UDim2.fromOffset(12, 36)
	arcadeLamp.BorderSizePixel = 0
	arcadeLamp.Font = Enum.Font.GothamBlack
	arcadeLamp.TextSize = 20
	arcadeLamp.TextColor3 = Color3.fromRGB(16, 16, 20)
	arcadeLamp.Text = "WAIT"
	arcadeLamp.Visible = false
	arcadeLamp.Parent = arcade
	local arcadeHit = button(arcade, UDim2.new(1, -24, 0, 46), UDim2.fromOffset(12, 90), "STOP  (Space)", PINK)
	arcadeHit.Name = "Hit"
	arcadeOpen = false
	local arcadeKind = "sweep"
	local arcadeZone = 0.5 -- centre of the target on the bar
	local arcadeWidth = 0.2 -- width of the target
	local arcadePeriod = 1.3 -- seconds for the marker to cross the bar
	local arcadeStart = 0
	local arcadeGreenAt = 0 -- react: when the lamp turns green
	local arcadeWindow = 0.7 -- react: how long it stays green
	-- Where the marker is now, 0 to 1: it runs to the end of the bar and back.
	local function arcadeMarkerAt(): number
		local t = ((os.clock() - arcadeStart) / math.max(arcadePeriod, 0.1)) % 2
		return if t <= 1 then t else 2 - t
	end
	local function arcadeGreen(): boolean
		local now = os.clock()
		return now >= arcadeGreenAt and now <= arcadeGreenAt + arcadeWindow
	end
	function arcadePress()
		if not arcadeOpen then
			return
		end
		if arcadeKind == "react" then
			net:FireServer("ArcadeHit", arcadeGreen())
		else
			net:FireServer("ArcadeHit", math.abs(arcadeMarkerAt() - arcadeZone) <= arcadeWidth / 2)
		end
	end
	arcadeHit.MouseButton1Click:Connect(arcadePress)
	-- Called every frame while a game is open.
	function updateArcade()
		if arcadeKind == "react" then
			if os.clock() > arcadeGreenAt + arcadeWindow then
				-- Missed the green: it comes round again after another wait.
				arcadeGreenAt = os.clock() + 1 + math.random() * 1.6
			end
			local green = arcadeGreen()
			arcadeLamp.Text = if green then "NOW!" else "WAIT"
			arcadeLamp.BackgroundColor3 = if green then Color3.fromRGB(110, 255, 150) else Color3.fromRGB(200, 70, 70)
		else
			arcadeMarker.Position = UDim2.fromScale(arcadeMarkerAt(), 0.5)
		end
	end
	-- The server started a game, or a hit landed and the target moved.
	function showArcade(info: any)
		local function num(value: any, fallback: number): number
			return if type(value) == "number" then value else fallback
		end
		arcadeKind = if type(info.kind) == "string" then info.kind else "sweep"
		arcadeZone = num(info.zone, 0.5)
		arcadeWidth = num(info.width, 0.2)
		arcadePeriod = num(info.period, 1.3)
		arcadeWindow = num(info.window, 0.7)
		arcadeGreenAt = os.clock() + num(info.delay, 1.5)
		local react = arcadeKind == "react"
		arcadeBar.Visible = not react
		arcadeLamp.Visible = react
		arcadeZoneFrame.Size = UDim2.fromScale(arcadeWidth, 1)
		arcadeZoneFrame.Position = UDim2.fromScale(arcadeZone - arcadeWidth / 2, 0)
		arcadeZoneFrame.Text = if arcadeKind == "claw" then "PRIZE" else ""
		arcadeHit.Text = if arcadeKind == "claw" then "DROP THE CLAW  (Space)" elseif react then "PRESS ON GREEN  (Space)" else "STOP  (Space)"
		arcadeTitle.Text = string.format("%s   %d / %d", if type(info.name) == "string" then info.name else "HIGH SCORE", num(info.hits, 0), num(info.need, 3))
		if not arcadeOpen then
			arcadeStart = os.clock()
		end
		arcadeOpen = true
		arcade.Visible = true
		updateArcade()
	end
end
-- The dream map keeps its many names to itself (see tools/check_compile.py).
local dreamMap: Frame
local trackPlan: () -> ()
local toggleMap: () -> ()
do
	-- The dream map (Chloe's idea): a three-by-three map that fills in as torn
	-- pieces are found. Config.MapPieces is in reading order.
	dreamMap = panel(stage, UDim2.fromOffset(572, 404), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), true)
	dreamMap.Name = "Map"
	dreamMap.Visible = false
	dreamMap.BackgroundTransparency = 0.04
	-- It is a hand-drawn sheet of paper (Chloe's idea): cream, brown ink, handwriting.
	local MAP_PAPER = Color3.fromRGB(236, 226, 200)
	local MAP_INK = Color3.fromRGB(58, 44, 36)
	dreamMap.BackgroundColor3 = MAP_PAPER
	dreamMap.BackgroundTransparency = 0
	dreamMap.Rotation = -1.5
	local mapTitle = text(dreamMap, UDim2.new(1, -24, 0, 24), UDim2.fromOffset(12, 10), "THE DREAM, AS FAR AS IT HAS BEEN MAPPED", 18, MAP_INK, Enum.TextXAlignment.Center)
	mapTitle.Name = "Title"
	mapTitle.Font = Enum.Font.PatrickHand
	mapTitle.TextXAlignment = Enum.TextXAlignment.Left
	mapTitle.Size = UDim2.new(1, -160, 0, 24)
	-- The sheet has two sides: the floor plan, which draws itself as the player
	-- walks, and the torn story pieces. This button turns it over.
	local mapView = "pieces"
	local planToggle = button(dreamMap, UDim2.fromOffset(124, 24), UDim2.new(1, -136, 0, 9), "FLOOR PLAN", MAP_INK)
	planToggle.Name = "Turn"
	planToggle.TextColor3 = MAP_PAPER
	planToggle.Font = Enum.Font.PatrickHand
	planToggle.TextSize = 16
	local mapTiles: { { frame: Frame, name: TextLabel, body: TextLabel } } = {}
	for i, _ in Config.MapPieces do
		local column, row = (i - 1) % 3, math.floor((i - 1) / 3)
		local tile = Instance.new("Frame")
		tile.Name = "Tile" .. tostring(i)
		tile.Size = UDim2.fromOffset(176, 112)
		tile.Position = UDim2.fromOffset(12 + column * 186, 44 + row * 118)
		tile.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
		tile.BorderSizePixel = 0
		round(tile, 6)
		tile.Parent = dreamMap
		local name = text(tile, UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 8), "?", 13, PALE, Enum.TextXAlignment.Center)
		name.Name = "Name"
		name.Font = Enum.Font.PatrickHand
		name.TextSize = 17
		local body = text(tile, UDim2.new(1, -16, 1, -40), UDim2.fromOffset(8, 32), "", 15, INK, Enum.TextXAlignment.Center)
		body.Name = "Text"
		body.Font = Enum.Font.PatrickHand
		body.TextYAlignment = Enum.TextYAlignment.Top
		table.insert(mapTiles, { frame = tile, name = name, body = body })
	end
	-- The floor plan. North (the supermarket) is up. A square is inked in once the
	-- player has stood in it, and a shop is pencilled in, with its name, once they
	-- have walked past its door. It starts blank every dream: the mall is never
	-- the same twice.
	local PLAN_COLUMNS, PLAN_ROWS, PLAN_CELL = 7, 8, 43
	local ATRIUM_KEY = "4,4"
	local plan = Instance.new("Frame")
	plan.Name = "Plan"
	plan.BackgroundTransparency = 1
	plan.Position = UDim2.fromOffset(12, 44)
	plan.Size = UDim2.fromOffset(548, 348)
	plan.Visible = false
	plan.Parent = dreamMap
	local planCells: { [string]: TextLabel } = {}
	for x = 1, PLAN_COLUMNS do
		for z = 0, PLAN_ROWS - 1 do
			local cell = text(plan, UDim2.fromOffset(PLAN_CELL - 2, PLAN_CELL - 2), UDim2.fromOffset((x - 1) * PLAN_CELL, z * PLAN_CELL), "", 11, MAP_INK, Enum.TextXAlignment.Center)
			cell.Name = string.format("Cell_%d_%d", x, z)
			cell.Font = Enum.Font.PatrickHand
			cell.TextWrapped = true
			cell.TextScaled = true
			cell.BackgroundColor3 = MAP_PAPER
			cell.BackgroundTransparency = 1
			local limit = Instance.new("UITextSizeConstraint")
			limit.MinTextSize = 7
			limit.MaxTextSize = 12
			limit.Parent = cell
			planCells[Layout.key(x, z)] = cell
		end
	end
	local planYou = Instance.new("Frame")
	planYou.Name = "You"
	planYou.Size = UDim2.fromOffset(12, 12)
	planYou.AnchorPoint = Vector2.new(0.5, 0.5)
	planYou.BackgroundColor3 = Color3.fromRGB(176, 44, 40)
	planYou.BorderSizePixel = 0
	planYou.ZIndex = 3
	planYou.Visible = false
	round(planYou, 6)
	planYou.Parent = plan
	local planNotes = text(plan, UDim2.fromOffset(226, 340), UDim2.fromOffset(318, 2), "", 16, MAP_INK, Enum.TextXAlignment.Left)
	planNotes.Name = "Notes"
	planNotes.Font = Enum.Font.PatrickHand
	planNotes.TextWrapped = true
	planNotes.TextYAlignment = Enum.TextYAlignment.Top
	local planMall: Instance? = nil
	local planWalked: { [string]: boolean } = {}
	local planKnown: { [string]: boolean } = {}
	local planNames: { [string]: string } = {}
	local planHere = ""
	local function drawPlan()
		local places = 0
		for key, cell in planCells do
			local name = planNames[key]
			if planWalked[key] then
				places += 1
				cell.BackgroundTransparency = 0
				cell.BackgroundColor3 = MAP_PAPER:Lerp(Color3.new(1, 1, 1), 0.45)
				cell.TextColor3 = MAP_INK
				cell.Text = if key == ATRIUM_KEY then "ATRIUM" else name or ""
			elseif planKnown[key] then
				places += 1
				cell.BackgroundTransparency = 0
				cell.BackgroundColor3 = MAP_PAPER:Lerp(MAP_INK, 0.14)
				cell.TextColor3 = MAP_INK:Lerp(MAP_PAPER, 0.25)
				cell.Text = name or ""
			else
				cell.BackgroundTransparency = 1
				cell.Text = ""
			end
		end
		local here = planCells[planHere]
		planYou.Visible = here ~= nil
		if here then
			planYou.Position = UDim2.fromOffset(here.Position.X.Offset + PLAN_CELL / 2 - 1, here.Position.Y.Offset + PLAN_CELL - 9)
		end
		planNotes.Text = string.format("North is up.\n\nThe red dot is you.\n\nA square is inked in once you have stood in it. A shop is pencilled in once you have passed its door.\n\nThe shutters move. The rooms stay where they are, until you wake up.\n\nPlaces on the sheet so far: %d", places)
	end
	-- Five times a second: note where the player is standing, and which shop
	-- doors that square has.
	function trackPlan()
		local mall = workspace:FindFirstChild("Mall")
		if mall ~= planMall then
			planMall = mall
			table.clear(planWalked)
			table.clear(planKnown)
			table.clear(planNames)
			planHere = ""
			drawPlan()
		end
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if not mall or attr(player, "Status") ~= "Active" or not (root and root:IsA("BasePart")) then
			return
		end
		local x, z = Layout.cellAt(root.Position.X, root.Position.Z)
		local key = Layout.key(x, z)
		if key == planHere or planCells[key] == nil then
			return
		end
		planHere = key
		planWalked[key] = true
		-- A store's sign hangs on the corridor side of its door, facing the corridor:
		-- ten studs behind the sign is inside the store.
		for _, item in mall:GetChildren() do
			if item.Name == "StoreSign" and item:IsA("BasePart") then
				local gui = item:FindFirstChild("Sign")
				local label = if gui then gui:FindFirstChild("Text") else nil
				if label and label:IsA("TextLabel") then
					local behind = item.Position - item.CFrame.LookVector * 10
					local sx, sz = Layout.cellAt(behind.X, behind.Z)
					planNames[Layout.key(sx, sz)] = label.Text
				end
			end
		end
		for _, d in Layout.DIRS do
			local beside = Layout.key(x + d[1], z + d[2])
			if planNames[beside] then
				planKnown[beside] = true
			end
		end
		drawPlan()
	end
	local function refreshMap()
		local held = attr(player, "Maps")
		local found: { [string]: boolean } = {}
		local total = 0
		if type(held) == "string" then
			for id in string.gmatch(held, "[^,]+") do
				found[id] = true
				total += 1
			end
		end
		for i, piece in Config.MapPieces do
			local tile = mapTiles[i]
			local have = found[piece.id] == true
			tile.name.Text = if have then piece.name else "?"
			tile.body.Text = if have then piece.text else "A piece is missing here."
			tile.frame.BackgroundColor3 = if have then MAP_PAPER:Lerp(Color3.new(1, 1, 1), 0.25) else MAP_PAPER:Lerp(MAP_INK, 0.22)
			tile.name.TextColor3 = if have then MAP_INK else MAP_INK:Lerp(MAP_PAPER, 0.4)
			tile.body.TextColor3 = if have then MAP_INK else MAP_INK:Lerp(MAP_PAPER, 0.4)
		end
		local showPlan = mapView == "plan"
		plan.Visible = showPlan
		for _, tile in mapTiles do
			tile.frame.Visible = not showPlan
		end
		planToggle.Text = if showPlan then "TORN PIECES" else "FLOOR PLAN"
		mapTitle.Text = if showPlan
			then string.format("THE MALL, AS FAR AS YOU HAVE WALKED IT  ·  pieces %d / %d", total, #Config.MapPieces)
			else string.format("THE DREAM, AS FAR AS IT HAS BEEN MAPPED   %d / %d", total, #Config.MapPieces)
	end
	planToggle.MouseButton1Click:Connect(function()
		mapView = if mapView == "plan" then "pieces" else "plan"
		refreshMap()
	end)
	function toggleMap()
		dreamMap.Visible = not dreamMap.Visible
		if dreamMap.Visible then
			-- Inside a dream the sheet opens on the floor plan; in the lot, on the pieces.
			mapView = if attr(player, "Status") == "Active" then "plan" else "pieces"
			refreshMap()
		end
		-- The character holds the map up while it is open, for everyone to see.
		net:FireServer("Map", dreamMap.Visible)
	end
	mapButton.MouseButton1Click:Connect(toggleMap)
	player:GetAttributeChangedSignal("Maps"):Connect(refreshMap)
end
local keypad = panel(stage, UDim2.fromOffset(250, 372), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), true)
keypad.Name = "Keypad"
keypad.Visible = false
keypad.BackgroundTransparency = 0.04
text(keypad, UDim2.new(1, -24, 0, 22), UDim2.fromOffset(12, 8), "MALL SECURITY", 14, PINK, Enum.TextXAlignment.Center)
local entryLabel = text(keypad, UDim2.new(1, -24, 0, 46), UDim2.fromOffset(12, 32), "_ _ _ _", 30, INK, Enum.TextXAlignment.Center)
entryLabel.Font = Enum.Font.Code
entryLabel.Name = "Entry"
local entry = ""

local function showEntry()
	local shown: { string } = {}
	for i = 1, 4 do
		shown[i] = if i <= #entry then string.sub(entry, i, i) else "_"
	end
	entryLabel.Text = table.concat(shown, " ")
end

do
	local keys = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "<", "0", "OK" }
	for i, key in keys do
		local col = (i - 1) % 3
		local rowIndex = math.floor((i - 1) / 3)
		local color = if key == "OK" then GOOD elseif key == "<" then BAD else INK
		local b = button(keypad, UDim2.fromOffset(68, 56), UDim2.fromOffset(14 + col * 76, 88 + rowIndex * 64), key, color)
		b.TextSize = 22
		b.Name = "Key" .. key
		b.MouseButton1Click:Connect(function()
			if key == "<" then
				entry = string.sub(entry, 1, math.max(0, #entry - 1))
			elseif key == "OK" then
				if #entry == 4 then
					net:FireServer("Code", entry)
					keypad.Visible = false
				end
			elseif #entry < 4 then
				entry ..= key
			end
			showEntry()
		end)
	end
	local close = button(keypad, UDim2.fromOffset(28, 22), UDim2.new(1, -36, 0, 8), "X", INK)
	close.MouseButton1Click:Connect(function()
		keypad.Visible = false
	end)
end

-------------------------------------------------------------------------------
-- Full-screen fade (on top of everything)
-------------------------------------------------------------------------------
local fade = Instance.new("Frame")
fade.Name = "Fade"
fade.Size = UDim2.fromScale(1, 1)
fade.BackgroundColor3 = Color3.new(0, 0, 0)
fade.BackgroundTransparency = 1
fade.BorderSizePixel = 0
fade.ZIndex = 50
fade.Active = false
fade.Visible = false
fade.Parent = stage
local fadeText = text(fade, UDim2.new(1, -80, 0, 80), UDim2.new(0, 40, 0.5, -40), "", 24, INK, Enum.TextXAlignment.Center)
fadeText.ZIndex = 51
fadeText.TextTransparency = 1

local fadeToken = 0
local function playFade(caption: string, color: Color3?)
	fadeToken += 1
	local mine = fadeToken
	fade.BackgroundColor3 = color or Color3.new(0, 0, 0)
	fadeText.Text = caption
	fade.Visible = true
	TweenService:Create(fade, TweenInfo.new(0.35), { BackgroundTransparency = 0 }):Play()
	TweenService:Create(fadeText, TweenInfo.new(0.35), { TextTransparency = 0 }):Play()
	task.delay(2.4, function()
		if mine ~= fadeToken then
			return
		end
		TweenService:Create(fade, TweenInfo.new(0.9), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(fadeText, TweenInfo.new(0.9), { TextTransparency = 1 }):Play()
		task.wait(1)
		if mine == fadeToken then
			fade.Visible = false -- so it never sits on top of buttons
		end
	end)
end

-------------------------------------------------------------------------------
-- Sound (only plays for IDs filled in Config.Sounds)
-------------------------------------------------------------------------------
local sounds: { [string]: Sound } = {}
for name, id in Config.Sounds do
	-- The mall's music and the Night Manager's keys are not among these: the
	-- server hangs them on the atrium sign and on his belt.
	if id > 0 and name ~= "Muzak" and name ~= "Keys" then
		local s = Instance.new("Sound")
		s.Name = name
		s.SoundId = "rbxassetid://" .. tostring(id)
		s.Volume = if name == "Ambience" then Config.SOUND.ambienceVolume else 0.6
		s.Looped = name == "Ambience" or name == "Heartbeat"
		s.Parent = SoundService
		sounds[name] = s
	end
end
-- Custom audio from Config.Sounds wins; otherwise the nearest built-in effect.
local function playSound(name: string)
	local s = sounds[name]
	if s then
		s:Play()
	elseif name == "Shift" then
		play("Rumble", 0.5, 0.8)
		task.delay(0.5, play, "Rumble", 0.4, 0.6)
	elseif name == "Stamp" then
		play("Chime", 1, 0.6)
		task.delay(0.16, play, "Chime", 1.34, 0.6)
	elseif name == "Caught" then
		play("Thump", 0.45, 1)
	end
end

-- A pay phone rings from where it stands, so it can be found by ear.
local nextRing = 0
local function ringAt(lamp: BasePart)
	local chime = sfx.Chime
	if not chime then
		return
	end
	local existing = lamp:FindFirstChild("Bell")
	local bell: Sound
	if existing and existing:IsA("Sound") then
		bell = existing
	else
		bell = Instance.new("Sound")
		bell.Name = "Bell"
		bell.SoundId = chime.SoundId
		bell.PlaybackSpeed = 1.5
		bell.Volume = 1
		bell.RollOffMode = Enum.RollOffMode.Linear
		bell.RollOffMinDistance = 12
		bell.RollOffMaxDistance = 150
		bell.Parent = lamp
	end
	bell:Play()
	task.delay(0.28, function()
		if bell.Parent then
			bell:Play()
		end
	end)
end

-- Small confirmations for things that happen to this player.
local lastBattery = 100
player:GetAttributeChangedSignal("Battery"):Connect(function()
	local level = player:GetAttribute("Battery")
	if type(level) == "number" then
		if level > lastBattery + 10 then
			play("Take", 1, 0.6)
		end
		lastBattery = level
	end
end)
player:GetAttributeChangedSignal("Carrying"):Connect(function()
	local carrying = player:GetAttribute("Carrying")
	if type(carrying) == "string" and carrying ~= "" then
		play("Take", 1, 0.6)
	end
end)
player:GetAttributeChangedSignal("Status"):Connect(function()
	if player:GetAttribute("Status") == "Escaped" then
		play("Wake", 1, 0.7)
	end
end)

-------------------------------------------------------------------------------
-- The mall shifting: every tagged light stutters, the camera shakes
-------------------------------------------------------------------------------
local function flicker()
	playSound("Shift")
	local lights = CollectionService:GetTagged("MallLight")
	local started = os.clock()
	task.spawn(function()
		while os.clock() - started < 2.6 do
			for _, light in lights do
				if light:IsA("Light") and light.Parent then
					light.Enabled = math.random() < 0.45
				end
			end
			local character = player.Character
			local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
			if humanoid then
				humanoid.CameraOffset = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * 0.5
			end
			task.wait(0.07)
		end
		for _, light in lights do
			if light:IsA("Light") and light.Parent then
				light.Enabled = light:GetAttribute("Lit") == true
			end
		end
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if humanoid then
			humanoid.CameraOffset = Vector3.zero
		end
	end)
end

-------------------------------------------------------------------------------
-- Jump scares from teammates (Chloe's idea): the Night Manager's face, once,
-- with a sting of sound. One swell and a fade, never a strobe.
-------------------------------------------------------------------------------
-- Kept in a block so its names do not count toward the script's top level.
local showScare: (from: string) -> ()
local showScareButton: () -> ()
local showInviteButton: () -> ()
do
	local scareFace = Instance.new("Frame")
	scareFace.Name = "ScareFace"
	scareFace.Size = UDim2.fromScale(1, 1)
	scareFace.BackgroundColor3 = Color3.fromRGB(6, 5, 8)
	scareFace.BackgroundTransparency = 1
	scareFace.BorderSizePixel = 0
	scareFace.ZIndex = 45
	scareFace.Visible = false
	scareFace.Parent = gui
	local faceHolder = Instance.new("Frame")
	faceHolder.Name = "Face"
	faceHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	faceHolder.Position = UDim2.fromScale(0.5, 0.46)
	faceHolder.Size = UDim2.fromOffset(320, 220)
	faceHolder.BackgroundTransparency = 1
	faceHolder.ZIndex = 46
	faceHolder.Parent = scareFace
	local faceScale = Instance.new("UIScale")
	faceScale.Parent = faceHolder
	local faceParts: { Frame } = {}
	local function facePart(size: UDim2, pos: UDim2, corner: number)
		local f = Instance.new("Frame")
		f.Size = size
		f.Position = pos
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.BackgroundColor3 = Color3.fromRGB(255, 250, 240)
		f.BorderSizePixel = 0
		f.ZIndex = 47
		round(f, corner)
		f.Parent = faceHolder
		table.insert(faceParts, f)
	end
	facePart(UDim2.fromOffset(34, 34), UDim2.new(0.5, -74, 0, 50), 17) -- eyes
	facePart(UDim2.fromOffset(34, 34), UDim2.new(0.5, 74, 0, 50), 17)
	facePart(UDim2.fromOffset(210, 16), UDim2.new(0.5, 0, 0, 160), 4) -- the smile
	facePart(UDim2.fromOffset(16, 44), UDim2.new(0.5, -105, 0, 146), 4)
	facePart(UDim2.fromOffset(16, 44), UDim2.new(0.5, 105, 0, 146), 4)
	local scareCaption = text(scareFace, UDim2.new(1, -80, 0, 30), UDim2.new(0, 40, 0.5, 150), "", 20, INK, Enum.TextXAlignment.Center)
	scareCaption.Name = "Caption"
	scareCaption.ZIndex = 47
	local scareToken = 0
	function showScare(from: string)
		scareToken += 1
		local mine = scareToken
		scareCaption.Text = from .. " says hello."
		scareCaption.TextTransparency = 0
		scareFace.BackgroundTransparency = 0.12
		for _, part in faceParts do
			part.BackgroundTransparency = 0
		end
		faceScale.Scale = 0.7
		scareFace.Visible = true
		playSound("Caught")
		TweenService:Create(faceScale, TweenInfo.new(Config.SCARE.seconds), { Scale = 1.2 }):Play()
		task.delay(Config.SCARE.seconds, function()
			if mine ~= scareToken then
				return
			end
			TweenService:Create(scareFace, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
			TweenService:Create(scareCaption, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
			for _, part in faceParts do
				TweenService:Create(part, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
			end
			task.wait(0.45)
			if mine == scareToken then
				scareFace.Visible = false -- so it never sits on top of buttons
			end
		end)
	end
	scareButton.MouseButton1Click:Connect(function()
		net:FireServer("Scare")
	end)
	-- The button shows only when it can do something: a scare in the pocket,
	-- inside a dream, and somebody else here to send it to.
	function showScareButton()
		local pocket = attr(player, "Scares")
		local count = if type(pocket) == "number" then pocket else 0
		local show = Config.SCARE.enabled and count > 0 and attr(player, "Status") == "Active" and #Players:GetPlayers() > 1
		local layoutName = stage:GetAttribute("Layout")
		scareButton.Text = if layoutName == "phone" or layoutName == "tablet" then string.format("SCARE %d", count) else string.format("SCARE %d [G]", count)
		if scareButton.Visible ~= show then
			scareButton.Visible = show
			placeWalletButtons()
		end
	end
	-- Inviting friends: Roblox decides whether this player may send invites at all
	-- (it says no in Studio and for some account settings), and the button only
	-- shows out in the lot, where there is time to wait for someone.
	local canInvite = false
	task.spawn(function()
		local ok, can = pcall(function()
			return SocialService:CanSendGameInviteAsync(player)
		end)
		canInvite = ok and can == true
	end)
	inviteButton.MouseButton1Click:Connect(function()
		pcall(function()
			SocialService:PromptGameInvite(player)
		end)
	end)
	function showInviteButton()
		local value = attr(player, "Status")
		local show = Config.FRIENDS.enabled and canInvite and value ~= "Active" and value ~= "Lost" and value ~= "Manager"
		if inviteButton.Visible ~= show then
			inviteButton.Visible = show
			placeWalletButtons()
		end
	end
	for _, name in { "Scares", "ScaresOff" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			if shop.Visible then
				rebuildShop()
			end
		end)
	end
end

-------------------------------------------------------------------------------
-- The receipt: what the dream paid, on a strip of till paper
-------------------------------------------------------------------------------
-- Everything about it lives in this block: Luau allows a script 200 names at its
-- top level, and a script this long has to spend them carefully
-- (tools/check_compile.py reports how many are left).
local receipt: Frame
local showReceipt: (info: any) -> ()
local hideReceipt: () -> ()
do
	local RECEIPT_PAPER = Color3.fromRGB(244, 241, 232)
	local RECEIPT_INK = Color3.fromRGB(44, 40, 38)
	local RECEIPT_ROWS = 9
	local RECEIPT_RULE = "- - - - - - - - - - - - - - - - - -"
	receipt = panel(stage, UDim2.fromOffset(300, 300), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), true)
	receipt.Name = "Receipt"
	receipt.Visible = false
	receipt.BackgroundColor3 = RECEIPT_PAPER
	receipt.BackgroundTransparency = 0
	receipt.Rotation = 1
	receipt.ZIndex = 41 -- above the messages: on a phone the two share the middle of the screen
	local function receiptLine(name: string, size: number, align: Enum.TextXAlignment): TextLabel
		local t = text(receipt, UDim2.new(1, -32, 0, size + 6), UDim2.fromOffset(16, 0), "", size, RECEIPT_INK, align)
		t.Name = name
		t.Font = Enum.Font.Code
		t.TextWrapped = false
		t.ZIndex = 31
		return t
	end
	local receiptHead = receiptLine("Head", 24, Enum.TextXAlignment.Center)
	receiptHead.Text = Config.GAME_NAME
	local receiptSub = receiptLine("Sub", 12, Enum.TextXAlignment.Center)
	local receiptRuleTop = receiptLine("RuleTop", 12, Enum.TextXAlignment.Center)
	receiptRuleTop.Text = RECEIPT_RULE
	local receiptRows: { { name: TextLabel, tokens: TextLabel } } = {}
	for i = 1, RECEIPT_ROWS do
		local name = receiptLine("Item" .. tostring(i), 13, Enum.TextXAlignment.Left)
		local tokens = receiptLine("Paid" .. tostring(i), 13, Enum.TextXAlignment.Right)
		receiptRows[i] = { name = name, tokens = tokens }
	end
	local receiptRuleEnd = receiptLine("RuleEnd", 12, Enum.TextXAlignment.Center)
	receiptRuleEnd.Text = RECEIPT_RULE
	local receiptTotalName = receiptLine("TotalName", 17, Enum.TextXAlignment.Left)
	receiptTotalName.Text = "MALL TOKENS"
	local receiptTotal = receiptLine("Total", 17, Enum.TextXAlignment.Right)
	local receiptClub = receiptLine("Club", 12, Enum.TextXAlignment.Center)
	local receiptFriends = receiptLine("Friends", 12, Enum.TextXAlignment.Center)
	local receiptMember = receiptLine("Member", 12, Enum.TextXAlignment.Center)
	local receiptJoin = button(receipt, UDim2.new(1, -32, 0, 28), UDim2.fromOffset(16, 0), "SEE MEMBERSHIP", GOLD)
	receiptJoin.Name = "Join"
	receiptJoin.TextSize = 13
	receiptJoin.ZIndex = 31
	local receiptFoot = receiptLine("Foot", 11, Enum.TextXAlignment.Center)
	receiptFoot.Text = "PLEASE COME AGAIN. YOU WILL."
	local receiptKeep = button(receipt, UDim2.new(1, -32, 0, 28), UDim2.fromOffset(16, 0), "KEEP THE RECEIPT", PALE)
	receiptKeep.Name = "Keep"
	receiptKeep.TextSize = 13
	receiptKeep.ZIndex = 31
	-- The scratch card stapled to a wake-up receipt. The prize is already in the
	-- player's pocket; scratching (or putting the receipt away) shows what it was.
	local SCRATCH_SILVER = Color3.fromRGB(168, 170, 178)
	local receiptCard = button(receipt, UDim2.new(1, -32, 0, 30), UDim2.fromOffset(16, 0), "", SCRATCH_SILVER)
	receiptCard.Name = "Card"
	receiptCard.TextSize = 13
	receiptCard.ZIndex = 31
	receiptCard.Visible = false
	local cardPrize: string? = nil -- what the card says, until it has been shown
	local function revealCard(scratched: boolean)
		local prize = cardPrize
		if not prize then
			return
		end
		cardPrize = nil
		receiptCard.Text = "YOU WON " .. prize
		receiptCard.BackgroundColor3 = GOLD
		receiptCard.AutoButtonColor = false
		if scratched then
			play("Chime", 1.5)
		else
			showToast("Your scratch card: " .. prize .. ".", "good")
		end
		net:FireServer("Scratched")
	end
	receiptCard.MouseButton1Click:Connect(function()
		revealCard(true)
	end)
	-- One-tap feedback: how was that dream? A button per answer, then a thank-you.
	local receiptAsk = Instance.new("Frame")
	receiptAsk.Name = "Feedback"
	receiptAsk.Size = UDim2.new(1, -32, 0, 24)
	receiptAsk.BackgroundTransparency = 1
	receiptAsk.ZIndex = 31
	receiptAsk.Visible = false
	receiptAsk.Parent = receipt
	local askThanks = text(receiptAsk, UDim2.fromScale(1, 1), UDim2.new(), "NOTED. THANK YOU FOR SHOPPING.", 12, Color3.fromRGB(70, 66, 58), Enum.TextXAlignment.Center)
	askThanks.Name = "Thanks"
	askThanks.Font = Enum.Font.Code
	askThanks.ZIndex = 32
	askThanks.Visible = false
	local askButtons: { TextButton } = {}
	do
		local choices = Config.FEEDBACK.choices
		for i, choice in choices do
			local b = button(receiptAsk, UDim2.new(1 / #choices, -3, 1, 0), UDim2.new((i - 1) / #choices, if i == 1 then 0 else 2, 0, 0), choice.text, Color3.fromRGB(214, 208, 194))
			b.Name = choice.id
			b.TextSize = 10
			b.ZIndex = 32
			table.insert(askButtons, b)
			b.MouseButton1Click:Connect(function()
				net:FireServer("Feedback", choice.id)
				for _, other in askButtons do
					other.Visible = false
				end
				askThanks.Visible = true
			end)
		end
	end
	local receiptToken = 0
	function hideReceipt()
		receiptToken += 1
		receipt.Visible = false
		revealCard(false)
	end
	receiptKeep.MouseButton1Click:Connect(hideReceipt)
	-- The one button offers the Welcome Pack until it is bought, then membership.
	local receiptOffer = "member"
	receiptJoin.MouseButton1Click:Connect(function()
		hideReceipt()
		if receiptOffer == "starter" then
			net:FireServer("Product", "StarterPack")
		else
			toggleShop(true, "STORE")
		end
	end)
	local RECEIPT_OUTCOMES: { [string]: string } = {
		Escaped = "YOU WOKE UP",
		Lost = "HELD AT LOST & FOUND",
		Active = "CLOSING TIME",
		Manager = "END OF YOUR SHIFT",
	}
	-- Lay the lines out top to bottom and size the paper to what is printed on it.
	function showReceipt(info: any)
		if not Config.RECEIPT.enabled or type(info) ~= "table" or type(info.lines) ~= "table" then
			return
		end
		local y = 12
		local function place(item: GuiObject, gap: number)
			item.Position = UDim2.fromOffset(16, y)
			item.Visible = true
			y += item.Size.Y.Offset + gap
		end
		place(receiptHead, 0)
		receiptSub.Text = tostring(info.level or "") .. " - " .. (RECEIPT_OUTCOMES[tostring(info.outcome)] or "CLOSING TIME")
		place(receiptSub, 2)
		place(receiptRuleTop, 2)
		for i, row in receiptRows do
			local line = info.lines[i]
			local shown = type(line) == "table"
			row.name.Visible = shown
			row.tokens.Visible = shown
			if shown then
				local count = if type(line.count) == "number" then line.count else 1
				row.name.Text = if count > 1 then string.format("%s x%d", tostring(line.label), count) else tostring(line.label)
				row.tokens.Text = tostring(line.tokens)
				row.tokens.Position = UDim2.fromOffset(16, y)
				place(row.name, 0)
			end
		end
		place(receiptRuleEnd, 2)
		receiptTotal.Text = tostring(info.total)
		receiptTotal.Position = UDim2.fromOffset(16, y)
		receiptTotal.Visible = true
		place(receiptTotalName, 4)
		local club = info.club
		receiptClub.Visible = type(club) == "table"
		if type(club) == "table" then
			receiptClub.Text = if club.tier >= club.tiers
				then string.format("CLUB POINTS +%d - SEASON COMPLETE", club.earned)
				else string.format("CLUB POINTS +%d - TIER %d (%d/%d)", club.earned, club.tier, club.into, club.per)
			place(receiptClub, 2)
		end
		receiptFriends.Visible = info.friends == true
		if info.friends == true then
			receiptFriends.Text = string.format("WITH A FRIEND: +%d%% INCLUDED", math.floor((Config.FRIENDS.bonus - 1) * 100 + 0.5))
			place(receiptFriends, 2)
		end
		local member = if type(info.member) == "number" then info.member else 0
		local starter = info.starter == true
		local offer = starter or member > (if type(info.total) == "number" then info.total else 0)
		receiptOffer = if starter then "starter" else "member"
		receiptMember.Visible = offer
		receiptJoin.Visible = offer
		if offer then
			local pack = Config.Products.StarterPack
			receiptMember.Text = if starter
				then string.format("%d TOKENS, %d WAKE-UPS AND MORE", pack.tokens, pack.revives)
				else string.format("MEMBERS WOULD HAVE BEEN PAID %d", member)
			-- This one opens Roblox's own purchase window, which shows the price.
			receiptJoin.Text = if starter then "GET THE " .. string.upper(pack.name) else "SEE MEMBERSHIP"
			place(receiptMember, 4)
			place(receiptJoin, 6)
		end
		-- A scratch card takes the place of the line at the foot.
		revealCard(false) -- an older card nobody scratched
		local card = if type(info.card) == "string" and info.card ~= "" then info.card else nil
		cardPrize = card
		receiptCard.Visible = card ~= nil
		receiptFoot.Visible = card == nil
		if card then
			receiptCard.Text = "SCRATCH CARD: TAP TO SCRATCH"
			receiptCard.BackgroundColor3 = SCRATCH_SILVER
			receiptCard.AutoButtonColor = true
			place(receiptCard, 6)
		else
			place(receiptFoot, 6)
		end
		if Config.FEEDBACK.enabled then
			for _, b in askButtons do
				b.Visible = true
			end
			askThanks.Visible = false
			place(receiptAsk, 6)
		else
			receiptAsk.Visible = false
		end
		place(receiptKeep, 0)
		receipt.Size = UDim2.fromOffset(300, y + 14)
		receiptToken += 1
		local mine = receiptToken
		task.delay(Config.RECEIPT.delay, function()
			if mine ~= receiptToken or attr(player, "Status") == "Active" then
				return
			end
			receipt.Visible = true
			task.delay(Config.RECEIPT.seconds, function()
				if mine == receiptToken then
					receipt.Visible = false
					revealCard(false)
				end
			end)
		end)
	end
end

-------------------------------------------------------------------------------
-- Messages from the server
-------------------------------------------------------------------------------
net.OnClientEvent:Connect(function(kind: unknown, a: unknown, b: unknown)
	if kind == "Toast" and type(a) == "string" then
		showToast(a, if type(b) == "string" then b else nil)
	elseif kind == "Scare" and type(a) == "string" then
		showScare(a)
	elseif kind == "Receipt" then
		showReceipt(a)
	elseif kind == "Called" and type(a) == "string" then
		showToast(a .. " is calling: over here!", "good")
		play("Chime", 1.25)
	elseif kind == "Shift" then
		flicker()
		showToast("The mall rearranges itself.", "pa")
	elseif kind == "Keypad" then
		entry = ""
		showEntry()
		keypad.Visible = true
	elseif kind == "Arcade" and type(a) == "table" then
		showArcade(a)
	elseif kind == "ArcadeEnd" then
		arcadeOpen = false
		arcade.Visible = false
	elseif kind == "Fade" and type(a) == "string" then
		playFade(a, nil)
	elseif kind == "Caught" then
		playSound("Caught")
		playFade("The Night Manager is happy to help.", Color3.fromRGB(60, 0, 8))
	elseif kind == "Stamp" and type(a) == "number" then
		playSound("Stamp")
		local box = stampBoxes[a]
		if box then
			box.BackgroundColor3 = Color3.new(1, 1, 1)
			TweenService:Create(box, TweenInfo.new(0.8), { BackgroundColor3 = GOOD }):Play()
		end
	end
end)

-------------------------------------------------------------------------------
-- Input
-------------------------------------------------------------------------------
local function toggleFlash()
	net:FireServer("Flash")
end
flashButton.MouseButton1Click:Connect(toggleFlash)

UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.ButtonL3 then
		setRun(true)
	elseif input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.ButtonY then
		toggleFlash()
	elseif input.KeyCode == Enum.KeyCode.B then
		toggleShop(nil)
	elseif input.KeyCode == Enum.KeyCode.M then
		toggleMap()
	elseif input.KeyCode == Enum.KeyCode.Q then
		if Config.CALL.enabled and attr(player, "Status") == "Active" then
			net:FireServer("Call")
		end
	elseif input.KeyCode == Enum.KeyCode.G then
		if scareButton.Visible then
			net:FireServer("Scare")
		end
	elseif input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonX then
		arcadePress()
	end
end)

-------------------------------------------------------------------------------
-- Keeping the HUD in step with replicated state
-------------------------------------------------------------------------------
local function clock(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function refresh()
	local phase = attr(state, "Phase")
	local status = attr(player, "Status")
	local endsAt = attr(state, "EndsAt")
	local left: number = if type(endsAt) == "number" then endsAt - workspace:GetServerTimeNow() else 0
	local inDream = phase == "Dream" and (status == "Active" or status == "Lost")

	if phase == "Intermission" then
		phaseLabel.Text = "PARKING LOT  ·  DOORS OPEN IN"
		clockLabel.Text = clock(left)
		clockLabel.TextColor3 = INK
	elseif phase == "Dream" then
		phaseLabel.Text = if inDream then "THE MALL CLOSES IN" else "DREAM IN PROGRESS  ·  WALK IN TO JOIN"
		clockLabel.Text = clock(left)
		clockLabel.TextColor3 = if left < 60 then BAD else INK
	else
		phaseLabel.Text = "THE DREAM IS OVER"
		clockLabel.Text = "- : - -"
		clockLabel.TextColor3 = DIM
	end

	-- Under the clock: how deep this dream is, and tonight's modifier.
	local tonight = attr(state, "Modifier")
	local level = attr(state, "Depth")
	local lines: { string } = {}
	-- Out of a dream the line also counts down to the next pay packet.
	local payAt = if Config.PAYDAY.enabled and phase ~= "Dream" then attr(player, "PayAt") else nil
	local payLine: string? = if type(payAt) == "number" and payAt > 0 then "PAY IN " .. clock(payAt - workspace:GetServerTimeNow()) else nil
	if type(level) == "number" and level > 0 then
		local bonus = math.floor(level * Config.DEPTH.rewardPerLevel * 100 + 0.5)
		table.insert(lines, string.format("%s%s  +%d%%%s", if phase == "Dream" then "" else "NEXT: ", Config.levelName(level), bonus, if payLine then "" else " TOKENS"))
	end
	local holding = attr(state, "HoldDepth")
	if phase ~= "Dream" and type(holding) == "number" and holding > 0 then
		table.insert(lines, string.format("SHOP: HOLD %s", Config.levelName(holding)))
	end
	if payLine then
		table.insert(lines, payLine)
	end
	if status == "Lobby" and attr(player, "SitOut") == true then
		table.insert(lines, "SITTING OUT")
	end
	if phase == "Dream" and type(tonight) == "string" and tonight ~= "" then
		table.insert(lines, "TONIGHT: " .. string.upper(tonight))
	end
	tonightLabel.Text = table.concat(lines, "  ·  ")

	-- Stop watching a teammate once we are back in play or they are out of it.
	local watched = watching
	if watched and (status ~= "Lost" or phase ~= "Dream" or watched.Parent == nil or attr(watched, "Status") ~= "Active") then
		setWatching(nil)
	end

	card.Visible = inDream
	if inDream then
		local cart = attr(state, "Cart")
		local fuses = attr(state, "Fuses")
		local list = attr(state, "List")
		local cartText: string = if type(cart) == "string" and cart ~= "" then cart else "empty"
		local fuseCount: number = if type(fuses) == "number" then fuses else 0
		local phones = attr(state, "Phones")
		local phoneHint = attr(state, "PhoneHint")
		local punches = attr(state, "Punches")
		local punchEnds = attr(state, "PunchEndsAt")
		local hasGroceries = false
		for i = 1, 3 do
			local kind = attr(state, "Obj" .. tostring(i))
			local line = ""
			if kind == "groceries" then
				hasGroceries = true
				line = "Groceries: check out at Pleasant Goods\nCart: " .. cartText
			elseif kind == "security" then
				line = "Security: enter the sale code\n(order is on the atrium directory)"
			elseif kind == "fuses" then
				line = string.format("Maintenance: fit 3 fuses to the breaker\nFuses found: %d of 3", math.min(fuseCount, 3))
			elseif kind == "phones" then
				local answered: number = if type(phones) == "number" then phones else 0
				local where = if type(phoneHint) == "string" and phoneHint ~= "" then "Ringing near " .. phoneHint else "Wait for the next ring."
				line = string.format("Phones: answer the ringing one (%d of %d)\n%s", answered, Config.PHONES_TO_ANSWER, where)
			elseif kind == "timeclock" then
				local count: number = if type(punches) == "number" then punches else 0
				local remaining = if type(punchEnds) == "number" and punchEnds > 0 then math.max(0, math.ceil(punchEnds - workspace:GetServerTimeNow())) else 0
				local timer = if remaining > 0 then string.format("%d s left", remaining) else "The timer starts at the first punch."
				line = string.format("Time clocks: punch all 4 (%d of 4)\n%s", count, timer)
			elseif kind == "arcade" then
				local beaten = attr(state, "Arcade")
				local held = attr(player, "ArcadeTokens")
				line = string.format(
					"Arcade: beat all 3 cabinets (%d of 3)\nTokens: %d. Dispenser: in the corridors.",
					if type(beaten) == "number" then beaten else 0,
					if type(held) == "number" then held else 0
				)
			elseif kind == "photos" then
				local taken = attr(state, "Photos")
				line = string.format("Photos: sit in every lit photo booth (%d of %d)\nThe flash brings the Night Manager.", if type(taken) == "number" then taken else 0, Config.PHOTOS.booths)
			elseif kind == "returns" then
				local back = attr(state, "Returns")
				line = string.format("Returns: parcels to stores (%d of 3)\nThe parcel cart is in the atrium.", if type(back) == "number" then back else 0)
			end
			stampTexts[i].Text = line
		end
		listTitle.Visible = hasGroceries and cardDetails
		for i = 1, 3 do
			local done = attr(state, "Stamp" .. tostring(i)) == true
			stampBoxes[i].BackgroundColor3 = if done then GOOD else Color3.fromRGB(40, 40, 46)
			stampTexts[i].TextColor3 = if done then DIM else INK
		end
		local wanted = attr(state, "Wanted")
		local carrying = attr(player, "Carrying")
		local bonus = ""
		if type(wanted) == "string" and wanted ~= "" then
			bonus = "BONUS  Lost & Found is missing " .. wanted .. "."
		elseif wanted == "" then
			bonus = "BONUS  Lost property returned."
		end
		if type(carrying) == "string" and carrying ~= "" then
			bonus ..= "\nCarrying: " .. carrying
		end
		if attr(player, "Wet") == true then
			bonus ..= "\nWet floor: you are slowed. Stores are dry."
		end
		local coffee = attr(player, "CoffeeEndsAt")
		if type(coffee) == "number" and coffee > workspace:GetServerTimeNow() then
			bonus ..= string.format("\nCoffee: %d s", math.ceil(coffee - workspace:GetServerTimeNow()))
		end
		bonusLabel.Text = bonus
		if attr(state, "ExitOpen") == true then
			listLabel.Text = "All stamps collected.\nGet to the EXIT."
			listLabel.TextColor3 = GOOD
		else
			listLabel.Text = if hasGroceries and type(list) == "string" then list else ""
			listLabel.TextColor3 = INK
		end
	end

	local tokens = attr(player, "Tokens")
	local revives = attr(player, "Revives")
	local reviveCount: number = if type(revives) == "number" then revives else 0
	tokensLabel.Text = string.format("%d Mall Tokens", if type(tokens) == "number" then tokens else 0)
	local memoCount = attr(player, "Memos")
	local mapCount = attr(player, "MapCount")
	revivesLabel.Text = string.format(
		"%d Wake-Up%s  ·  Memos %d/%d  ·  Map %d/%d",
		reviveCount,
		if reviveCount == 1 then "" else "s",
		if type(memoCount) == "number" then memoCount else 0,
		#Config.Memos,
		if type(mapCount) == "number" then mapCount else 0,
		#Config.MapPieces
	)

	local battery = attr(player, "Battery")
	local charge: number = if type(battery) == "number" then battery else 100
	batteryFill.Size = UDim2.fromScale(math.clamp(charge / 100, 0, 1), 1)
	batteryFill.BackgroundColor3 = if charge < 25 then BAD else GOOD
	flashButton.BackgroundColor3 = if attr(player, "FlashOn") == true then GOLD else INK
	touchLight.BackgroundColor3 = flashButton.BackgroundColor3
	local breath = attr(player, "Stamina")
	local breathLeft: number = if type(breath) == "number" then breath else 100
	staminaFill.Size = UDim2.fromScale(math.clamp(breathLeft / 100, 0, 1), 1)
	staminaFill.BackgroundColor3 = if breathLeft < 30 then BAD else GOLD
	runButton.BackgroundColor3 = if attr(player, "Running") == true then GOLD else INK
	touchRun.BackgroundColor3 = runButton.BackgroundColor3
	-- Leaving the dream lets go of the run button.
	if wantRun and attr(player, "Status") ~= "Active" then
		setRun(false)
	end

	local lost = phase == "Dream" and status == "Lost"
	lostPanel.Visible = lost
	if lost then
		local grace = attr(state, "GraceEndsAt")
		local warning = ""
		if type(grace) == "number" and grace > 0 then
			warning = string.format("\nNobody is left to claim you. The dream ends in %d s.", math.max(0, math.ceil(grace - workspace:GetServerTimeNow())))
		end
		local releaseAt = attr(player, "ReleaseAt")
		if type(releaseAt) == "number" and releaseAt > 0 then
			lostText.Text = string.format("You are in Lost & Found. Your form comes through in %d s.\nA teammate at the desk outside or a Wake-Up Token is quicker.", math.max(0, math.ceil(releaseAt - workspace:GetServerTimeNow())))
		else
			lostText.Text = "You are in Lost & Found. A teammate can claim you at the desk outside, or you can wake yourself up." .. warning
		end
		reviveButton.Text = string.format("USE WAKE-UP TOKEN (%d)", reviveCount)
	end
end

-- Lays the HUD out for the screen it is on (see HudLayout). Cheap to call
-- often: it only touches the panels when the screen, the input type or the
-- card's fold state has changed.
local appliedKey = ""
-- The thumb buttons step aside while a panel that fills the screen is open, so
-- they neither cover its buttons nor get pressed through it.
local thumbButtons = false
local function showThumbButtons()
	local show = thumbButtons and not (shop.Visible or dreamMap.Visible or keypad.Visible)
	touchLight.Visible = show
	touchRun.Visible = show
	-- Calling out needs someone to hear it.
	touchCall.Visible = show and Config.CALL.enabled and attr(player, "Status") == "Active" and #Players:GetPlayers() > 1
end
-- Staff training: the step still to do, pinned above the messages inside a dream.
local showTraining: () -> ()
do
	local chip = Instance.new("Frame")
	chip.Name = "Training"
	chip.LayoutOrder = -1
	chip.Size = UDim2.new(1, 0, 0, 0)
	chip.AutomaticSize = Enum.AutomaticSize.Y
	chip.BackgroundTransparency = 1
	chip.Visible = false
	chip.Parent = toasts
	local label = Instance.new("TextLabel")
	label.Name = "Step"
	label.Text = ""
	label.Size = UDim2.new(1, 0, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundColor3 = BG
	label.BackgroundTransparency = 0.15
	label.BorderSizePixel = 0
	label.TextSize = 14
	label.TextColor3 = GOLD
	label.Font = Enum.Font.GothamBold
	label.TextWrapped = true
	round(label, 6)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 12)
	pad.Parent = label
	label.Parent = chip
	showTraining = function()
		local todo: Config.TrainingStep? = nil
		local done = 0
		if Config.TRAINING.enabled and attr(player, "Status") == "Active" and attr(state, "Phase") == "Dream" then
			local raw = attr(player, "Training")
			local have = if type(raw) == "string" then string.split(raw, ",") else {}
			for _, step in Config.TRAINING.steps do
				if table.find(have, step.id) then
					done += 1
				elseif not todo then
					todo = step
				end
			end
		end
		chip.Visible = todo ~= nil and not shop.Visible -- the shop's top row sits where this line does
		if todo then
			local how = if thumbButtons then todo.touch else todo.key
			label.Text = string.format("TRAINING %d/%d  ·  %s%s  ·  +%d", done + 1, #Config.TRAINING.steps, todo.text, if how then " (" .. how .. ")" else "", todo.tokens)
		end
	end
end
-- What's new: a notice for returning players, shown out in the lot until it is put away.
local showNews: () -> ()
do
	local lines = Config.NEWS.lines
	local news = panel(stage, UDim2.fromOffset(430, 98 + #lines * 24), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), true)
	news.Name = "News"
	news.Visible = false
	news.BackgroundTransparency = 0.04
	news.ZIndex = 45
	local heading = text(news, UDim2.new(1, -32, 0, 28), UDim2.fromOffset(16, 12), Config.NEWS.title, 18, PINK)
	heading.Font = Enum.Font.GothamBold
	heading.ZIndex = 46
	for i, line in lines do
		local row = text(news, UDim2.new(1, -32, 0, 22), UDim2.fromOffset(16, 22 + i * 24), "·  " .. line, 13, INK)
		row.Name = "Line" .. tostring(i)
		row.ZIndex = 46
	end
	local gotIt = button(news, UDim2.new(1, -32, 0, 32), UDim2.new(0, 16, 1, -44), "GOT IT", GOLD)
	gotIt.Name = "Ok"
	gotIt.ZIndex = 46
	local putAway = 0 -- the notice this player has just dismissed, before the server has said so
	gotIt.MouseButton1Click:Connect(function()
		putAway = Config.NEWS.id
		news.Visible = false
		net:FireServer("NewsSeen")
	end)
	showNews = function()
		local seen = attr(player, "News")
		news.Visible = Config.NEWS.enabled
			and type(seen) == "number"
			and seen < Config.NEWS.id
			and putAway < Config.NEWS.id
			and attr(player, "Status") == "Lobby"
			and not shop.Visible
			and not receipt.Visible
	end
end
local function onTouchScreen(): boolean
	if preview then
		return true
	end
	local preferred: any = nil
	pcall(function()
		preferred = (UserInputService :: any).PreferredInput
	end)
	if preferred ~= nil then
		return tostring(preferred) == "Enum.PreferredInput.Touch"
	end
	return UserInputService.TouchEnabled == true and UserInputService.KeyboardEnabled ~= true
end
local function screenSize(): Vector2
	if preview then
		return Vector2.new(preview[1], preview[2])
	end
	-- The stage is the screen minus any notch; before it has been measured, the camera will do.
	local measured: any = stage.AbsoluteSize
	if typeof(measured) == "Vector2" and measured.X > 0 and measured.Y > 0 then
		return measured
	end
	local camera = workspace.CurrentCamera
	return if camera then camera.ViewportSize else Vector2.new(1280, 720)
end
local function rect(inst: GuiObject, r: HudLayout.Rect)
	inst.AnchorPoint = Vector2.zero
	inst.Position = UDim2.fromOffset(math.floor(r.x + 0.5), math.floor(r.y + 0.5))
	inst.Size = UDim2.fromOffset(math.floor(r.w + 0.5), math.floor(r.h + 0.5))
end
local function rescale()
	local size = screenSize()
	local touch = onTouchScreen()
	local key = string.format("%d,%d,%s,%s", size.X, size.Y, tostring(touch), tostring(cardOpen))
	if key == appliedKey then
		return
	end
	appliedKey = key
	local layout = HudLayout.compute(size.X, size.Y, touch, cardOpen)
	local compact = layout.compact
	for _, scale in scales do
		scale.Scale = layout.factor
	end
	stage:SetAttribute("Layout", if compact then "phone" elseif touch then "tablet" else "desktop")

	-- Clock, pop-up messages, Lost & Found.
	top.Size = UDim2.fromOffset(layout.topWidth, HudLayout.TOP_HEIGHT)
	top.Position = UDim2.fromOffset(math.floor(layout.top.x + layout.top.w / 2 + 0.5), HudLayout.TOP_Y)
	toasts.Size = UDim2.fromOffset(math.floor(layout.toastWidth), 220)
	toasts.Position = UDim2.fromOffset(math.floor(layout.toasts.x + layout.toasts.w / 2 + 0.5), math.floor(layout.toasts.y + 0.5))
	lostPanel.Position = UDim2.new(0.5, 0, 1, -math.floor(layout.lostBottom + 0.5))

	-- Right-hand column: wallet, then the loyalty card.
	side.Position = UDim2.new(1, -HudLayout.SIDE_MARGIN, 0, layout.sideY)
	side.Size = UDim2.fromOffset(HudLayout.SIDE_WIDTH, layout.walletHeight + HudLayout.CARD_GAP + layout.cardHeight)
	wallet.Size = UDim2.new(1, 0, 0, layout.walletHeight)
	tokensLabel.Position = UDim2.fromOffset(12, if compact then 4 else 8)
	revivesLabel.Position = UDim2.fromOffset(12, if compact then 24 else 30)
	revivesLabel.Size = UDim2.new(1, -24, 0, if compact then 16 else 20)
	local buttonY = if compact then 42 else 56
	local buttonHeight = if compact then 34 else 30
	walletButtonY, walletButtonHeight = buttonY, buttonHeight
	placeWalletButtons()
	card.Position = UDim2.fromOffset(0, layout.walletHeight + HudLayout.CARD_GAP)
	card.Size = UDim2.new(1, 0, 0, layout.cardHeight)
	cardDetails = not compact or cardOpen
	foldButton.Visible = compact
	foldButton.Text = if cardOpen then "LESS" else "MORE"
	listTitle.Position = UDim2.fromOffset(12, if compact then 136 else 142)
	listLabel.Position = UDim2.fromOffset(12, if compact then 154 else 162)
	listLabel.Size = UDim2.new(1, -24, 0, if compact then 52 else 96)
	bonusLabel.Position = UDim2.fromOffset(12, if compact then 208 else 262)
	bonusLabel.Size = UDim2.new(1, -24, 0, if compact then 34 else 52)
	listLabel.Visible = cardDetails
	bonusLabel.Visible = cardDetails
	if not cardDetails then
		listTitle.Visible = false
	end

	-- Flashlight and run: keys and small buttons with a mouse, thumb buttons on touch.
	local barsX = if touch then 10 else 132
	power.Size = UDim2.fromOffset(if touch then HudLayout.POWER_TOUCH.X else HudLayout.POWER.X, HudLayout.POWER.Y)
	batteryLabel.Position = UDim2.fromOffset(barsX, 7)
	batteryBack.Position = UDim2.fromOffset(barsX, 26)
	staminaLabel.Position = UDim2.fromOffset(barsX, 48)
	staminaBack.Position = UDim2.fromOffset(barsX, 66)
	flashButton.Visible = not touch
	runButton.Visible = not touch
	shopButton.Text = if touch then "SHOP" else "SHOP  [B]"
	mapButton.Text = if touch then "MAP" else "MAP  [M]"
	thumbButtons = layout.light ~= nil and layout.run ~= nil
	if layout.light and layout.run then
		rect(touchLight, layout.light)
		rect(touchRun, layout.run)
		if layout.call then
			rect(touchCall, layout.call)
		end
	end
	showThumbButtons()
end
foldButton.MouseButton1Click:Connect(function()
	cardOpen = not cardOpen
	rescale()
end)
-- The exit opening is announced on the folded part of the card, so unfold it.
state:GetAttributeChangedSignal("ExitOpen"):Connect(function()
	if state:GetAttribute("ExitOpen") == true and not cardOpen then
		cardOpen = true
		rescale()
	end
end)

-- Studio test panel: only shown when the server says it is running in Roblox
-- Studio, and the server ignores these messages anywhere else.
local TEST_TOOLS = {
	{ "skip", "Open the doors now" },
	{ "stamp", "Stamp the next puzzle" },
	{ "tokens", "+500 Mall Tokens" },
	{ "manager", "Call the Night Manager" },
	{ "caught", "Get caught" },
	{ "flood", "Start a flash flood" },
	{ "close", "Close the mall in 10 s" },
	{ "deeper", "Next dream: one level down" },
	{ "modifier", "Next dream: next modifier" },
	{ "puzzles", "Next dream: next puzzle set" },
}
local testPanel = panel(gui, UDim2.fromOffset(190, 30 + (#TEST_TOOLS + 1) * 26), UDim2.new(0, 14, 0.5, 0), Vector2.new(0, 0.5), false)
testPanel.Name = "Test"
text(testPanel, UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 5), "STUDIO TEST TOOLS", 12, GOLD)
for i, tool in TEST_TOOLS do
	local b = button(testPanel, UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, 2 + i * 26), tool[2], PALE)
	b.Name = tool[1]
	b.TextSize = 12
	b.MouseButton1Click:Connect(function()
		net:FireServer("Debug", tool[1])
	end)
end
-- Phone preview (this screen only): shrinks the HUD to a phone's size and
-- switches it to the touch layout, with outlines where Roblox draws its own
-- touch controls. The 3D view behind stays full size. Press again for the next
-- size; after the last one it goes back to normal.
local PREVIEWS: { { any } } = {
	{ 844, 390, "phone 844 x 390" },
	{ 667, 375, "phone 667 x 375" },
	{ 640, 360, "phone 640 x 360" },
	{ 1180, 820, "tablet 1180 x 820" },
}
local previewIndex = 0
local previewButton = button(testPanel, UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, 2 + (#TEST_TOOLS + 1) * 26), "Preview: phone layout", GOLD)
previewButton.Name = "phone"
previewButton.TextSize = 12
local previewEdge = Instance.new("UIStroke")
previewEdge.Thickness = 2
previewEdge.Color = GOLD
previewEdge.Enabled = false
previewEdge.Parent = stage
local function previewMark(r: HudLayout.Rect, label: string)
	local mark = Instance.new("TextLabel")
	mark.Name = "PreviewMark"
	mark.Text = label
	mark.TextSize = 10
	mark.Font = Enum.Font.GothamBold
	mark.TextColor3 = GOLD
	mark.BackgroundColor3 = GOLD
	mark.BackgroundTransparency = 0.85
	mark.BorderSizePixel = 0
	mark.ZIndex = 45
	mark.Active = false
	mark.Position = UDim2.fromOffset(math.floor(r.x), math.floor(r.y))
	mark.Size = UDim2.fromOffset(math.floor(r.w), math.floor(r.h))
	mark.Parent = stage
end
previewButton.MouseButton1Click:Connect(function()
	previewIndex = (previewIndex + 1) % (#PREVIEWS + 1)
	for _, old in stage:GetChildren() do
		if old.Name == "PreviewMark" then
			old:Destroy()
		end
	end
	local chosen = PREVIEWS[previewIndex]
	if chosen then
		local width, height = chosen[1] :: number, chosen[2] :: number
		preview = { width, height }
		stage.AnchorPoint = Vector2.new(0.5, 0.5)
		stage.Position = UDim2.fromScale(0.5, 0.5)
		stage.Size = UDim2.fromOffset(width, height)
		stage.ClipsDescendants = true
		previewEdge.Enabled = true
		previewButton.Text = "Preview: " .. tostring(chosen[3])
		local layout = HudLayout.compute(width, height, true, false)
		if layout.jump then
			previewMark(layout.jump, "JUMP")
		end
		previewMark(layout.roblox, "ROBLOX MENU")
		previewMark({ x = 0, y = height / 3, w = width * 0.4, h = height * 2 / 3 }, "MOVE (thumb)")
	else
		preview = nil
		stage.AnchorPoint = Vector2.zero
		stage.Position = UDim2.fromScale(0, 0)
		stage.Size = UDim2.fromScale(1, 1)
		stage.ClipsDescendants = false
		previewEdge.Enabled = false
		previewButton.Text = "Preview: phone layout"
	end
	rescale()
end)
local function showTestPanel()
	testPanel.Visible = state:GetAttribute("Studio") == true
end
state:GetAttributeChangedSignal("Studio"):Connect(showTestPanel)
showTestPanel()
state:GetAttributeChangedSignal("LastError"):Connect(function()
	local problem = state:GetAttribute("LastError")
	if state:GetAttribute("Studio") == true and type(problem) == "string" and problem ~= "" then
		showToast("SCRIPT ERROR (see the Output window): " .. problem, "bad")
	end
end)

for _, name in { "Tokens", "Owned", "Beam", "Title", "Trail", "VIP", "LightSleeper", "Tasks", "SeasonTier", "SeasonInto", "SeasonGold", "WakeAll", "Starter", "Job", "Collected", "NightShift", "Training", "PayClaimed", "Awards", "DealDay", "Host", "SitOut", "Status" } do
	player:GetAttributeChangedSignal(name):Connect(function()
		if shop.Visible then
			rebuildShop()
		end
	end)
end

-- A DEAL tag on the shop button while today's deal is still there to be had,
-- out in the lot only. Looked at again when the day could have turned.
do
	local tag = Instance.new("TextLabel")
	tag.Name = "DealTag"
	tag.AnchorPoint = Vector2.new(1, 0)
	tag.Position = UDim2.new(1, 4, 0, -7)
	tag.Size = UDim2.fromOffset(38, 15)
	tag.BackgroundColor3 = GOLD
	tag.BorderSizePixel = 0
	tag.Font = Enum.Font.GothamBold
	tag.Text = "DEAL"
	tag.TextSize = 10
	tag.TextColor3 = Color3.fromRGB(12, 12, 14)
	tag.Visible = false
	round(tag, 4)
	tag.Parent = shopButton
	local function refresh()
		local day = attr(player, "DealDay")
		tag.Visible = Config.DEAL.enabled
			and type(day) == "number"
			and attr(state, "Phase") ~= "Dream"
			and not Config.deal(ownedSet(), day).sold
	end
	player:GetAttributeChangedSignal("DealDay"):Connect(refresh)
	state:GetAttributeChangedSignal("Phase"):Connect(refresh)
	task.spawn(function()
		while true do
			refresh()
			task.wait(60)
		end
	end)
end

-- The photo puzzle: everybody hears the shutter when a picture is taken.
state:GetAttributeChangedSignal("Photos"):Connect(function()
	local taken = attr(state, "Photos")
	if type(taken) == "number" and taken > 0 then
		play("Take", 1.7, 0.7)
	end
end)

state:GetAttributeChangedSignal("HoldDepth"):Connect(function()
	if shop.Visible then
		rebuildShop()
	end
end)
state:GetAttributeChangedSignal("HostSpecial"):Connect(function()
	if shop.Visible then
		rebuildShop()
	end
end)

local elapsed = 0
-- Dream Soda: for a few seconds the nearest puzzle pieces and batteries glow
-- through walls, and the world goes soft and swims a little.
local sodaBlur = Instance.new("BlurEffect")
sodaBlur.Name = "DreamSoda"
sodaBlur.Size = 0
sodaBlur.Enabled = false
sodaBlur.Parent = game:GetService("Lighting")
type Near = { part: BasePart, d: number }
local sodaGlows: { [Instance]: Highlight } = {}
local SODA_MAX_GLOWS = 24 -- Roblox draws at most 31 highlights at once
local BASE_FOV = 70
local function sodaLeft(): number
	local ends = attr(player, "SodaEndsAt")
	return if type(ends) == "number" and attr(player, "Status") == "Active" then ends - workspace:GetServerTimeNow() else 0
end
local function updateSoda()
	local left = sodaLeft()
	local wanted: { [Instance]: boolean } = {}
	if left > 0 then
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if root and root:IsA("BasePart") then
			local near: { Near } = {}
			for _, item in CollectionService:GetTagged("Findable") do
				if item:IsA("BasePart") and item.Parent and item.Transparency < 1 then
					table.insert(near, { part = item, d = (item.Position - root.Position).Magnitude })
				end
			end
			table.sort(near, function(a: Near, b: Near)
				return a.d < b.d
			end)
			for i = 1, math.min(SODA_MAX_GLOWS, #near) do
				wanted[near[i].part] = true
			end
		end
	end
	for item, glow in sodaGlows do
		if not wanted[item] then
			glow:Destroy()
			sodaGlows[item] = nil
		end
	end
	for item in wanted do
		if not sodaGlows[item] then
			local glow = Instance.new("Highlight")
			glow.Name = "SodaGlow"
			glow.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			glow.FillColor = Color3.fromRGB(150, 120, 255)
			glow.FillTransparency = 0.55
			glow.OutlineColor = Color3.fromRGB(255, 255, 255)
			glow.Adornee = item
			glow.Parent = item -- made on this client only, so only this player sees it
			sodaGlows[item] = glow
		end
	end
	sodaBlur.Enabled = left > 0
	sodaBlur.Size = if left > 0 then Config.SODA_BLUR else 0
end

-------------------------------------------------------------------------------
-- Dressing that moves: failing ceiling tubes, the ticker, the turning sign
-------------------------------------------------------------------------------
do
	type Tube = { panel: BasePart?, color: Color3, burstUntil: number, nextBurst: number, stepAt: number, on: boolean }
	local tubes: { [Instance]: Tube } = {}
	local tickers: { Instance } = {}
	local turning: { [Instance]: CFrame } = {}
	local turnCenter: Vector3? = nil
	local cameras: { Instance } = {} -- security camera heads, swung here from the server clock
	-- The warning while this player stands in a camera's light: a bar that fills
	-- as the camera makes up its mind, pinned above the messages, and a tick.
	local onCamera = Instance.new("Frame")
	onCamera.Name = "OnCamera"
	onCamera.LayoutOrder = -2
	onCamera.Size = UDim2.new(1, 0, 0, 26)
	onCamera.BackgroundColor3 = Color3.fromRGB(70, 10, 14)
	onCamera.BackgroundTransparency = 0.1
	onCamera.BorderSizePixel = 0
	onCamera.Visible = false
	round(onCamera, 6)
	onCamera.Parent = toasts
	local cameraFill = Instance.new("Frame")
	cameraFill.Name = "Fill"
	cameraFill.Size = UDim2.fromScale(0, 1)
	cameraFill.BackgroundColor3 = BAD
	cameraFill.BackgroundTransparency = 0.35
	cameraFill.BorderSizePixel = 0
	round(cameraFill, 6)
	cameraFill.Parent = onCamera
	local cameraText = text(onCamera, UDim2.fromScale(1, 1), UDim2.new(), "ON CAMERA  ·  GET OUT OF THE RED LIGHT", 14, INK, Enum.TextXAlignment.Center)
	cameraText.Font = Enum.Font.GothamBold
	cameraText.ZIndex = 2
	local watchedFor = 0 -- seconds this player has been in a camera's light
	local watchedAt = os.clock()
	local nextTick = 0
	local dressAt = 0
	local lowDetail = false
	local TUBE_OFF = Color3.fromRGB(24, 24, 28)

	-- Once a second: pick up whatever the new dream brought, and keep phones light.
	local function findDressing()
		tickers = CollectionService:GetTagged("Ticker")
		cameras = CollectionService:GetTagged("SecurityCamera")
		for light in tubes do
			if light.Parent == nil then
				tubes[light] = nil
			end
		end
		for _, light in CollectionService:GetTagged("Faulty") do
			if tubes[light] == nil then
				local panel = light.Parent
				local part = if panel and panel:IsA("BasePart") then panel else nil
				tubes[light] = { panel = part, color = if part then part.Color else TUBE_OFF, burstUntil = 0, nextBurst = os.clock() + 1 + math.random() * 6, stepAt = 0, on = true }
			end
		end

		for part in turning do
			if part.Parent == nil then
				turning[part] = nil
				turnCenter = nil
			end
		end
		for _, part in CollectionService:GetTagged("Turning") do
			if part:IsA("BasePart") and turning[part] == nil then
				turning[part] = part.CFrame
				if part.Name == "AtriumSign" then
					turnCenter = part.Position
				end
			end
		end

		-- Phones and tablets: no shadows from the ceiling lights, no dust.
		local low = onTouchScreen()
		if low or lowDetail then
			for _, light in CollectionService:GetTagged("MallLight") do
				if light:IsA("PointLight") then
					local want = (not low or Config.LOOK.touchShadows) and Config.LIGHT_SHADOWS and light.Range >= 24
					if light.Shadows ~= want then
						light.Shadows = want
					end
				end
			end
			for _, dust in CollectionService:GetTagged("Dust") do
				if dust:IsA("ParticleEmitter") then
					dust.Enabled = not low or Config.LOOK.touchDust
				end
			end
		end
		lowDetail = low
	end

	local function moveDressing(now: number)
		-- A failing tube is on most of the time, then stutters for a moment.
		for light, tube in tubes do
			if not light:IsA("Light") or light:GetAttribute("Lit") ~= true then
				continue
			end
			if now >= tube.nextBurst then
				tube.burstUntil = now + 0.3 + math.random() * 1.1
				tube.nextBurst = tube.burstUntil + 2 + math.random() * 9
			end
			local on = true
			if now < tube.burstUntil then
				if now < tube.stepAt then
					continue
				end
				tube.stepAt = now + 0.05 + math.random() * 0.08
				on = math.random() < 0.5
			end
			if on ~= tube.on then
				tube.on = on
				light.Enabled = on
				local panel = tube.panel
				if panel then
					panel.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
					panel.Color = if on then tube.color else TUBE_OFF
				end
			end
		end

		-- The ticker: one long line, right to left, round and round.
		for _, item in tickers do
			if item:IsA("TextLabel") then
				local span = item:GetAttribute("Span")
				local window = item:GetAttribute("Window")
				if type(span) == "number" and type(window) == "number" then
					item.Position = UDim2.new(0, math.floor(window - (now * 70) % (span + window)), 0, 0)
				end
			end
		end

		-- The atrium sign and its frame turn together, slowly.
		local center = turnCenter
		if center then
			local spin = CFrame.new(center) * CFrame.Angles(0, now * 0.12, 0)
			for part, home in turning do
				if part:IsA("BasePart") then
					part.CFrame = spin * CFrame.new(home.Position - center)
				end
			end
		end

		-- Security cameras swing with the server clock, so the red light is exactly
		-- where the server is looking. A camera that has just reported someone is dark.
		local serverNow = workspace:GetServerTimeNow()
		local character = player.Character
		local me = if character then character:FindFirstChild("HumanoidRootPart") else nil
		local exposed = me ~= nil and me:IsA("BasePart") and attr(player, "Status") == "Active" and attr(player, "Hidden") ~= true
		local inLight = false
		for _, head in cameras do
			local yaw, phase, pitch = head:GetAttribute("Yaw"), head:GetAttribute("Phase"), head:GetAttribute("Pitch")
			if head:IsA("BasePart") and head.Parent and type(yaw) == "number" and type(phase) == "number" and type(pitch) == "number" then
				local facing = Config.cameraYaw(yaw, phase, serverNow)
				head.CFrame = CFrame.new(head.Position) * CFrame.Angles(0, facing, 0) * CFrame.Angles(-pitch, 0, 0)
				local light = head:FindFirstChild("Sweep")
				local rest = head:GetAttribute("RestUntil")
				local resting = type(rest) == "number" and rest > serverNow
				if light and light:IsA("SpotLight") then
					light.Enabled = not resting
				end
				if exposed and not resting and me and me:IsA("BasePart") and Config.cameraSees(head.Position, facing, me.Position) then
					inLight = true
				end
			end
		end
		-- The warning: how long this player has been in a light, against how long a camera needs.
		local step = math.clamp(now - watchedAt, 0, 0.25)
		watchedAt = now
		watchedFor = if inLight then watchedFor + step else 0
		onCamera.Visible = inLight
		if inLight then
			cameraFill.Size = UDim2.fromScale(math.clamp(watchedFor / Config.cameraSeconds(attr(player, "Job")), 0, 1), 1)
			if now >= nextTick then
				nextTick = now + 0.22
				play("Click", 2, 0.5)
			end
		end
	end

	local nextThump = 0
	local ambienceOn = false
	RunService.RenderStepped:Connect(function(dt: number)
		local frameAt = os.clock()
		if frameAt >= dressAt then
			dressAt = frameAt + 1
			findDressing()
		end
		moveDressing(frameAt)

		-- Dream Soda makes the view swim.
		local camera = workspace.CurrentCamera
		if camera then
			camera.FieldOfView = if sodaLeft() > 0 then BASE_FOV + 5 * math.sin(os.clock() * 2.4) else BASE_FOV
		end

		-- Fear: the screen reddens and pulses as the Night Manager gets close.
		local strength = 0
		local status = attr(player, "Status")
		local managerPos = attr(state, "ManagerPos")
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if status == "Active" and attr(state, "Phase") == "Dream" and typeof(managerPos) == "Vector3" and root and root:IsA("BasePart") then
			local distance = (root.Position - managerPos).Magnitude
			local secondPos = attr(state, "ManagerPos2")
			if typeof(secondPos) == "Vector3" then
				distance = math.min(distance, (root.Position - secondPos).Magnitude)
			end
			local reach = if Config.JOB.enabled and attr(player, "Job") == "job_lookout" then 70 * Config.JOB.hearing else 70
			strength = math.clamp(1 - distance / reach, 0, 1)
		end
		local pulse = 0.65 + 0.35 * math.sin(os.clock() * (4 + strength * 8))
		tint.BackgroundTransparency = 1 - 0.32 * strength * pulse

		-- An arcade game in progress covers the sound of anything coming.
		local heard = if arcadeOpen then 0 else strength
		if arcadeOpen then
			updateArcade()
		end
		local heartbeat = sounds.Heartbeat
		if heartbeat then
			heartbeat.Volume = heard * Config.SOUND.heartbeatVolume
			heartbeat.PlaybackSpeed = 0.85 + 0.45 * heard -- the pulse quickens as he gets closer
			if heard > 0.05 and not heartbeat.IsPlaying then
				heartbeat:Play()
			elseif heard <= 0.05 and heartbeat.IsPlaying then
				heartbeat:Stop()
			end
		elseif heard > 0.08 and os.clock() >= nextThump then
			-- No heartbeat audio set: thump the built-in bass note, faster as it gets closer.
			nextThump = os.clock() + 1.2 - 0.8 * heard
			play("Thump", 0.7, 0.2 + 0.6 * heard)
		end

		updateGuide()

		elapsed += dt
		if elapsed >= 0.2 then
			updateSoda()
			elapsed = 0
			refresh()
			rescale()
			showThumbButtons()
			showTraining()
			showNews()
			showScareButton()
			showInviteButton()
			if receipt.Visible and attr(player, "Status") == "Active" then
				hideReceipt() -- the next dream has started
			end
			trackPlan()
			if os.clock() >= nextRing then
				for _, lamp in CollectionService:GetTagged("PayPhone") do
					if lamp:IsA("BasePart") and lamp:GetAttribute("Ringing") == true then
						nextRing = os.clock() + 2.4
						ringAt(lamp)
					end
				end
			end
			local ambience = sounds.Ambience
			local want = status == "Active" or status == "Lost"
			if ambience and want ~= ambienceOn then
				ambienceOn = want
				if want then
					ambience:Play()
				else
					ambience:Stop()
				end
			end
		end
	end)

	refresh()
	rescale()
end

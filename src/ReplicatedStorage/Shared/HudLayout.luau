--!strict
-- Where the HUD goes for a given screen, as plain numbers, so it can be checked
-- for every phone size without owning the phones. The client applies the
-- result; tests/playthrough.luau checks that nothing overlaps.
--
-- Every rect is in pixels from the top-left corner of the area the HUD is drawn
-- in (the screen minus any notch). "Base" sizes are the HUD's design sizes; a
-- panel is drawn at base size times `factor`.
local HudLayout = {}

export type Rect = { x: number, y: number, w: number, h: number }
export type Result = {
	factor: number, -- how much the panels are scaled
	compact: boolean, -- a phone-sized screen: the loyalty card starts folded
	touch: boolean,
	topWidth: number, -- base width of the clock panel
	walletHeight: number, -- base heights of the right-hand column
	cardHeight: number,
	sideY: number, -- pixels from the top to the right-hand column
	toastWidth: number, -- base width of the pop-up message column
	lostBottom: number, -- pixels the Lost & Found panel sits above the bottom
	top: Rect,
	side: Rect, -- wallet and loyalty card together, as currently folded or open
	sideOpen: Rect, -- the same with the card unfolded
	toasts: Rect,
	power: Rect,
	lost: Rect,
	jump: Rect?, -- Roblox's own jump button, on touch screens
	light: Rect?, -- our flashlight and run buttons, on touch screens
	run: Rect?,
	call: Rect?, -- "over here": the third thumb button, left of the flashlight
	roblox: Rect, -- Roblox's menu and chat buttons, top-left
}

-- Design sizes.
HudLayout.SIDE_WIDTH = 300
HudLayout.SIDE_MARGIN = 14
HudLayout.TOP_HEIGHT = 84
HudLayout.TOP_Y = 14
HudLayout.POWER = Vector2.new(260, 86)
HudLayout.POWER_TOUCH = Vector2.new(138, 86) -- bars only; the buttons move to the thumb
HudLayout.LOST = Vector2.new(440, 128)
HudLayout.WALLET_HEIGHT = 96
HudLayout.WALLET_HEIGHT_COMPACT = 82
HudLayout.CARD_HEIGHT = 322
HudLayout.CARD_HEIGHT_FOLDED = 142 -- title and the three stamps
HudLayout.CARD_HEIGHT_COMPACT = 244 -- unfolded on a phone: a tighter list and bonus
HudLayout.CARD_GAP = 8
-- Panels that open over the middle of the screen; they must fit on every device.
HudLayout.MODALS = {
	Shop = Vector2.new(580, 460),
	Map = Vector2.new(572, 404),
	Keypad = Vector2.new(250, 372),
}

-- Roblox's jump button, as its PlayerModule places it.
local function jumpButton(w: number, h: number): Rect
	if math.min(w, h) <= 500 then
		return { x = w - 95, y = h - 90, w = 70, h = 70 }
	end
	return { x = w - 170, y = h - 210, w = 120, h = 120 }
end

function HudLayout.overlaps(a: Rect, b: Rect): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

-- w, h: the size of the area the HUD is drawn in. touch: fingers, not a mouse.
-- cardOpen: the player has unfolded the loyalty card (only matters on a phone).
function HudLayout.compute(w: number, h: number, touch: boolean, cardOpen: boolean): Result
	local compact = h < 520
	-- A phone is small in pixels but held close, so it gets larger panels for
	-- its size than a small desktop window does. 13 px text stays above 9 px.
	local factor = if compact then math.clamp(h / 470, 0.7, 1) else math.clamp(h / 720, 0.55, 1.15)

	local walletHeight = if compact then HudLayout.WALLET_HEIGHT_COMPACT else HudLayout.WALLET_HEIGHT
	local openHeight = if compact then HudLayout.CARD_HEIGHT_COMPACT else HudLayout.CARD_HEIGHT
	local cardHeight = if compact and not cardOpen then HudLayout.CARD_HEIGHT_FOLDED else openHeight
	-- Roblox's buttons are top-left only, so on a phone the column can start at the top.
	local sideY = if compact then 10 else 66
	local sideWidth = HudLayout.SIDE_WIDTH * factor
	local sideLeft = w - HudLayout.SIDE_MARGIN - sideWidth
	local function sideRect(card: number): Rect
		return { x = sideLeft, y = sideY, w = sideWidth, h = (walletHeight + HudLayout.CARD_GAP + card) * factor }
	end

	-- The clock sits in the middle unless the right-hand column is in the way.
	local topWidth = if compact then 260 else 340
	local topPixels = topWidth * factor
	local topCentre = math.min(w / 2, sideLeft - 8 - topPixels / 2)
	local top: Rect = { x = topCentre - topPixels / 2, y = HudLayout.TOP_Y, w = topPixels, h = HudLayout.TOP_HEIGHT * factor }

	-- Pop-up messages: under the clock, in whatever width is free left of the column.
	local toastY = math.max(if compact then 0 else 110, top.y + top.h + 8)
	local free = sideLeft - 12 - 12
	local toastPixels = math.min(560 * factor, free)
	local toastCentre = if toastPixels < 560 * factor or w / 2 + toastPixels / 2 > sideLeft - 12 then 12 + free / 2 else w / 2
	local toasts: Rect = { x = toastCentre - toastPixels / 2, y = toastY, w = toastPixels, h = 220 * factor }

	local powerBase = if touch then HudLayout.POWER_TOUCH else HudLayout.POWER
	local power: Rect = { x = w / 2 - powerBase.X * factor / 2, y = h - 18 - powerBase.Y * factor, w = powerBase.X * factor, h = powerBase.Y * factor }
	local call: Rect? = nil

	local jump: Rect? = nil
	local light: Rect? = nil
	local run: Rect? = nil
	local lostBottom = 86
	if touch then
		local j = jumpButton(w, h)
		jump = j
		-- Two round buttons in a row to the left of jump, under the right thumb.
		local size = if j.w <= 70 then 62 else 84
		local gap = if j.w <= 70 then 13 else 20
		local y = j.y + j.h - size
		local runRect: Rect = { x = j.x - gap - size, y = y, w = size, h = size }
		run = runRect
		local lightRect: Rect = { x = runRect.x - gap - size, y = y, w = size, h = size }
		light = lightRect
		-- The call button continues the row. The only free space above it is
		-- where the loyalty card unfolds, so on narrow screens the battery and
		-- stamina bars slide left to make room instead.
		local callRect: Rect = { x = lightRect.x - gap - size, y = y, w = size, h = size }
		call = callRect
		power.x = math.min(power.x, callRect.x - 12 - power.w)
		lostBottom = h - y + 8
	end
	-- Lost & Found sits above the power panel, and above the thumb buttons.
	lostBottom = math.max(lostBottom, 18 + power.h + 8)
	local lost: Rect = { x = w / 2 - HudLayout.LOST.X * factor / 2, y = h - lostBottom - HudLayout.LOST.Y * factor, w = HudLayout.LOST.X * factor, h = HudLayout.LOST.Y * factor }

	return {
		factor = factor,
		compact = compact,
		touch = touch,
		topWidth = topWidth,
		walletHeight = walletHeight,
		cardHeight = cardHeight,
		sideY = sideY,
		toastWidth = toastPixels / factor,
		lostBottom = lostBottom,
		top = top,
		side = sideRect(cardHeight),
		sideOpen = sideRect(openHeight),
		toasts = toasts,
		power = power,
		lost = lost,
		jump = jump,
		light = light,
		run = run,
		call = call,
		roblox = { x = 0, y = 0, w = 176, h = 58 },
	}
end

return HudLayout

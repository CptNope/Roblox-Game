--!strict
-- Pure layout logic for the mall grid: which cell is what, where the doors and
-- shutters are, and path-finding over cells. No Roblox instances are used here,
-- so this file can be unit-tested outside Roblox (see tests/layout_test.luau).
--
-- Grid: x = 1..7 (west to east), z = 0..7 (north to south).
--   corridors form a 3 x 3 lattice (x or z in {2, 4, 6}, between 2 and 6)
--   the supermarket fills x = 3..5, z = 0..1 at the north end
--   the exit is (4,7), security office (1,4), lost and found (7,4)
--   every other cell touching a corridor is a store

local Layout = {}

Layout.CELL = 40 -- studs per cell

export type Rng = { NextInteger: (self: any, min: number, max: number) -> number }
export type Cell = {
	x: number,
	z: number,
	key: string,
	kind: string, -- "corridor" | "store" | "super" | "exit" | "security" | "lost" | "maint"
	theme: number, -- index into Config.Themes for stores, 0 otherwise
}
export type Gate = { edge: string, ax: number, az: number, bx: number, bz: number }
export type MallLayout = {
	cells: { [string]: Cell },
	doors: { [string]: string }, -- edge key -> "door" | "wide" | "locked" | "bars" | "exit"
	gates: { Gate },
	stores: { Cell }, -- themed stores, in a stable shuffled order
	corridors: { Cell },
	maint: Cell,
	atrium: string,
	exitKey: string,
	securityKey: string,
	lostKey: string,
}

local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
Layout.DIRS = DIRS

function Layout.key(x: number, z: number): string
	return x .. "," .. z
end

function Layout.edge(ax: number, az: number, bx: number, bz: number): string
	if ax > bx or (ax == bx and az > bz) then
		ax, az, bx, bz = bx, bz, ax, az
	end
	return ax .. "," .. az .. "|" .. bx .. "," .. bz
end

function Layout.edgeOf(a: Cell, b: Cell): string
	return Layout.edge(a.x, a.z, b.x, b.z)
end

-- World X/Z of a cell's centre.
function Layout.center(x: number, z: number): (number, number)
	return (x - 0.5) * Layout.CELL, (z + 0.5) * Layout.CELL
end

-- Which cell a world position is in (may be outside the mall).
function Layout.cellAt(wx: number, wz: number): (number, number)
	return math.floor(wx / Layout.CELL) + 1, math.floor(wz / Layout.CELL)
end

function Layout.shuffle<T>(list: { T }, rng: Rng)
	for i = #list, 2, -1 do
		local j = rng:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
end

function Layout.generate(rng: Rng, themeCount: number): MallLayout
	local cells: { [string]: Cell } = {}
	local function add(x: number, z: number, kind: string): Cell
		local c: Cell = { x = x, z = z, key = Layout.key(x, z), kind = kind, theme = 0 }
		cells[c.key] = c
		return c
	end

	for x = 2, 6 do
		for z = 2, 6 do
			if x % 2 == 0 or z % 2 == 0 then
				add(x, z, "corridor")
			else
				add(x, z, "store")
			end
		end
	end
	for z = 2, 6 do
		add(1, z, "store")
		add(7, z, "store")
	end
	for x = 2, 6 do
		add(x, 7, "store")
		if x < 3 or x > 5 then
			add(x, 1, "store")
		end
	end
	for x = 3, 5 do
		add(x, 0, "super")
		add(x, 1, "super")
	end
	cells["4,7"].kind = "exit"
	cells["1,4"].kind = "security"
	cells["7,4"].kind = "lost"

	-- Stable ordering (pairs order is not guaranteed).
	local ordered: { Cell } = {}
	for _, c in cells do
		table.insert(ordered, c)
	end
	table.sort(ordered, function(a: Cell, b: Cell)
		if a.x ~= b.x then
			return a.x < b.x
		end
		return a.z < b.z
	end)

	local stores: { Cell } = {}
	local corridors: { Cell } = {}
	local outer: { Cell } = {}
	for _, c in ordered do
		if c.kind == "store" then
			table.insert(stores, c)
			if c.x == 1 or c.x == 7 or c.z == 1 or c.z == 7 then
				table.insert(outer, c)
			end
		elseif c.kind == "corridor" then
			table.insert(corridors, c)
		end
	end

	-- One outer store becomes the maintenance room.
	local maint = outer[rng:NextInteger(1, #outer)]
	maint.kind = "maint"
	local themed: { Cell } = {}
	for _, c in stores do
		if c ~= maint then
			table.insert(themed, c)
		end
	end
	Layout.shuffle(themed, rng)
	local themeIds: { number } = {}
	for i = 1, themeCount do
		themeIds[i] = i
	end
	Layout.shuffle(themeIds, rng)
	for i, c in themed do
		c.theme = themeIds[((i - 1) % themeCount) + 1]
	end

	-- Doors: every non-corridor room opens onto the corridors next to it.
	local doors: { [string]: string } = {}
	local doorKind = { store = "door", maint = "door", security = "locked", lost = "bars", exit = "exit" }
	for _, c in ordered do
		local kind = doorKind[c.kind]
		if kind then
			local adj: { Cell } = {}
			for _, d in DIRS do
				local n = cells[Layout.key(c.x + d[1], c.z + d[2])]
				if n and n.kind == "corridor" then
					table.insert(adj, n)
				end
			end
			-- Stores inside the lattice touch four corridors: give them two doors,
			-- which makes them shortcuts.
			if #adj > 2 then
				Layout.shuffle(adj, rng)
				adj = { adj[1], adj[2] }
			end
			for _, n in adj do
				doors[Layout.edgeOf(c, n)] = kind
			end
		end
	end
	doors[Layout.edge(4, 1, 4, 2)] = "wide" -- supermarket entrance

	-- Shutters: one per corridor segment between two junctions.
	local gates: { Gate } = {}
	local function gate(ax: number, az: number, bx: number, bz: number)
		table.insert(gates, { edge = Layout.edge(ax, az, bx, bz), ax = ax, az = az, bx = bx, bz = bz })
	end
	for _, z in { 2, 4, 6 } do
		gate(2, z, 3, z)
		gate(4, z, 5, z)
	end
	for _, x in { 2, 4, 6 } do
		gate(x, 2, x, 3)
		gate(x, 4, x, 5)
	end

	return {
		cells = cells,
		doors = doors,
		gates = gates,
		stores = themed,
		corridors = corridors,
		maint = maint,
		atrium = "4,4",
		exitKey = "4,7",
		securityKey = "1,4",
		lostKey = "7,4",
	}
end

-- Can something walk from cell a to the neighbouring cell b?
function Layout.traversable(layout: MallLayout, a: Cell, b: Cell, closed: { [string]: boolean }): boolean
	local e = Layout.edgeOf(a, b)
	if a.kind == "corridor" and b.kind == "corridor" then
		return not closed[e]
	end
	if a.kind == "super" and b.kind == "super" then
		return true
	end
	local door = layout.doors[e]
	return door == "door" or door == "wide"
end

function Layout.neighbors(layout: MallLayout, key: string, closed: { [string]: boolean }): { string }
	local out: { string } = {}
	local c = layout.cells[key]
	if not c then
		return out
	end
	for _, d in DIRS do
		local n = layout.cells[Layout.key(c.x + d[1], c.z + d[2])]
		if n and Layout.traversable(layout, c, n, closed) then
			table.insert(out, n.key)
		end
	end
	return out
end

-- Breadth-first path of cell keys from `from` to `to` (both included), or nil.
function Layout.path(layout: MallLayout, from: string, to: string, closed: { [string]: boolean }): { string }?
	if not layout.cells[from] or not layout.cells[to] then
		return nil
	end
	if from == to then
		return { from }
	end
	local prev: { [string]: string } = { [from] = from }
	local queue = { from }
	local head = 1
	while head <= #queue do
		local cur = queue[head]
		head += 1
		for _, n in Layout.neighbors(layout, cur, closed) do
			if not prev[n] then
				prev[n] = cur
				if n == to then
					local path = { to }
					local at = to
					while at ~= from do
						at = prev[at]
						table.insert(path, 1, at)
					end
					return path
				end
				table.insert(queue, n)
			end
		end
	end
	return nil
end

-- True when every corridor cell can still be reached from the atrium.
function Layout.corridorsConnected(layout: MallLayout, closed: { [string]: boolean }): boolean
	local seen: { [string]: boolean } = { [layout.atrium] = true }
	local queue = { layout.atrium }
	local head = 1
	local count = 1
	while head <= #queue do
		local cur = queue[head]
		head += 1
		for _, n in Layout.neighbors(layout, cur, closed) do
			if not seen[n] and layout.cells[n].kind == "corridor" then
				seen[n] = true
				count += 1
				table.insert(queue, n)
			end
		end
	end
	return count == #layout.corridors
end

-- Pick `count` shutters to close without cutting any corridor off.
function Layout.pickClosedGates(layout: MallLayout, rng: Rng, count: number): { [string]: boolean }
	local edges: { string } = {}
	for _, g in layout.gates do
		table.insert(edges, g.edge)
	end
	-- If that many cannot be closed without cutting the corridors apart, close
	-- as many as can be.
	for wanted = math.min(count, #edges), 1, -1 do
		for _ = 1, 40 do
			Layout.shuffle(edges, rng)
			local closed: { [string]: boolean } = {}
			for i = 1, wanted do
				closed[edges[i]] = true
			end
			if Layout.corridorsConnected(layout, closed) then
				return closed
			end
		end
	end
	return {}
end

return Layout

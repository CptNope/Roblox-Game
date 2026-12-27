-- A small stand-in for the Roblox engine, enough to run the EVERMALL server
-- scripts under the plain `luau` command line: datatypes with real maths,
-- an instance tree, signals, a virtual-time task scheduler and ray casting
-- against boxes. It exists so the game logic can be played through by bots
-- before anyone opens Roblox Studio. It is not shipped in the place file.

local NOW = 0
local failures = {}

local function fail(message)
	table.insert(failures, message)
	print("FAIL: " .. message)
end

-------------------------------------------------------------------------------
-- Vector3
-------------------------------------------------------------------------------
local V3 = {}
local function vec(x, y, z)
	return setmetatable({ X = x, Y = y, Z = z }, V3)
end
V3.__index = function(v, k)
	if k == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
	elseif k == "Unit" then
		local m = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
		return vec(v.X / m, v.Y / m, v.Z / m)
	end
	return rawget(V3, k)
end
V3.__add = function(a, b)
	return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
V3.__sub = function(a, b)
	return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
V3.__unm = function(a)
	return vec(-a.X, -a.Y, -a.Z)
end
V3.__mul = function(a, b)
	if type(a) == "number" then
		return vec(a * b.X, a * b.Y, a * b.Z)
	elseif type(b) == "number" then
		return vec(a.X * b, a.Y * b, a.Z * b)
	end
	return vec(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V3.__div = function(a, b)
	return vec(a.X / b, a.Y / b, a.Z / b)
end
V3.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y and a.Z == b.Z
end
function V3.Dot(a, b)
	return a.X * b.X + a.Y * b.Y + a.Z * b.Z
end
function V3.Cross(a, b)
	return vec(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X)
end
function V3.Lerp(a, b, t)
	return a + (b - a) * t
end
local realTypeof = typeof
typeof = function(value)
	if getmetatable(value) == V3 then
		return "Vector3"
	end
	return realTypeof(value)
end
Vector3 = { new = function(x, y, z)
	return vec(x or 0, y or 0, z or 0)
end, zero = vec(0, 0, 0) }
Vector2 = { new = function(x, y)
	return { X = x or 0, Y = y or 0 }
end }

-------------------------------------------------------------------------------
-- CFrame: position p and three axis columns (right, up, back)
-------------------------------------------------------------------------------
local CF = {}
local function cf(p, r, u, b)
	return setmetatable({ p = p, r = r, u = u, b = b }, CF)
end
CF.__index = function(c, k)
	if k == "Position" then
		return c.p
	elseif k == "LookVector" then
		return -c.b
	elseif k == "RightVector" then
		return c.r
	elseif k == "UpVector" then
		return c.u
	elseif k == "X" then
		return c.p.X
	elseif k == "Y" then
		return c.p.Y
	elseif k == "Z" then
		return c.p.Z
	end
	return rawget(CF, k)
end
local function rotate(c, v)
	return c.r * v.X + c.u * v.Y + c.b * v.Z
end
CF.__mul = function(a, b)
	if getmetatable(b) == V3 then
		return a.p + rotate(a, b)
	end
	return cf(a.p + rotate(a, b.p), rotate(a, b.r), rotate(a, b.u), rotate(a, b.b))
end
function CF.Inverse(c)
	local r = vec(c.r.X, c.u.X, c.b.X)
	local u = vec(c.r.Y, c.u.Y, c.b.Y)
	local b = vec(c.r.Z, c.u.Z, c.b.Z)
	local inv = cf(vec(0, 0, 0), r, u, b)
	inv.p = -rotate(inv, c.p)
	return inv
end
function CF.PointToObjectSpace(c, v)
	local d = v - c.p
	return vec(d:Dot(c.r), d:Dot(c.u), d:Dot(c.b))
end
function CF.VectorToObjectSpace(c, v)
	return vec(v:Dot(c.r), v:Dot(c.u), v:Dot(c.b))
end
CFrame = {
	new = function(x, y, z)
		local p
		if x == nil then
			p = vec(0, 0, 0)
		elseif type(x) == "number" then
			p = vec(x, y, z)
		else
			p = x
		end
		return cf(p, vec(1, 0, 0), vec(0, 1, 0), vec(0, 0, 1))
	end,
	Angles = function(rx, ry, rz)
		local function rot(axis, a)
			local c, s = math.cos(a), math.sin(a)
			if axis == "x" then
				return cf(vec(0, 0, 0), vec(1, 0, 0), vec(0, c, s), vec(0, -s, c))
			elseif axis == "y" then
				return cf(vec(0, 0, 0), vec(c, 0, -s), vec(0, 1, 0), vec(s, 0, c))
			end
			return cf(vec(0, 0, 0), vec(c, s, 0), vec(-s, c, 0), vec(0, 0, 1))
		end
		return rot("x", rx) * rot("y", ry) * rot("z", rz)
	end,
	lookAt = function(at, target)
		local look = (target - at).Unit
		local right = look:Cross(vec(0, 1, 0)).Unit
		local up = right:Cross(look)
		return cf(at, right, up, -look)
	end,
}

-------------------------------------------------------------------------------
-- Other datatypes (only what the server touches)
-------------------------------------------------------------------------------
local C3 = {}
C3.__index = C3
local function col(r, g, b)
	return setmetatable({ R = r, G = g, B = b }, C3)
end
function C3.Lerp(a, b, t)
	return col(a.R + (b.R - a.R) * t, a.G + (b.G - a.G) * t, a.B + (b.B - a.B) * t)
end
C3.__eq = function(a, b)
	return math.abs(a.R - b.R) < 1e-6 and math.abs(a.G - b.G) < 1e-6 and math.abs(a.B - b.B) < 1e-6
end
Color3 = {
	new = function(r, g, b)
		return col(r or 0, g or 0, b or 0)
	end,
	fromRGB = function(r, g, b)
		return col(r / 255, g / 255, b / 255)
	end,
	fromHSV = function(h, s, v)
		return col(v, v * (1 - s), h)
	end,
}
UDim = { new = function(s, o)
	return { Scale = s, Offset = o }
end }
-- UDim2 values keep their four numbers in order and also answer .X.Scale and so on.
local function udim2(xs, xo, ys, yo)
	xs, xo, ys, yo = xs or 0, xo or 0, ys or 0, yo or 0
	return { xs, xo, ys, yo, X = { Scale = xs, Offset = xo }, Y = { Scale = ys, Offset = yo } }
end
UDim2 = {
	new = function(xs, xo, ys, yo)
		return udim2(xs, xo, ys, yo)
	end,
	fromScale = function(x, y)
		return udim2(x, 0, y, 0)
	end,
	fromOffset = function(x, y)
		return udim2(0, x, 0, y)
	end,
}
NumberRange = { new = function(min, max)
	return { Min = min, Max = max or min }
end }
ColorSequence = { new = function(c)
	return { color = c }
end }
NumberSequenceKeypoint = { new = function(t, v)
	return { Time = t, Value = v }
end }
NumberSequence = { new = function(...)
	return { ... }
end }
TweenInfo = { new = function(...)
	return { ... }
end }
RaycastParams = { new = function()
	return {}
end }

local enumCache = {}
Enum = setmetatable({}, {
	__index = function(_, typeName)
		local t = enumCache[typeName]
		if not t then
			t = setmetatable({}, {
				__index = function(self, item)
					local v = { Name = item, EnumType = typeName }
					rawset(self, item, v)
					return v
				end,
			})
			enumCache[typeName] = t
		end
		return t
	end,
})

-- Deterministic random numbers with Roblox's Random interface.
local Rand = {}
Rand.__index = Rand
local seedCounter = 12345
function Rand:_next()
	self.s = (self.s * 48271) % 2147483647
	return self.s / 2147483647
end
function Rand:NextInteger(a, b)
	return a + math.floor(self:_next() * (b - a + 1))
end
function Rand:NextNumber(a, b)
	if a == nil then
		return self:_next()
	end
	return a + self:_next() * (b - a)
end
Random = {
	new = function(seed)
		if seed == nil then
			seedCounter += 7919
			seed = seedCounter
		end
		local r = setmetatable({ s = seed % 2147483647 }, Rand)
		if r.s == 0 then
			r.s = 1
		end
		r:_next()
		r:_next()
		return r
	end,
}

-------------------------------------------------------------------------------
-- Virtual-time scheduler
-------------------------------------------------------------------------------
local sleepers = {}
local function resume(thread, ...)
	local ok, err = coroutine.resume(thread, ...)
	if not ok then
		fail("script error: " .. tostring(err) .. "\n" .. debug.traceback(thread))
	end
end
task = {
	spawn = function(f, ...)
		local thread = if type(f) == "thread" then f else coroutine.create(f)
		resume(thread, ...)
		return thread
	end,
	wait = function(t)
		table.insert(sleepers, { thread = coroutine.running(), at = NOW + (t or 0) })
		return coroutine.yield()
	end,
	delay = function(t, f, ...)
		local args = { ... }
		local thread = coroutine.create(function()
			f(table.unpack(args))
		end)
		table.insert(sleepers, { thread = thread, at = NOW + t })
	end,
}
os = {
	clock = function()
		return NOW
	end,
	time = function()
		return 1800000000 + math.floor(NOW)
	end,
}
warn = function(...)
	print("warn:", ...)
end

-------------------------------------------------------------------------------
-- Signals
-------------------------------------------------------------------------------
local Signal = {}
Signal.__index = Signal
local function newSignal()
	return setmetatable({ handlers = {}, waiters = {} }, Signal)
end
function Signal:Connect(f)
	local entry = { f = f }
	table.insert(self.handlers, entry)
	local handlers = self.handlers
	return {
		Disconnect = function()
			local i = table.find(handlers, entry)
			if i then
				table.remove(handlers, i)
			end
		end,
	}
end
function Signal:Fire(...)
	for _, entry in table.clone(self.handlers) do
		task.spawn(entry.f, ...)
	end
	local waiters = self.waiters
	self.waiters = {}
	for _, thread in waiters do
		resume(thread, ...)
	end
end
function Signal:Wait()
	table.insert(self.waiters, coroutine.running())
	return coroutine.yield()
end

-------------------------------------------------------------------------------
-- Instances
-------------------------------------------------------------------------------
local SIGNALS = {
	Triggered = true, Touched = true, Died = true, CharacterAdded = true, PlayerAdded = true,
	PlayerRemoving = true, Heartbeat = true, OnServerEvent = true, Completed = true,
	PromptGamePassPurchaseFinished = true, RenderStepped = true, InputBegan = true, InputEnded = true,
	MouseButton1Click = true, OnClientEvent = true,
}
local PARENTS = {
	Part = "BasePart", SpawnLocation = "BasePart", PointLight = "Light", SpotLight = "Light",
	Frame = "GuiObject", TextLabel = "GuiObject", TextButton = "GuiObject",
	ScrollingFrame = "GuiObject", TextBox = "GuiObject",
}
local DEFAULTS = {
	BasePart = { CanCollide = true, CanQuery = true, CanTouch = true, Transparency = 0, Anchored = false },
	Light = { Enabled = true },
	ProximityPrompt = { Enabled = true, MaxActivationDistance = 10 },
	SurfaceGui = { Enabled = true },
	GuiObject = { Visible = true },
	Trail = { Enabled = true },
}

local Inst = {}
local methods = {}
local worldDirty = true
local tagged = {}

Inst.__index = function(self, k)
	local m = methods[k]
	if m then
		return m
	end
	local props = rawget(self, "_props")
	local v = props[k]
	if v ~= nil then
		return v
	end
	if SIGNALS[k] then
		local s = newSignal()
		props[k] = s
		return s
	end
	local class = rawget(self, "ClassName")
	local d = DEFAULTS[class] or DEFAULTS[PARENTS[class] or ""]
	if d and d[k] ~= nil then
		return d[k]
	end
	for _, child in rawget(self, "_children") do
		if child.Name == k then
			return child
		end
	end
	return nil
end
Inst.__newindex = function(self, k, v)
	local props = rawget(self, "_props")
	if k == "Parent" then
		local old = props.Parent
		if old then
			local list = rawget(old, "_children")
			local i = table.find(list, self)
			if i then
				table.remove(list, i)
			end
		end
		props.Parent = v
		if v then
			table.insert(rawget(v, "_children"), self)
		end
		worldDirty = true
	elseif k == "CFrame" then
		props.CFrame = v
	elseif k == "Position" then
		local old = props.CFrame or CFrame.new()
		props.CFrame = cf(v, old.r, old.u, old.b)
	else
		props[k] = v
		if k == "CanQuery" or k == "CanCollide" then
			worldDirty = true
		end
	end
end

local function new(class)
	local self = { ClassName = class, _children = {}, _attrs = {}, _attrSignals = {}, _props = { Name = class } }
	setmetatable(self, Inst)
	if class == "Part" or class == "SpawnLocation" then
		rawget(self, "_props").CFrame = CFrame.new()
		rawget(self, "_props").Size = vec(4, 1, 2)
	end
	return self
end
Instance = { new = new }

-- `part.Position` reads through the CFrame.
local baseIndex = Inst.__index
Inst.__index = function(self, k)
	if k == "Position" then
		local c = rawget(self, "_props").CFrame
		return c and c.p or nil
	end
	return baseIndex(self, k)
end

function methods.IsA(self, class)
	local c = self.ClassName
	while c do
		if c == class then
			return true
		end
		c = PARENTS[c]
	end
	return class == "Instance"
end
function methods.GetChildren(self)
	return table.clone(rawget(self, "_children"))
end
function methods.GetDescendants(self)
	local out = {}
	local function walk(node)
		for _, child in rawget(node, "_children") do
			table.insert(out, child)
			walk(child)
		end
	end
	walk(self)
	return out
end
function methods.FindFirstChild(self, name, recursive)
	for _, child in rawget(self, "_children") do
		if child.Name == name then
			return child
		end
	end
	if recursive then
		for _, child in rawget(self, "_children") do
			local found = child:FindFirstChild(name, true)
			if found then
				return found
			end
		end
	end
	return nil
end
function methods.WaitForChild(self, name)
	local found = self:FindFirstChild(name)
	if not found then
		error("WaitForChild would hang: " .. self.Name .. "." .. name, 2)
	end
	return found
end
function methods.FindFirstChildOfClass(self, class)
	for _, child in rawget(self, "_children") do
		if child.ClassName == class then
			return child
		end
	end
	return nil
end
function methods.FindFirstAncestorOfClass(self, class)
	local p = self.Parent
	while p do
		if p.ClassName == class then
			return p
		end
		p = p.Parent
	end
	return nil
end
function methods.IsDescendantOf(self, other)
	local p = self.Parent
	while p do
		if p == other then
			return true
		end
		p = p.Parent
	end
	return false
end
function methods.Destroy(self)
	for _, child in self:GetChildren() do
		child:Destroy()
	end
	self.Parent = nil
	rawget(self, "_props").Destroyed = true
end
function methods.SetAttribute(self, name, value)
	rawget(self, "_attrs")[name] = value
	local s = rawget(self, "_attrSignals")[name]
	if s then
		s:Fire()
	end
end
function methods.GetAttribute(self, name)
	return rawget(self, "_attrs")[name]
end
function methods.GetAttributeChangedSignal(self, name)
	local signals = rawget(self, "_attrSignals")
	signals[name] = signals[name] or newSignal()
	return signals[name]
end
function methods.PivotTo(self, target)
	local primary = self.PrimaryPart
	assert(primary, "PivotTo on a model without PrimaryPart: " .. self.Name)
	local pivot = primary.CFrame * (primary.PivotOffset or CFrame.new())
	local delta = target * pivot:Inverse()
	for _, d in self:GetDescendants() do
		if d:IsA("BasePart") then
			d.CFrame = delta * d.CFrame
		end
	end
	-- The engine keeps part rotations orthonormal. This mock does not, and
	-- composing delta onto the primary part every frame doubles its rounding
	-- error each time (it reaches 1e111 in under a minute once a model turns
	-- off-axis). Placing the primary part exactly stops that.
	primary.CFrame = if primary.PivotOffset then target * primary.PivotOffset:Inverse() else target
	-- No model may ever end up at a NaN position.
	local after = primary.CFrame.Position
	if after.X ~= after.X or after.Y ~= after.Y or after.Z ~= after.Z then
		error("PivotTo left " .. self.Name .. " at a NaN position")
	end
end
-- A stand-in projection: everything is "on screen" in the middle of the view.
local view = { x = 640, y = 360 }
function methods.WorldToViewportPoint(self, point)
	return vec(view.x, view.y, 10), true
end
function methods.GetPivot(self)
	local primary = self.PrimaryPart
	return primary.CFrame * (primary.PivotOffset or CFrame.new())
end
function methods.RequestStreamAroundAsync() end
function methods.Play(self)
	if self.ClassName == "Sound" then
		local props = rawget(self, "_props")
		props.plays = (props.plays or 0) + 1
	end
	if self.ClassName == "Tween" then
		for k, v in self._goal do
			self._target[k] = v
		end
		task.delay(0, function()
			self.Completed:Fire()
		end)
	end
end
function methods.Stop() end

-- Remote events: everything sent to clients is kept so tests can read it.
local sent = {}
function methods.FireClient(self, player, ...)
	table.insert(sent, { to = player, args = { ... } })
	if player == game:GetService("Players").LocalPlayer then
		self.OnClientEvent:Fire(...)
	end
end
function methods.FireAllClients(self, ...)
	table.insert(sent, { to = nil, args = { ... } })
	if game:GetService("Players").LocalPlayer then
		self.OnClientEvent:Fire(...)
	end
end
function methods.FireServer(self, ...)
	self.OnServerEvent:Fire(game:GetService("Players").LocalPlayer, ...)
end
function methods.SetCoreGuiEnabled() end

-------------------------------------------------------------------------------
-- Services
-------------------------------------------------------------------------------
game = new("DataModel")
workspace = new("Workspace")
workspace.Name = "Workspace"
workspace.Parent = game
local services = { Workspace = workspace }
local function service(name)
	if not services[name] then
		local s = new(name)
		s.Name = name
		s.Parent = game
		services[name] = s
	end
	return services[name]
end
function methods.GetService(self, name)
	return service(name)
end
function methods.BindToClose() end

function methods.GetServerTimeNow()
	return NOW
end

local Players = service("Players")
function methods.GetPlayers(self)
	local out = {}
	for _, child in rawget(self, "_children") do
		if child.ClassName == "Player" then
			table.insert(out, child)
		end
	end
	return out
end
function methods.GetPlayerFromCharacter(self, model)
	for _, p in Players:GetPlayers() do
		if p.Character == model then
			return p
		end
	end
	return nil
end
function methods.GetPlayerByUserId(self, id)
	for _, p in Players:GetPlayers() do
		if p.UserId == id then
			return p
		end
	end
	return nil
end

local TweenService = service("TweenService")
function methods.Create(self, target, info, goal)
	local t = new("Tween")
	rawget(t, "_props")._target = target
	rawget(t, "_props")._goal = goal
	return t
end

local CollectionService = service("CollectionService")
function methods.AddTag(self, inst, tag)
	tagged[tag] = tagged[tag] or {}
	table.insert(tagged[tag], inst)
end
function methods.GetTagged(self, tag)
	return tagged[tag] or {}
end

service("HttpService")
function methods.JSONEncode(self, value)
	local keys = {}
	for k in value do
		table.insert(keys, string.format("%q:true", tostring(k)))
	end
	table.sort(keys)
	return "{" .. table.concat(keys, ",") .. "}"
end
function methods.JSONDecode(self, str)
	local out = {}
	for key in string.gmatch(str, '"([^"]+)":true') do
		out[key] = true
	end
	return out
end

local dataStores = {}
service("DataStoreService")
function methods.GetDataStore(self, name)
	local store = dataStores[name]
	if not store then
		store = new("DataStore")
		rawget(store, "_props").data = {}
		dataStores[name] = store
	end
	return store
end
function methods.GetAsync(self, key)
	return self.data[key]
end
local faults = { saves = false }
function methods.SetAsync(self, key, value)
	if faults.saves then
		error("DataStore request was throttled (test fault)")
	end
	self.data[key] = value
end

local badges = {}
service("BadgeService")
function methods.AwardBadgeAsync(self, userId, badgeId)
	table.insert(badges, { userId = userId, badgeId = badgeId })
end
local groups = {}
function methods.IsInGroupAsync(self, groupId)
	return groups[self.UserId] == groupId
end
-- Friends: friends[a][b] = true, set both ways by the test. Invites are recorded.
local friends = {}
local invites = {}
function methods.IsFriendsWithAsync(self, userId)
	if faults.friends then
		error("friends lookup failed (test fault)")
	end
	local mine = friends[self.UserId]
	return mine ~= nil and mine[userId] == true
end
function methods.CanSendGameInviteAsync(self, player)
	return true
end
function methods.PromptGameInvite(self, player)
	table.insert(invites, player)
end
function methods.GetOrderedDataStore(self, name)
	return self:GetDataStore(name)
end
function methods.GetSortedAsync(self, ascending, size)
	local entries = {}
	for key, value in self.data do
		table.insert(entries, { key = key, value = value })
	end
	table.sort(entries, function(a, b)
		return a.value > b.value
	end)
	local page = new("DataStorePages")
	rawget(page, "_props").entries = entries
	return page
end
function methods.GetCurrentPage(self)
	return self.entries
end
function methods.GetNameFromUserIdAsync(self, id)
	local p = self:GetPlayerByUserId(id)
	return p and p.Name or ("User" .. id)
end
local analytics = {}
service("AnalyticsService")
function methods.LogOnboardingFunnelStepEvent(self, player, step, name)
	table.insert(analytics, { kind = "onboarding", player = player, step = step, name = name })
end
function methods.LogEconomyEvent(self, player, flow, currency, amount, balance, transaction, sku)
	table.insert(analytics, { kind = "economy", player = player, flow = flow.Name, currency = currency, amount = amount, balance = balance, transaction = transaction, sku = sku })
end
function methods.LogCustomEvent(self, player, name, value)
	table.insert(analytics, { kind = "custom", player = player, name = name, value = value })
end
service("MarketplaceService")
function methods.UserOwnsGamePassAsync()
	return false
end
local prompts = {}
function methods.PromptProductPurchase(self, player, id)
	table.insert(prompts, { kind = "product", player = player, id = id })
end
function methods.PromptGamePassPurchase(self, player, id)
	table.insert(prompts, { kind = "pass", player = player, id = id })
end
service("RunService")
-- Pretend only the .mp3 copies of the built-in sounds exist.
service("ContentProvider")
function methods.PreloadAsync(self, list, callback)
	for _, inst in list do
		local ok = string.sub(inst.SoundId, -4) == ".mp3"
		callback(inst.SoundId, ok and Enum.AssetFetchStatus.Success or Enum.AssetFetchStatus.Failure)
	end
end
service("UserInputService")
service("SoundService")
service("SocialService")
service("StarterGui")
local camera = new("Camera")
camera.Name = "Camera"
camera.ViewportSize = Vector2.new(1280, 720)
camera.Parent = workspace
workspace.CurrentCamera = camera
service("ReplicatedStorage")
service("ServerScriptService")
service("Lighting")

-------------------------------------------------------------------------------
-- Ray casting and point tests against every queryable box in the workspace
-------------------------------------------------------------------------------
local worldParts = {}
local function world()
	if worldDirty then
		worldDirty = false
		worldParts = {}
		for _, d in workspace:GetDescendants() do
			if d:IsA("BasePart") then
				table.insert(worldParts, d)
			end
		end
	end
	return worldParts
end

function methods.Raycast(self, origin, direction, params)
	local bestT, bestPart = 1, nil
	local solidOnly = params ~= nil and params.RespectCanCollide == true
	for _, part in world() do
		if part.CanQuery and not (solidOnly and part.CanCollide == false) then
			local c = part.CFrame
			local o = c:PointToObjectSpace(origin)
			local d = c:VectorToObjectSpace(direction)
			local half = part.Size / 2
			local tmin, tmax = 0, bestT
			local hit = true
			for _, axis in { "X", "Y", "Z" } do
				local oa, da, ha = o[axis], d[axis], half[axis]
				if math.abs(da) < 1e-9 then
					if oa < -ha or oa > ha then
						hit = false
						break
					end
				else
					local t1, t2 = (-ha - oa) / da, (ha - oa) / da
					if t1 > t2 then
						t1, t2 = t2, t1
					end
					tmin = math.max(tmin, t1)
					tmax = math.min(tmax, t2)
					if tmin > tmax then
						hit = false
						break
					end
				end
			end
			if hit and tmin < bestT then
				bestT = tmin
				bestPart = part
			end
		end
	end
	if bestPart then
		return { Instance = bestPart, Position = origin + direction * bestT }
	end
	return nil
end

-- The solid part containing a point, if any (ignoring parts whose names are listed).
local function solidAt(point, ignore)
	for _, part in world() do
		if part.CanCollide and not ignore[part.Name] then
			local p = part.CFrame:PointToObjectSpace(point)
			local half = part.Size / 2
			if math.abs(p.X) < half.X and math.abs(p.Y) < half.Y and math.abs(p.Z) < half.Z then
				return part
			end
		end
	end
	return nil
end

-------------------------------------------------------------------------------
-- Driving the simulation
-------------------------------------------------------------------------------
local Mock = { failures = failures, fail = fail, sent = sent, solidAt = solidAt, newSignal = newSignal, stores = dataStores, badges = badges, groups = groups, friends = friends, invites = invites, analytics = analytics, prompts = prompts, faults = faults, view = view }
-- Tests run as if in Roblox Studio unless they clear this.
Mock.studio = true
function methods.IsStudio()
	return Mock.studio
end

function Mock.now()
	return NOW
end

-- Advance virtual time, firing Heartbeat and waking sleepers.
function Mock.advance(seconds, dt)
	dt = dt or 0.05
	local heartbeat = service("RunService").Heartbeat
	local renderStepped = service("RunService").RenderStepped
	local stop = NOW + seconds
	while NOW < stop do
		NOW += dt
		heartbeat:Fire(dt)
		renderStepped:Fire(dt)
		local due = {}
		for i = #sleepers, 1, -1 do
			if sleepers[i].at <= NOW then
				table.insert(due, table.remove(sleepers, i))
			end
		end
		table.sort(due, function(a, b)
			return a.at < b.at
		end)
		for _, s in due do
			resume(s.thread, dt)
		end
		if #failures > 0 then
			return
		end
	end
end

function Mock.partCount()
	return #world()
end

return Mock

-- Prints one generated mall as lines of data for tools/draw_map.py.
local cache = {}
require = function(inst)
	if cache[inst] == nil then
		cache[inst] = modules[inst.Name](inst)
	end
	return cache[inst]
end
local function child(class, name, parent)
	local inst = Instance.new(class)
	inst.Name = name
	inst.Parent = parent
	return inst
end
local shared = child("Folder", "Shared", game:GetService("ReplicatedStorage"))
child("ModuleScript", "Config", shared)
child("ModuleScript", "Layout", shared)
local evermall = child("Folder", "Evermall", game:GetService("ServerScriptService"))
for _, name in { "Build", "Mall" } do
	child("ModuleScript", name, evermall)
end
local Mall = require(evermall.Mall)
local built = Mall.build(424242, nil, 2) -- level B2, so the restrooms and the hospital and school corridors show
print("CODE\t" .. built.code)
for _, d in built.folder:GetDescendants() do
	if d:IsA("BasePart") then
		local c = d.CFrame
		local yaw = math.atan2(c.RightVector.Z, c.RightVector.X)
		local text = ""
		local label = d:FindFirstChild("Text", true)
		if label then
			text = string.gsub(label.Text, "\n", " / ")
		end
		print(string.format(
			"PART\t%s\t%.2f\t%.2f\t%.2f\t%.2f\t%.2f\t%.2f\t%.4f\t%d\t%d\t%d\t%d\t%s\t%s\t%.2f",
			d.Name, c.X, c.Y, c.Z, d.Size.X, d.Size.Y, d.Size.Z, yaw,
			math.floor(d.Color.R * 255), math.floor(d.Color.G * 255), math.floor(d.Color.B * 255),
			d.CanCollide and 1 or 0, text, d.Material and d.Material.Name or "SmoothPlastic", d.Transparency or 0
		))
	end
end

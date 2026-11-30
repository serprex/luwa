-- method calls through __index & field reads & writes
local V = {}
V.__index = V
function V:add(o)
	self.x = self.x + o.x
	self.y = self.y + o.y
end
local a = setmetatable({ x = 0, y = 0 }, V)
local b = setmetatable({ x = 1, y = 2 }, V)
for i = 1, 1e7 do a:add(b) end
print(a.x, a.y)

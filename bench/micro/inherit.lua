-- o:get() found 3 classes up, objects made like som.lua's: each with its own metatable
local A = {} A.__index = A
function A:get() return self.v end
local B = setmetatable({}, A) B.__index = B
local C = setmetatable({}, B) C.__index = C
local objs = {}
for i = 1, 16 do objs[i] = setmetatable({ v = i }, { __index = C }) end
local n = 0
for k = 1, 2e5 do
	for i = 1, 16 do n = n + objs[i]:get() end
end
print(n)

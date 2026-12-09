-- 1e7 getmetatable & debug.getmetatable of a table with a metatable, & of a string
local t = setmetatable({}, {})
local s = 'x'
local getmetatable, dgm = getmetatable, debug.getmetatable
local n = 0
for i = 1, 1e7 do
	if getmetatable(t) and dgm(s) then n = n + 1 end
end
print(n)

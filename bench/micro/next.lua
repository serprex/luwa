-- 1e7 next(t) of a table with a hash part, & next(t, k) of its last key
local t = { x = 1 }
local n = 0
for i = 1, 1e7 do
	local k, v = next(t)
	if next(t, k) == nil then n = n + v end
end
print(n)

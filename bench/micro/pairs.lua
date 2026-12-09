-- 1e6 generic fors over pairs of 3 keys, & 1e6 tostring of an int
local t = { x = 1, y = 2, z = 3 }
local n = 0
for k = 1, 1e6 do
	for _, v in pairs(t) do n = n + v end
	n = n + #tostring(k)
end
print(n)

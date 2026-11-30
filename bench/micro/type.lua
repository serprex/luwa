-- type(x) compared to a string
local vals = { 1, 'a', 2.5, {}, true }
local n = 0
for i = 1, 1e7 do
	if type(vals[i % 5 + 1]) == 'number' then n = n + 1 end
end
print(n)

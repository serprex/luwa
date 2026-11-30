-- math.abs, math.floor & math.type
local n = 0
for i = 1, 1e7 do
	local x = (i % 7) - 3.5
	n = n + math.abs(i - 5e6) % 3 + math.floor(x)
	if math.type(i) == 'integer' then n = n + 1 end
end
print(n)

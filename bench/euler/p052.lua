-- Project Euler 52: smallest x where 2x to 6x have the same digits
local function key(n)
	local c = {0, 0, 0, 0, 0, 0, 0, 0, 0, 0}
	while n > 0 do c[n % 10 + 1] = c[n % 10 + 1] + 1 n = n // 10 end
	return table.concat(c, ",")
end
local x = 1
while true do
	local k, ok = key(x), true
	for m = 2, 6 do
		if key(x * m) ~= k then ok = false break end
	end
	if ok then print(x) break end
	x = x + 1
end

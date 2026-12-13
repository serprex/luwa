-- Project Euler 38: largest 1 to 9 pandigital concatenated product
local function pandigital(s)
	if #s ~= 9 then return false end
	local seen = {}
	for i = 1, 9 do
		local c = s:byte(i)
		if c == 48 or seen[c] then return false end
		seen[c] = true
	end
	return true
end
local best = 0
for x = 1, 9999 do
	local s, n = "", 1
	while #s < 9 do s = s .. x * n n = n + 1 end
	if n > 2 and pandigital(s) then
		local v = tonumber(s)
		if v > best then best = v end
	end
end
print(best)

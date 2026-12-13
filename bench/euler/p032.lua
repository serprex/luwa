-- Project Euler 32: sum of products in 1 to 9 pandigital identities a * b = c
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
local found, total = {}, 0
for a = 1, 99 do
	for b = a + 1, 9999 do
		local c = a * b
		if c > 9999 then break end
		if not found[c] and pandigital(a .. b .. c) then found[c] = true total = total + c end
	end
end
print(total)

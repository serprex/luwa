-- Project Euler 109: darts checkouts below 100
local throws, doubles = {}, {}
for i = 1, 20 do
	throws[#throws + 1] = i
	throws[#throws + 1] = 2 * i
	throws[#throws + 1] = 3 * i
	doubles[#doubles + 1] = 2 * i
end
throws[#throws + 1] = 25
throws[#throws + 1] = 50
doubles[#doubles + 1] = 50
local count = 0
for _, d in ipairs(doubles) do
	if d < 100 then count = count + 1 end
	for i = 1, #throws do
		if d + throws[i] < 100 then count = count + 1 end
		-- the two other darts are unordered
		for j = i, #throws do
			if d + throws[i] + throws[j] < 100 then count = count + 1 end
		end
	end
end
print(count)

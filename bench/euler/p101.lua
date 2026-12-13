-- Project Euler 101: sum of first incorrect terms of the optimum polynomials
local function u(n)
	local s, p = 0, 1
	for _ = 0, 10 do s = s + p p = p * -n end
	return s
end
-- next value from a table of k values by Newton forward differences
local total = 0
for k = 1, 10 do
	local d = {}
	for i = 1, k do d[i] = u(i) end
	-- extend the difference table by one value
	local last = {}
	local row = d
	for lvl = 1, k do
		last[lvl] = row[#row]
		local nr = {}
		for i = 1, #row - 1 do nr[i] = row[i + 1] - row[i] end
		row = nr
	end
	local v = 0
	for lvl = k, 1, -1 do v = v + last[lvl] end
	total = total + v
end
print(total)

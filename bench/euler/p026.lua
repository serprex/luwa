-- Project Euler 26: d below 1000 with the longest recurring cycle in 1/d
local best, bestd = 0, 0
for d = 2, 999 do
	local seen, r, pos = {}, 1, 0
	while r ~= 0 and not seen[r] do
		seen[r] = pos
		r = r * 10 % d
		pos = pos + 1
	end
	if r ~= 0 and pos - seen[r] > best then best, bestd = pos - seen[r], d end
end
print(bestd)

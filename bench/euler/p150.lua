-- Project Euler 150: least sum of a sub-triangle in a 1000 row triangle
-- keep running sums along each row, then grow each triangle down from its top
local rows = 1000
local t, pre = 0, {}
for r = 1, rows do
	local row = {[0] = 0}
	for c = 1, r do
		t = (615949 * t + 797807) % (1 << 20)
		row[c] = row[c - 1] + t - (1 << 19)
	end
	pre[r] = row
end
local best = 0
for r = 1, rows do
	for c = 1, r do
		local s = 0
		for k = 0, rows - r do
			local row = pre[r + k]
			s = s + row[c + k] - row[c - 1]
			if s < best then best = s end
		end
	end
end
print(best)

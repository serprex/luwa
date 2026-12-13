-- Project Euler 121: prize fund for the disc game over 15 turns
-- ways[k]: weighted count of ways to draw k blue discs, turn t has 1 blue and t red
local n = 15
local ways = {[0] = 1}
for t = 1, n do
	local new = {}
	for k = 0, t do
		new[k] = (ways[k] or 0) * t + (ways[k - 1] or 0)
	end
	ways = new
end
local total, win = 1, 0
for t = 2, n + 1 do total = total * t end
for k = n // 2 + 1, n do win = win + ways[k] end
print(total // win)

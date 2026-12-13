-- Project Euler 147: rectangles in cross-hatched grids up to 47 x 43
-- a diagonal rectangle lies between lines x + y = a, b and x - y = c, d with
-- a < b, c < d. Its corners stay in a w x h grid when a + c >= 0, b + d <= 2w,
-- a - d >= 0 and b - c <= 2h, so for each a, b count the c, d that fit
local W, H = 47, 43
local function diag(w, h)
	local n = 0
	for a = 0, w + h do
		for b = a + 1, w + h do
			local lo = math.max(-a, b - 2 * h)
			local hi = math.min(a, 2 * w - b)
			local k = hi - lo + 1
			if k >= 2 then n = n + k * (k - 1) // 2 end
		end
	end
	return n
end
local total = 0
for w = 1, W do
	for h = 1, H do
		total = total + (w * (w + 1) // 2) * (h * (h + 1) // 2) + diag(w, h)
	end
end
print(total)

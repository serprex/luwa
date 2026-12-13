-- Project Euler 127: sum of c for abc-hits below 120000
local lim = 120000
local rad = {}
for i = 1, lim do rad[i] = 1 end
for p = 2, lim do
	if rad[p] == 1 then for j = p, lim, p do rad[j] = rad[j] * p end end
end
local function gcd(a, b)
	while b ~= 0 do a, b = b, a % b end
	return a
end
-- numbers sorted by radical, so the a loop can stop early
local byrad = {}
for i = 1, lim - 1 do byrad[i] = i end
table.sort(byrad, function(x, y) return rad[x] < rad[y] end)
local total = 0
for c = 3, lim - 1 do
	local rc = rad[c]
	if rc < c then
		for _, a in ipairs(byrad) do
			if rad[a] * rc * 2 > c then break end
			-- a < b, so a < c / 2
			if 2 * a < c then
				local b = c - a
				if rad[a] * rad[b] * rc < c and gcd(a, b) == 1 then total = total + c end
			end
		end
	end
end
print(total)

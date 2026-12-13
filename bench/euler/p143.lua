-- Project Euler 143: sum of distinct p + q + r up to 120000 for Torricelli triangles
-- each pair needs p^2 + pq + q^2 square. Those come from coprime m > n with
-- m - n not a multiple of 3: p = 2mn + n^2, q = m^2 - n^2, times any k
local lim = 120000
local function gcd(a, b) while b > 0 do a, b = b, a % b end return a end
local pair = {}
local function add(p, q)
	if p > q then p, q = q, p end
	local s = pair[p]
	if not s then s = {} pair[p] = s end
	s[q] = true
end
local m = 2
while m * m < lim do
	for n = 1, m - 1 do
		if (m - n) % 3 ~= 0 and gcd(m, n) == 1 then
			local p, q = 2 * m * n + n * n, m * m - n * n
			if p + q > lim then break end
			for k = 1, lim // (p + q) do add(k * p, k * q) end
		end
	end
	m = m + 1
end
local sums, total = {}, 0
for p, qs in pairs(pair) do
	for q in pairs(qs) do
		local rs = pair[q]
		if rs then
			for r in pairs(rs) do
				local s = p + q + r
				if s <= lim and qs[r] and not sums[s] then
					sums[s] = true
					total = total + s
				end
			end
		end
	end
end
print(total)

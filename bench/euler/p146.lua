-- Project Euler 146: sum of n below 150 million where n^2 + 1, 3, 7, 9, 13, 27 are
-- consecutive primes
-- first keep n whose square plus those offsets avoids small prime factors
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local lim = 150000000
local offs = {1, 3, 7, 9, 13, 27}
local small = {2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37}
-- ok[p][n mod p] is true when no n^2 + offset is a multiple of p
local ok = {}
for _, p in ipairs(small) do
	local t = {}
	for r = 0, p - 1 do
		t[r] = true
		for _, o in ipairs(offs) do
			if (r * r + o) % p == 0 then t[r] = false end
		end
	end
	ok[p] = t
end
-- steps through the n that pass 2, 3, 5 and 7
local wheel, w = {}, 210
for r = 0, w - 1 do
	if ok[2][r % 2] and ok[3][r % 3] and ok[5][r % 5] and ok[7][r % 7] then wheel[#wheel + 1] = r end
end
local sum = 0
for base = 0, lim - 1, w do
	for _, r in ipairs(wheel) do
		local n = base + r
		if n >= lim then break end
		local good = n > 0
		for i = 5, #small do
			if not good then break end
			good = ok[small[i]][n % small[i]]
		end
		if good then
			local sq = n * n
			for _, o in ipairs(offs) do
				if not primes.mr64(sq + o) then good = false break end
			end
			-- 19 and 21 are the only other odd offsets below 27 that 3 and 5 don't rule out
			if good and not primes.mr64(sq + 19) and not primes.mr64(sq + 21) then sum = sum + n end
		end
	end
end
print(sum)

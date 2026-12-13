-- Project Euler 136: n below fifty million with exactly one solution to x^2 - y^2 - z^2 = n
-- as in 135, n = u v with u + v divisible by 4 and v < 3u. That has one
-- solution only for n = 4, 16, primes p = 3 mod 4, and 4p or 16p for odd primes p.
-- Count primes by the Lucy Hedgehog method, keeping counts for 1 mod 4 and 3 mod 4
local x = 50000000 - 1
local r = math.floor(math.sqrt(x))
while r * r > x do r = r - 1 end
while (r + 1) * (r + 1) <= x do r = r + 1 end

-- for each v = x // k: s1 and s3 count numbers from 2 to v that are 1 or 3 mod 4
-- and have no odd factor below the current p. lo is for v <= r, hi[k] for v = x // k
local lo1, lo3, hi1, hi3 = {}, {}, {}, {}
for v = 1, r do lo1[v] = (v - 1) // 4 lo3[v] = (v + 1) // 4 end
for k = 1, r do local v = x // k hi1[k] = (v - 1) // 4 hi3[k] = (v + 1) // 4 end
lo1[0], lo3[0] = 0, 0

for p = 3, r, 2 do
	if lo1[p] + lo3[p] > lo1[p - 1] + lo3[p - 1] then
		local b1, b3 = lo1[p - 1], lo3[p - 1]
		local pp = p * p
		-- p times a number m that is 1 mod 4 keeps the class of p, 3 mod 4 swaps it
		local same = p % 4 == 1
		for k = 1, r do
			local v = x // k
			if v < pp then break end
			local w = v // p
			local c1, c3
			if k * p <= r then c1, c3 = hi1[k * p], hi3[k * p] else c1, c3 = lo1[w], lo3[w] end
			if same then
				hi1[k] = hi1[k] - (c1 - b1)
				hi3[k] = hi3[k] - (c3 - b3)
			else
				hi1[k] = hi1[k] - (c3 - b3)
				hi3[k] = hi3[k] - (c1 - b1)
			end
		end
		for v = r, pp, -1 do
			local w = v // p
			if same then
				lo1[v] = lo1[v] - (lo1[w] - b1)
				lo3[v] = lo3[v] - (lo3[w] - b3)
			else
				lo1[v] = lo1[v] - (lo3[w] - b3)
				lo3[v] = lo3[v] - (lo1[w] - b1)
			end
		end
	end
end

-- odd primes up to x // k
local function oddprimes(k)
	if k <= r then return hi1[k] + hi3[k] end
	local v = x // k
	return lo1[v] + lo3[v]
end
print(hi3[1] + oddprimes(4) + oddprimes(16) + 2)

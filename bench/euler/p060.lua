-- Project Euler 60: lowest sum of five primes where any two concatenate to a prime
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local _, list = primes.sieve(10000)
local function cat(a, b)
	local m = 10
	while m <= b do m = m * 10 end
	return a * m + b
end
local pairok = {}
local function ok(a, b)
	local k = a * 100000 + b
	local v = pairok[k]
	if v == nil then
		v = primes.mr(cat(a, b)) and primes.mr(cat(b, a))
		pairok[k] = v
	end
	return v
end
local best = math.maxinteger
local set = {}
local function search(start, depth, sum)
	if depth == 5 then
		if sum < best then best = sum end
		return
	end
	for i = start, #list do
		local p = list[i]
		if sum + p * (5 - depth) >= best then return end
		local good = true
		for j = 1, depth do
			if not ok(set[j], p) then good = false break end
		end
		if good then
			set[depth + 1] = p
			search(i + 1, depth + 1, sum + p)
		end
	end
end
search(2, 0, 0)
print(best)

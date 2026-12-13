-- Prime helpers
local M = {}

-- composite[i] is true for composite i up to n, and the list of primes up to n
function M.sieve(n)
	local comp, list = {}, {}
	for i = 2, n do
		if not comp[i] then
			list[#list + 1] = i
			for j = i * i, n, i do comp[j] = true end
		end
	end
	return comp, list
end

-- isprime by trial division
function M.isprime(n)
	if n < 2 then return false end
	if n < 4 then return true end
	if n % 2 == 0 or n % 3 == 0 then return false end
	local f = 5
	while f * f <= n do
		if n % f == 0 or n % (f + 2) == 0 then return false end
		f = f + 6
	end
	return true
end

-- b^e mod m, m below 3037000500 so that products stay in 64 bits
local function powmod(b, e, m)
	local r = 1
	b = b % m
	while e > 0 do
		if e % 2 == 1 then r = r * b % m end
		b = b * b % m
		e = e // 2
	end
	return r
end
M.powmod = powmod

-- Miller-Rabin, exact for n below 3037000500
function M.mr(n)
	if n < 2 then return false end
	for _, p in ipairs{2, 3, 5, 7} do
		if n % p == 0 then return n == p end
	end
	local d, s = n - 1, 0
	while d % 2 == 0 do d = d // 2 s = s + 1 end
	for _, a in ipairs{2, 3, 5, 7} do
		local x = powmod(a, d, n)
		if x ~= 1 and x ~= n - 1 then
			local ok = false
			for _ = 1, s - 1 do
				x = x * x % n
				if x == n - 1 then ok = true break end
			end
			if not ok then return false end
		end
	end
	return true
end

-- a*b mod m for m below 2^56
-- a float gives the quotient to within a few units, the integer remainder
-- wraps around in 64 bits but lands within a few m of the true one
local function mulmod(a, b, m)
	local q = math.floor(a * 1.0 * b / m)
	return (a * b - q * m) % m
end
M.mulmod = mulmod

local function powmod64(b, e, m)
	local r = 1
	b = b % m
	while e > 0 do
		if e % 2 == 1 then r = mulmod(r, b, m) end
		b = mulmod(b, b, m)
		e = e // 2
	end
	return r
end
M.powmod64 = powmod64

-- Miller-Rabin for n below 2^56, using the first nine primes as bases
local bases = {2, 3, 5, 7, 11, 13, 17, 19, 23}
function M.mr64(n)
	if n < 2 then return false end
	for _, p in ipairs(bases) do
		if n % p == 0 then return n == p end
	end
	local d, s = n - 1, 0
	while d % 2 == 0 do d = d // 2 s = s + 1 end
	for _, a in ipairs(bases) do
		local x = powmod64(a, d, n)
		if x ~= 1 and x ~= n - 1 then
			local ok = false
			for _ = 1, s - 1 do
				x = mulmod(x, x, n)
				if x == n - 1 then ok = true break end
			end
			if not ok then return false end
		end
	end
	return true
end

-- sum of proper divisors for every n up to lim
function M.divsums(lim)
	local s = {}
	for i = 1, lim do s[i] = 0 end
	for i = 1, lim // 2 do
		for j = 2 * i, lim, i do s[j] = s[j] + i end
	end
	return s
end

-- Euler's totient for every n up to lim
function M.totients(lim)
	local phi = {}
	for i = 1, lim do phi[i] = i end
	for i = 2, lim do
		if phi[i] == i then
			for j = i, lim, i do phi[j] = phi[j] // i * (i - 1) end
		end
	end
	return phi
end

return M

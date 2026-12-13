-- Project Euler 37: sum of the eleven primes truncatable from both sides
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local comp, list = primes.sieve(1000000)
local function isp(n) return n >= 2 and not comp[n] end
local count, s = 0, 0
for _, p in ipairs(list) do
	if p > 7 then
		local ok, m, pow = true, p // 10, 10
		while m > 0 do
			if not isp(m) then ok = false break end
			m = m // 10
			pow = pow * 10
		end
		if ok then
			pow = pow // 10
			m = p % pow
			while pow > 1 do
				if not isp(m) then ok = false break end
				pow = pow // 10
				m = m % pow
			end
		end
		if ok then count = count + 1 s = s + p end
		if count == 11 then break end
	end
end
print(s)

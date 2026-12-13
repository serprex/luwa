-- Project Euler 51: smallest prime in an eight prime family made by replacing digits
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local comp, list = primes.sieve(999999)
local function family(p)
	local s = tostring(p)
	-- try replacing every set of equal digits 0, 1 or 2 (the family needs one of them)
	for d = 0, 2 do
		local c = tostring(d)
		if s:find(c, 1, true) then
			local count = 0
			for r = d, 9 do
				local t = tonumber((s:gsub(c, tostring(r))))
				if not comp[t] then count = count + 1 end
			end
			if count == 8 then return true end
		end
	end
	return false
end
for _, p in ipairs(list) do
	if family(p) then print(p) break end
end

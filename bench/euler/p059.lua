-- Project Euler 59: sum of ASCII values of the XOR decrypted text
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local data = require "data"
local c = {}
for v in data("0059_cipher.txt"):gmatch("%d+") do c[#c + 1] = tonumber(v) end
-- pick each key byte as the one that makes its slice have the most spaces
local key = {}
for k = 1, 3 do
	local best, bestn = 0, -1
	for x = 97, 122 do
		local n = 0
		for i = k, #c, 3 do if c[i] ~ x == 32 then n = n + 1 end end
		if n > bestn then best, bestn = x, n end
	end
	key[k] = best
end
local s = 0
for i = 1, #c do s = s + (c[i] ~ key[(i - 1) % 3 + 1]) end
print(s)

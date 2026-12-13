-- Project Euler 42: triangle words in words.txt
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local data = require "data"
local tri = {}
for n = 1, 30 do tri[n * (n + 1) // 2] = true end
local count = 0
for w in data("0042_words.txt"):gmatch('"(%u+)"') do
	local v = 0
	for k = 1, #w do v = v + w:byte(k) - 64 end
	if tri[v] then count = count + 1 end
end
print(count)

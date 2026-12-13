-- pack & unpack a mixed table n times; run from bench/private/rocks/messagepack
package.path = "src/?.lua;" .. package.path
local mp = require("MessagePack")
local n = tonumber(arg[1])
-- the same kind of sum as the json drivers, floats included
local function sum(v)
	local t = type(v)
	if t == "table" then
		local s = 7
		for k, x in pairs(v) do s = (s + sum(k) * 31 + sum(x)) % 0x7fffffff end
		return s
	elseif t == "string" then
		local s = #v
		for i = 1, #v, 7 do s = (s * 33 + v:byte(i)) % 0x7fffffff end
		return s
	elseif t == "number" then return math.floor(v * 1000) % 0x7fffffff
	elseif v == true then return 1 elseif v == false then return 2 end
	return 3
end
local data = {}
for i = 1, 2000 do
	data[i] = {
		id = i, name = "item" .. i, price = i * 1.25, tags = {"a" .. i % 7, "b" .. i % 11},
		ok = i % 3 == 0, big = i * 1000003, neg = -i, blob = string.rep(string.char(i % 256), i % 40),
	}
end
data.meta = {count = 2000, title = "bench", nested = {{1, 2, 3}, {x = 1.5, y = -2.5}}}
local packed, back
for _ = 1, n do
	packed = mp.pack(data)
	back = mp.unpack(packed)
end
assert(sum(back) == sum(data), "round trip changed the data")
print(#packed, sum(back))

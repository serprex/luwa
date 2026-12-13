-- decode & re-encode a json file n times; run from bench/private/rocks/lunajson
package.path = "src/?.lua;" .. package.path
local json = require("lunajson")
local n = tonumber(arg[1])
-- a sum over the decoded tree that doesn't depend on pairs order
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
for i = 2, #arg do
	local f = assert(io.open(arg[i]))
	local src = f:read("a")
	f:close()
	local obj, out
	for _ = 1, n do
		obj = json.decode(src)
		out = json.encode(obj)
	end
	assert(sum(json.decode(out)) == sum(obj), "round trip changed the data")
	print(arg[i], #src, #out, sum(obj))
end

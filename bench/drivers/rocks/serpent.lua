-- serialize a table with sorted keys & load it back n times; run from bench/private/rocks/serpent
package.path = "src/?.lua;" .. package.path
local serpent = require("serpent")
local n = tonumber(arg[1])
local data = {}
for i = 1, 1500 do
	data["k" .. i] = {i, i * 0.5, "s" .. i, {flag = i % 2 == 0, deep = {i, {i + 1}}}, [i + 100] = "sparse"}
end
data.self = data
local s, back
for _ = 1, n do
	s = serpent.dump(data, {sortkeys = true, comment = false})
	local ok
	ok, back = serpent.load(s)
	assert(ok, back)
end
assert(back.self == back and back.k77[3] == "s77" and back.k77[177] == "sparse")
local h = 0
for i = 1, #s do h = (h * 31 + s:byte(i)) % 0x7fffffff end
print(#s, h, serpent.line(back.k3, {comment = false}))

-- pack & unpack records with a compiled format n times; run from bench/private/rocks
local vstruct = require("vstruct")
local n = tonumber(arg[1])
local rec = vstruct.compile("rec", "< id:u4 kind:u1 flags:{ [1| a:b1 b:b1 c:u6] } x:f8 y:f4 name:z16 vals:{4*i2} > big:u8")
local recs = {}
for i = 1, 300 do
	recs[i] = {id = i * 7919, kind = i % 256, flags = {a = i % 2 == 0, b = i % 3 == 0, c = i % 64},
		x = i * 0.125, y = i / 4, name = "rec" .. i, vals = {i, -i, i * 3 % 32768, -(i * 5 % 32768)}, big = i * 1000003}
end
local blob, back
for _ = 1, n do
	local t = {}
	for i = 1, #recs do t[i] = rec:write(recs[i]) end
	blob = table.concat(t)
	back = {}
	local c = vstruct.cursor(blob)
	for i = 1, #recs do back[i] = rec:read(c) end
end
for i = 1, #recs do
	local a, b = recs[i], back[i]
	assert(a.id == b.id and a.kind == b.kind and a.x == b.x and a.y == b.y and a.name == b.name and a.big == b.big
		and a.flags.a == b.flags.a and a.flags.c == b.flags.c and a.vals[2] == b.vals[2] and a.vals[4] == b.vals[4], i)
end
local h = 0
for i = 1, #blob do h = (h * 31 + blob:byte(i)) % 0x7fffffff end
print(#blob, h)

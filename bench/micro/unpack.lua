-- table.unpack into 4 locals
local t = { 1, 2, 3, 4 }
local s = 0
for i = 1, 5e6 do
	local a, b, c, d = table.unpack(t)
	s = s + a + b + c + d
end
print(s)

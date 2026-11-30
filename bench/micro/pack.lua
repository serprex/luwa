-- table.pack, a vararg builtin call
local s = 0
for i = 1, 3e6 do
	local t = table.pack(i, 2, 3, 4)
	s = s + t.n + t[1]
end
print(s)

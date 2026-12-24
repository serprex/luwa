-- table.sort with no function: 5000 times 100 ints, & 100 strings
local ints, strs = {}, {}
for i = 1, 100 do
	ints[i] = i * 37 % 101
	strs[i] = 'k' .. i * 37 % 101
end
local n = 0
for i = 1, 5000 do
	local a, b = table.move(ints, 1, 100, 1, {}), table.move(strs, 1, 100, 1, {})
	table.sort(a)
	table.sort(b)
	n = n + a[50] + #b[100]
end
print(n)

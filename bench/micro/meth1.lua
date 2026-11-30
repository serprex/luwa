-- s:byte(i), a builtin found through the string metatable
local s = 'abcdefghij'
local n = 0
for k = 1, 2e6 do
	for i = 1, 10 do n = n + s:byte(i) end
end
print(n)

-- 5e5 string.format of an int & a string
local n = 0
for i = 1, 5e5 do n = n + #string.format('%d:%s', i, 'x') end
print(n)

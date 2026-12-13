-- 5e5 string.format of ints with %012d, %5d & %x
local n = 0
for i = 1, 5e5 do n = n + #string.format('%012d', i) + #string.format('%5d|%-8s|%x', i, 'ab', i) end
print(n)

-- 2e5 generic fors over s:gmatch, 8 matches each
local s = 'a b c d e f g h'
local n = 0
for i = 1, 2e5 do for w in s:gmatch('%a') do n = n + #w end end
print(n)

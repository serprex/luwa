-- 5e5 string.format of a float with %.2f & %.3f
local n = 0
for i = 1, 5e5 do n = n + #string.format('%.2f', i / 3) + #string.format('%8.3f', i * -0.001) end
print(n)

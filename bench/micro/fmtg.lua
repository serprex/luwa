-- 5e5 string.format of a float with %.17g & %g
local n = 0
for i = 1, 5e5 do n = n + #string.format('%.17g', i / 7) + #string.format('%g', i * 0.25) end
print(n)

-- int for loop with int math, all typed in the JIT
local s = 0
for i = 1, 1e8 do s = s + (i & 7) end
print(s)

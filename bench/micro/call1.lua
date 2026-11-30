-- a Lua call of 1 arg & 1 result
local function f(x) return x + 1 end
local s = 0
for i = 1, 2e7 do s = f(s) end
print(s)

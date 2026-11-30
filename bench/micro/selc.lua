-- return select('#', ...), a tail call of a builtin
local function f(...) return select('#', ...) end
local s = 0
for i = 1, 1e7 do s = s + f(i, 2, 3) end
print(s)

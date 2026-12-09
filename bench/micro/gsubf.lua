-- 2e5 s:gsub of a string with 8 matches & a function replacement, no captures & with 1
local s = 'a b c d e f g h'
local function up(c) return c end
local n = 0
for i = 1, 2e5 do n = n + #s:gsub('%a', up) + #s:gsub('(%a) ', up) end
print(n)

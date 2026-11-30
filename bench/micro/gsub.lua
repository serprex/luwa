-- 2e5 s:gsub of a string with 7 matches, a plain replacement & one with a capture
local s = 'a b c d e f g h'
local n = 0
for i = 1, 2e5 do n = n + #s:gsub(' ', '_') + #s:gsub('(%a)', '<%1>') end
print(n)

-- 1e5 string.dump of a small function
local f = load('return 5')
local n = 0
for i = 1, 1e5 do n = n + #string.dump(f) end
print(n > 0)

-- 3e6 tostring of a string & tonumber of a string
local s = {'12', '7', '305'}
local n = 0
for i = 1, 3e6 do n = n + tonumber(tostring(s[i % 3 + 1])) end
print(n)

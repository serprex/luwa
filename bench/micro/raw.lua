-- rawequal, rawget & rawlen
local t = { 1, 2, 3, x = 4 }
local n = 0
for i = 1, 1e7 do
	if rawequal(t, t) then n = n + rawget(t, 'x') + rawlen(t) end
end
print(n)

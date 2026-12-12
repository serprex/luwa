-- array & hash reads and writes
local t = {}
for i = 1, 1000000 do t[i] = i * 2 end
local s = 0
for r = 1, 16 do
	for i = 1, #t do s = s + t[i] end
end
local h = {}
for i = 1, 800000 do h['k' .. (i % 1000)] = i end
local n = 0
for k, v in pairs(h) do n = n + v end
print(s, n)

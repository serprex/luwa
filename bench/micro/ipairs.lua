-- 1e6 generic fors over ipairs of 3 values
local t = { 1, 2, 3 }
local n = 0
for k = 1, 1e6 do
	for _, v in ipairs(t) do n = n + v end
end
print(n)

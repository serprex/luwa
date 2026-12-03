-- conditions joined with and & or
local a, n, m = true, 0, 0
for i = 1, 20000000 do
	if a and i & 7 < 5 and i ~= 3 then
		n = n + 1
	end
	if i & 3 == 1 or not (a and i & 15 < 9) then
		m = m + 1
	end
end
print(n, m)

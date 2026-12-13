-- Project Euler 40: product of digits of Champernowne's constant at powers of 10
local parts, len, n = {}, 0, 1
while len < 1000000 do
	local s = tostring(n)
	parts[#parts + 1] = s
	len = len + #s
	n = n + 1
end
local s = table.concat(parts)
local p, i = 1, 1
for _ = 0, 6 do p = p * (s:byte(i) - 48) i = i * 10 end
print(p)

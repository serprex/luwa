-- Project Euler 5: smallest number divisible by 1 to 20
local function gcd(a, b)
	while b ~= 0 do a, b = b, a % b end
	return a
end
local l = 1
for i = 2, 20 do l = l // gcd(l, i) * i end
print(l)

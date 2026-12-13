-- Project Euler 129: least n where the smallest repunit divisible by n is over a million digits
-- A(n) <= n, so start at a million
local function A(n)
	local r, k = 1, 1
	while r ~= 0 do r = (r * 10 + 1) % n k = k + 1 end
	return k
end
local n = 1000001
while true do
	if n % 2 ~= 0 and n % 5 ~= 0 and A(n) > 1000000 then print(n) break end
	n = n + 2
end

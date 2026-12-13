-- Project Euler 104: first Fibonacci number whose first and last 9 digits are 1 to 9 pandigital
local function pandigital(n)
	local seen = 0
	for _ = 1, 9 do
		local d = n % 10
		if d == 0 or seen & (1 << d) ~= 0 then return false end
		seen = seen | (1 << d)
		n = n // 10
	end
	return true
end
local m = 1000000000
local a, b, k = 1, 1, 2
-- leading digits from log10 of phi^k / sqrt(5)
local lphi, l5 = math.log(( 1 + math.sqrt(5)) / 2, 10), math.log(5, 10) / 2
while true do
	a, b, k = b, (a + b) % m, k + 1
	if pandigital(b) then
		local t = k * lphi - l5
		local top = math.floor(10 ^ (t - math.floor(t) + 8))
		if pandigital(top) then print(k) break end
	end
end

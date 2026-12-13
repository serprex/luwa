-- Project Euler 92: starting numbers below 10 million whose square digit chain reaches 89
-- count numbers below 10^7 by their square digit sum, then follow each sum's chain
local ways = {[0] = 1}
for _ = 1, 7 do
	local new = {}
	for s, c in pairs(ways) do
		for d = 0, 9 do
			local t = s + d * d
			new[t] = (new[t] or 0) + c
		end
	end
	ways = new
end
local function ends89(n)
	while n ~= 1 and n ~= 89 do
		local s = 0
		while n > 0 do local d = n % 10 s = s + d * d n = n // 10 end
		n = s
	end
	return n == 89
end
local count = 0
for s, c in pairs(ways) do
	if s > 0 and ends89(s) then count = count + c end
end
print(count)

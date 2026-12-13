-- Project Euler 145: reversible numbers below one billion
-- n + reverse(n) adds digit i and digit L + 1 - i at both ends, so pick the pair
-- sums s from the outside in. The low end passes its carry inward, the high end
-- needs a carry from further in, so remember which carry it expects
local function pairs_with_sum(s, outer)
	local c = 0
	for a = outer and 1 or 0, 9 do
		local b = s - a
		if b >= (outer and 1 or 0) and b <= 9 then c = c + 1 end
	end
	return c
end

local function count(len)
	-- state key: carry going into the next low digit, carry the high digit expects
	local ways = {[0] = {[0] = 0, 0}, {[0] = 0, 0}}
	local first = true
	for _ = 1, len // 2 do
		local nxt = {[0] = {[0] = 0, 0}, {[0] = 0, 0}}
		for cl = 0, 1 do
			for cr = 0, 1 do
				local w = first and (cl == 0 and cr == 0 and 1 or 0) or ways[cl][cr]
				if w > 0 then
					for s = 0, 18 do
						local k = pairs_with_sum(s, first)
						local low = s + cl
						if k > 0 and low % 2 == 1 then
							for cin = 0, 1 do
								local high = s + cin
								-- the top digit's carry just adds a leading 1
								if high % 2 == 1 and (first or (high >= 10 and 1 or 0) == cr) then
									local a, b = low >= 10 and 1 or 0, cin
									nxt[a][b] = nxt[a][b] + w * k
								end
							end
						end
					end
				end
			end
		end
		ways, first = nxt, false
	end
	local total = 0
	for cl = 0, 1 do
		for cr = 0, 1 do
			if len % 2 == 0 then
				if cl == cr then total = total + ways[cl][cr] end
			else
				for d = 0, 9 do
					local mid = 2 * d + cl
					if mid % 2 == 1 and (mid >= 10 and 1 or 0) == cr then total = total + ways[cl][cr] end
				end
			end
		end
	end
	return total
end

local total = 0
for len = 2, 9 do total = total + count(len) end
print(total)

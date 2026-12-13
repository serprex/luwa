-- Project Euler 53: values of C(n, r) over a million for n up to 100
local count, row = 0, {[0] = 1}
for n = 1, 100 do
	local new = {[0] = 1, [n] = 1}
	for r = 1, n - 1 do
		-- values are capped so they stay small
		new[r] = math.min(row[r - 1] + row[r], 1000001)
		if new[r] > 1000000 then count = count + 1 end
	end
	row = new
end
print(count)

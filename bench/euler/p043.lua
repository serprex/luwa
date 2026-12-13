-- Project Euler 43: sum of 0 to 9 pandigitals with the substring divisibility property
local divs = {2, 3, 5, 7, 11, 13, 17}
local d, used, total = {}, {}, 0
local function go(k)
	if k > 10 then
		local v = 0
		for i = 1, 10 do v = v * 10 + d[i] end
		total = total + v
		return
	end
	for x = 0, 9 do
		if not used[x] then
			d[k] = x
			-- digits k-2..k form the substring checked against divs[k-3]
			if k < 4 or (d[k - 2] * 100 + d[k - 1] * 10 + x) % divs[k - 3] == 0 then
				used[x] = true
				go(k + 1)
				used[x] = false
			end
		end
	end
end
go(1)
print(total)

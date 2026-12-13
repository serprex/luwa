-- Project Euler 93: digits a < b < c < d giving the longest run 1..n with + - * /
local function results(nums, out)
	if #nums == 1 then
		local v = nums[1]
		if v > 0 and math.abs(v - math.floor(v + 0.5)) < 1e-9 then out[math.floor(v + 0.5)] = true end
		return
	end
	for i = 1, #nums do
		for j = 1, #nums do
			if i ~= j then
				local rest = {}
				for k = 1, #nums do if k ~= i and k ~= j then rest[#rest + 1] = nums[k] end end
				local a, b = nums[i], nums[j]
				local opts = {a + b, a - b, a * b}
				if b ~= 0 then opts[4] = a / b end
				for _, v in ipairs(opts) do
					rest[#rest + 1] = v
					results(rest, out)
					rest[#rest] = nil
				end
			end
		end
	end
end
local best, bestset = 0, ""
for a = 1, 6 do for b = a + 1, 7 do for c = b + 1, 8 do for d = c + 1, 9 do
	local out = {}
	results({a + 0.0, b + 0.0, c + 0.0, d + 0.0}, out)
	local n = 0
	while out[n + 1] do n = n + 1 end
	if n > best then best, bestset = n, a .. b .. c .. d end
end end end end
print(bestset)

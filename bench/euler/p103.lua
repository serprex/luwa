-- Project Euler 103: the optimum special sum set for n = 7
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local subsets = require "subsets"
-- search near the set made from the n = 6 optimum by adding its middle element
local base = {20, 31, 38, 39, 40, 42, 45}
local best, bestset = math.huge, nil
local set = {}
local function go(i, sum)
	if sum >= best then return end
	if i > 7 then
		if subsets.special(set) then best, bestset = sum, {table.unpack(set)} end
		return
	end
	for v = base[i] - 3, base[i] + 3 do
		if i == 1 or v > set[i - 1] then
			set[i] = v
			go(i + 1, sum + v)
		end
	end
	set[i] = nil
end
go(1, 0)
local out = {}
for i, v in ipairs(bestset) do out[i] = tostring(v) end
print(table.concat(out))

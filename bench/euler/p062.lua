-- Project Euler 62: smallest cube with exactly five cube permutations
local function key(n)
	local t = {}
	for c in tostring(n):gmatch(".") do t[#t + 1] = c end
	table.sort(t)
	return table.concat(t)
end
local groups, first = {}, {}
local n, digits = 1, 1
local done = false
while not done do
	-- finish a whole digit length before checking, so counts are final
	local cube = n * n * n
	local len = #tostring(cube)
	if len > digits then
		local best
		for k, c in pairs(groups) do
			if c == 5 and (not best or first[k] < best) then best = first[k] end
		end
		if best then print(best) done = true end
		groups, first, digits = {}, {}, len
	end
	local k = key(cube)
	groups[k] = (groups[k] or 0) + 1
	if not first[k] then first[k] = cube end
	n = n + 1
end

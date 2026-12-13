-- Project Euler 96: sum of the top left 3 digit numbers of 50 solved sudokus
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local data = require "data"
local function solve(g)
	-- pick the empty cell with the fewest options
	local bi, bopts, bn = nil, nil, 10
	for i = 0, 80 do
		if g[i] == 0 then
			local r, c = i // 9, i % 9
			local used = {}
			for k = 0, 8 do
				used[g[r * 9 + k]] = true
				used[g[k * 9 + c]] = true
				used[g[(r // 3 * 3 + k // 3) * 9 + c // 3 * 3 + k % 3]] = true
			end
			local opts = {}
			for v = 1, 9 do if not used[v] then opts[#opts + 1] = v end end
			if #opts < bn then bi, bopts, bn = i, opts, #opts end
			if bn == 0 then return false end
		end
	end
	if not bi then return true end
	for _, v in ipairs(bopts) do
		g[bi] = v
		if solve(g) then return true end
	end
	g[bi] = 0
	return false
end
local total, g, row = 0, nil, 0
local function finish()
	if g then
		solve(g)
		total = total + g[0] * 100 + g[1] * 10 + g[2]
	end
end
for line in data("0096_sudoku.txt"):gmatch("[^\r\n]+") do
	if line:find("Grid") then
		finish()
		g, row = {}, 0
	else
		for k = 1, 9 do g[row * 9 + k - 1] = line:byte(k) - 48 end
		row = row + 1
	end
end
finish()
print(total)

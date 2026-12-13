-- Project Euler 84: three most likely Monopoly squares with two 4-sided dice
-- exact Markov chain over (square, doubles in a row), iterated until it settles
local JAIL = 10
local CC = {[2] = true, [17] = true, [33] = true}
local CH = {[7] = true, [22] = true, [36] = true}
-- where landing on sq can send you, as {square, probability}
local function land(sq)
	if sq == 30 then return {{JAIL, 1}} end
	if CC[sq] then return {{0, 1 / 16}, {JAIL, 1 / 16}, {sq, 14 / 16}} end
	if CH[sq] then
		local r = (sq + 5) // 10 * 10 + 5
		if r >= 40 then r = r - 40 end
		local u = (sq >= 12 and sq < 28) and 28 or 12
		local t = {{0, 1 / 16}, {JAIL, 1 / 16}, {11, 1 / 16}, {24, 1 / 16}, {39, 1 / 16},
			{5, 1 / 16}, {r, 2 / 16}, {u, 1 / 16}, {sq, 6 / 16}}
		-- back three squares
		for _, v in ipairs(land(sq - 3)) do t[#t + 1] = {v[1], v[2] / 16} end
		return t
	end
	return {{sq, 1}}
end
local p = {}
for i = 0, 119 do p[i] = 0 end
p[0] = 1
for _ = 1, 200 do
	local q = {}
	for i = 0, 119 do q[i] = 0 end
	for s = 0, 119 do
		local pr = p[s]
		if pr > 0 then
			local sq, dbl = s // 3, s % 3
			for d1 = 1, 4 do for d2 = 1, 4 do
				local w = pr / 16
				if d1 == d2 and dbl == 2 then
					q[JAIL * 3] = q[JAIL * 3] + w
				else
					local nd = d1 == d2 and dbl + 1 or 0
					for _, v in ipairs(land((sq + d1 + d2) % 40)) do
						-- jail ends the run of doubles
						local k = v[1] == JAIL and JAIL * 3 or v[1] * 3 + nd
						q[k] = q[k] + w * v[2]
					end
				end
			end end
		end
	end
	p = q
end
local sq = {}
for i = 0, 39 do sq[i + 1] = {i, p[i * 3] + p[i * 3 + 1] + p[i * 3 + 2]} end
table.sort(sq, function(a, b) return a[2] > b[2] end)
print(string.format("%02d%02d%02d", sq[1][1], sq[2][1], sq[3][1]))

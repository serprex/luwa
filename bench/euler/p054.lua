-- Project Euler 54: poker hands won by player 1
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local data = require "data"
local vals = {T = 10, J = 11, Q = 12, K = 13, A = 14}
-- a hand's score as a list compared in order: category then tie breakers
local function score(cards)
	local count, suits, flush = {}, {}, true
	for i, c in ipairs(cards) do
		local v = vals[c:sub(1, 1)] or tonumber(c:sub(1, 1))
		count[v] = (count[v] or 0) + 1
		suits[i] = c:sub(2, 2)
		if suits[i] ~= suits[1] then flush = false end
	end
	local groups = {}
	for v, n in pairs(count) do groups[#groups + 1] = {n, v} end
	table.sort(groups, function(a, b)
		if a[1] ~= b[1] then return a[1] > b[1] end
		return a[2] > b[2]
	end)
	local ranks = {}
	for i, g in ipairs(groups) do ranks[i] = g[2] end
	local straight = #groups == 5 and groups[1][2] - groups[5][2] == 4
	if #groups == 5 and groups[1][2] == 14 and groups[2][2] == 5 then
		straight, ranks = true, {5, 4, 3, 2, 1}
	end
	local cat
	if straight and flush then cat = 8
	elseif groups[1][1] == 4 then cat = 7
	elseif groups[1][1] == 3 and groups[2][1] == 2 then cat = 6
	elseif flush then cat = 5
	elseif straight then cat = 4
	elseif groups[1][1] == 3 then cat = 3
	elseif groups[1][1] == 2 and groups[2][1] == 2 then cat = 2
	elseif groups[1][1] == 2 then cat = 1
	else cat = 0 end
	table.insert(ranks, 1, cat)
	return ranks
end
local wins = 0
for line in data("0054_poker.txt"):gmatch("[^\r\n]+") do
	local cards = {}
	for c in line:gmatch("%S+") do cards[#cards + 1] = c end
	local a = score{table.unpack(cards, 1, 5)}
	local b = score{table.unpack(cards, 6, 10)}
	for i = 1, #a do
		if a[i] ~= b[i] then
			if a[i] > b[i] then wins = wins + 1 end
			break
		end
	end
end
print(wins)

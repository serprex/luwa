-- Project Euler 107: saving from replacing the network with a minimum spanning tree
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local data = require "data"
local w, total = {}, 0
for line in data("0107_network.txt"):gmatch("[^\r\n]+") do
	local r = {}
	for v in (line .. ","):gmatch("([^,]*),") do r[#r + 1] = tonumber(v) or false end
	w[#w + 1] = r
end
local n = #w
for i = 1, n do for j = i + 1, n do if w[i][j] then total = total + w[i][j] end end end
-- Prim's algorithm
local intree, dist = {true}, {}
for j = 2, n do dist[j] = w[1][j] or math.huge end
local mst = 0
for _ = 2, n do
	local bj, bd = nil, math.huge
	for j = 2, n do if not intree[j] and dist[j] < bd then bj, bd = j, dist[j] end end
	intree[bj] = true
	mst = mst + bd
	for j = 2, n do
		if not intree[j] and w[bj][j] and w[bj][j] < dist[j] then dist[j] = w[bj][j] end
	end
end
print(total - mst)

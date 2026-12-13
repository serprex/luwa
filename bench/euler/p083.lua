-- Project Euler 83: minimal path sum moving in all four directions
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local m = require "matrix"("0083_matrix.txt")
local n = #m
-- Dijkstra with a binary heap of {cost, y, x}
local heap = {}
local function push(c, y, x)
	local i = #heap + 1
	heap[i] = {c, y, x}
	while i > 1 do
		local p = i // 2
		if heap[p][1] <= heap[i][1] then break end
		heap[p], heap[i] = heap[i], heap[p]
		i = p
	end
end
local function pop()
	local top = heap[1]
	local last = table.remove(heap)
	if #heap > 0 then
		heap[1] = last
		local i = 1
		while true do
			local l, r, s = 2 * i, 2 * i + 1, i
			if l <= #heap and heap[l][1] < heap[s][1] then s = l end
			if r <= #heap and heap[r][1] < heap[s][1] then s = r end
			if s == i then break end
			heap[s], heap[i] = heap[i], heap[s]
			i = s
		end
	end
	return top
end
local dist = {}
for y = 1, n do dist[y] = {} end
push(m[1][1], 1, 1)
while true do
	local c, y, x = table.unpack(pop())
	if not dist[y][x] then
		dist[y][x] = c
		if y == n and x == n then print(c) break end
		for _, d in ipairs{{1, 0}, {-1, 0}, {0, 1}, {0, -1}} do
			local ny, nx = y + d[1], x + d[2]
			if ny >= 1 and ny <= n and nx >= 1 and nx <= n and not dist[ny][nx] then
				push(c + m[ny][nx], ny, nx)
			end
		end
	end
end

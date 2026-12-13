-- Project Euler 74: digit factorial chains below a million with 60 non-repeating terms
local f = {[0] = 1}
for i = 1, 9 do f[i] = f[i - 1] * i end
local function next(n)
	local s = 0
	repeat s = s + f[n % 10] n = n // 10 until n == 0
	return s
end
local len = {}
local count = 0
for start = 1, 999999 do
	local seen, path, n = {}, {}, start
	while not len[n] and not seen[n] do
		seen[n] = #path + 1
		path[#path + 1] = n
		n = next(n)
	end
	local tail, stop = len[n], #path
	if not tail then
		-- n starts a loop, everything on it has the loop length
		tail = #path - seen[n] + 1
		for i = seen[n], #path do len[path[i]] = tail end
		stop = seen[n] - 1
	end
	for i = stop, 1, -1 do
		tail = tail + 1
		len[path[i]] = tail
	end
	if len[start] == 60 then count = count + 1 end
end
print(count)

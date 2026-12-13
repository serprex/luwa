-- Project Euler 98: largest square formed by an anagramic word pair
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local data = require "data"
local function key(w)
	local t = {}
	for c in w:gmatch(".") do t[#t + 1] = c end
	table.sort(t)
	return table.concat(t)
end
local groups = {}
for w in data("0098_words.txt"):gmatch('"(%u+)"') do
	local k = key(w)
	groups[k] = groups[k] or {}
	table.insert(groups[k], w)
end
local squares = {}
local function squaresof(len)
	if not squares[len] then
		local t, n = {}, 1
		while true do
			local s = tostring(n * n)
			if #s > len then break end
			if #s == len then t[#t + 1] = s end
			n = n + 1
		end
		squares[len] = t
	end
	return squares[len]
end
local sqset = {}
local best = 0
for _, ws in pairs(groups) do
	for i = 1, #ws do for j = i + 1, #ws do
		local a, b = ws[i], ws[j]
		for _, s in ipairs(squaresof(#a)) do
			-- map letters of a to digits of s, one to one
			local l2d, d2l, ok = {}, {}, true
			for k = 1, #a do
				local c, d = a:sub(k, k), s:sub(k, k)
				if (l2d[c] and l2d[c] ~= d) or (d2l[d] and d2l[d] ~= c) then ok = false break end
				l2d[c], d2l[d] = d, c
			end
			if ok then
				local t = {}
				for k = 1, #b do t[k] = l2d[b:sub(k, k)] end
				local v = table.concat(t)
				if v:sub(1, 1) ~= "0" then
					local n = tonumber(v)
					local r = math.floor(math.sqrt(n) + 0.5)
					if r * r == n then
						best = math.max(best, n, tonumber(s))
					end
				end
			end
		end
	end end
end
print(best)

-- Project Euler 79: shortest passcode matching the login attempts
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local data = require "data"
-- each attempt gives digit order constraints, sort them topologically
local after, present = {}, {}
for line in data("0079_keylog.txt"):gmatch("%d+") do
	for i = 1, 3 do present[line:sub(i, i)] = true end
	for i = 1, 2 do
		local a, b = line:sub(i, i), line:sub(i + 1, i + 1)
		after[b] = after[b] or {}
		after[b][a] = true
	end
end
local out, done = {}, {}
while true do
	local pick
	for d = 0, 9 do
		local c = tostring(d)
		if present[c] and not done[c] then
			local ready = true
			for a in pairs(after[c] or {}) do if not done[a] then ready = false end end
			if ready then pick = c break end
		end
	end
	if not pick then break end
	done[pick] = true
	out[#out + 1] = pick
end
print(table.concat(out))

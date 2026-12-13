-- Project Euler 68: largest 16 digit string for a magic 5-gon ring
-- outer[i], inner[i], inner[i % 5 + 1] make line i
local outer, inner, used = {}, {}, {}
local best = ""
local function check()
	local total = outer[1] + inner[1] + inner[2]
	local start = 1
	for i = 1, 5 do
		if outer[i] + inner[i] + inner[i % 5 + 1] ~= total then return end
		if outer[i] < outer[start] then start = i end
	end
	local t = {}
	for k = 0, 4 do
		local i = (start + k - 1) % 5 + 1
		t[#t + 1] = outer[i] .. inner[i] .. inner[i % 5 + 1]
	end
	local s = table.concat(t)
	if #s == 16 and s > best then best = s end
end
local function place(k)
	if k > 10 then check() return end
	for v = 1, 10 do
		if not used[v] then
			used[v] = true
			if k <= 5 then inner[k] = v else outer[k - 5] = v end
			place(k + 1)
			used[v] = false
		end
	end
end
place(1)
print(best)

-- Project Euler 61: sum of the cyclic set of six 4 digit figurate numbers
local function fig(k, n)
	if k == 3 then return n * (n + 1) // 2
	elseif k == 4 then return n * n
	elseif k == 5 then return n * (3 * n - 1) // 2
	elseif k == 6 then return n * (2 * n - 1)
	elseif k == 7 then return n * (5 * n - 3) // 2
	else return n * (3 * n - 2) end
end
-- nums[k] lists the 4 digit k-gonal numbers
local nums = {}
for k = 3, 8 do
	local t, n = {}, 1
	while true do
		local v = fig(k, n)
		if v >= 10000 then break end
		if v >= 1000 and v % 100 >= 10 then t[#t + 1] = v end
		n = n + 1
	end
	nums[k] = t
end
local chain, used, answer = {}, {}, nil
local function go(depth)
	if depth == 6 then
		if chain[6] % 100 == chain[1] // 100 then
			local s = 0
			for i = 1, 6 do s = s + chain[i] end
			answer = s
		end
		return
	end
	local tail = chain[depth] % 100
	for k = 3, 7 do
		if not used[k] then
			used[k] = true
			for _, v in ipairs(nums[k]) do
				if v // 100 == tail then
					chain[depth + 1] = v
					go(depth + 1)
					if answer then return end
				end
			end
			used[k] = false
		end
	end
end
-- the octagonal number starts the cycle
used[8] = true
for _, v in ipairs(nums[8]) do
	chain[1] = v
	go(1)
	if answer then break end
end
print(answer)

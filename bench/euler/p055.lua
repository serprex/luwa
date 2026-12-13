-- Project Euler 55: Lychrel numbers below 10000
-- numbers as digit lists, lowest digit first
local function lychrel(n)
	local d = {}
	while n > 0 do d[#d + 1] = n % 10 n = n // 10 end
	for _ = 1, 49 do
		local r, carry, len = {}, 0, #d
		for i = 1, len do
			local v = d[i] + d[len + 1 - i] + carry
			r[i] = v % 10
			carry = v // 10
		end
		if carry > 0 then r[len + 1] = carry end
		d = r
		local pal = true
		for i = 1, #d // 2 do
			if d[i] ~= d[#d + 1 - i] then pal = false break end
		end
		if pal then return false end
	end
	return true
end
local count = 0
for n = 1, 9999 do if lychrel(n) then count = count + 1 end end
print(count)

-- Unsigned big integers: tables of base 10^7 limbs, lowest limb first
local base <const> = 10000000
local M = {}

function M.new(n)
	local a = {}
	repeat a[#a + 1] = n % base n = n // base until n == 0
	return a
end

function M.fromstr(s)
	local a = {}
	for i = #s, 1, -7 do a[#a + 1] = tonumber(s:sub(math.max(1, i - 6), i)) end
	return a
end

-- drop zero limbs from the top, keeping at least one
local function trim(a)
	while #a > 1 and a[#a] == 0 do a[#a] = nil end
	return a
end

function M.add(a, b)
	local r, carry = {}, 0
	for i = 1, math.max(#a, #b) do
		local v = (a[i] or 0) + (b[i] or 0) + carry
		r[i] = v % base
		carry = v // base
	end
	if carry > 0 then r[#r + 1] = carry end
	return r
end

-- a - b, a must not be smaller than b
function M.sub(a, b)
	local r, borrow = {}, 0
	for i = 1, #a do
		local v = a[i] - (b[i] or 0) - borrow
		if v < 0 then v = v + base borrow = 1 else borrow = 0 end
		r[i] = v
	end
	return trim(r)
end

-- a times a small integer n, n below 2^32
function M.muls(a, n)
	local r, carry = {}, 0
	for i = 1, #a do
		local v = a[i] * n + carry
		r[i] = v % base
		carry = v // base
	end
	while carry > 0 do r[#r + 1] = carry % base carry = carry // base end
	return trim(r)
end

function M.mul(a, b)
	local r = {}
	for i = 1, #a + #b do r[i] = 0 end
	for i = 1, #a do
		local ai, carry = a[i], 0
		if ai ~= 0 then
			for j = 1, #b do
				local v = r[i + j - 1] + ai * b[j] + carry
				r[i + j - 1] = v % base
				carry = v // base
			end
			local k = i + #b
			while carry > 0 do
				local v = r[k] + carry
				r[k] = v % base
				carry = v // base
				k = k + 1
			end
		end
	end
	return trim(r)
end

function M.pow(a, e)
	local r = {1}
	while e > 0 do
		if e % 2 == 1 then r = M.mul(r, a) end
		e = e // 2
		if e > 0 then a = M.mul(a, a) end
	end
	return r
end

-- compare: -1, 0 or 1
function M.cmp(a, b)
	if #a ~= #b then return #a < #b and -1 or 1 end
	for i = #a, 1, -1 do
		if a[i] ~= b[i] then return a[i] < b[i] and -1 or 1 end
	end
	return 0
end

function M.tostr(a)
	local t = {tostring(a[#a])}
	for i = #a - 1, 1, -1 do t[#t + 1] = string.format("%07d", a[i]) end
	return table.concat(t)
end

function M.digitsum(a)
	local s = 0
	for i = 1, #a do
		local v = a[i]
		while v > 0 do s = s + v % 10 v = v // 10 end
	end
	return s
end

function M.ndigits(a)
	local top, n = a[#a], 0
	repeat n = n + 1 top = top // 10 until top == 0
	return (#a - 1) * 7 + n
end

return M

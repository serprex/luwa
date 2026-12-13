-- Pure Lua stand-in for the lbn module that benchgame's pidigits.lua uses
-- A number is a table of base 1e7 digits, least significant first, with s the sign, 1 or -1
-- Zero has no digits & s = 1
local B = 10000000
local mt = {}
local M = {}

local function new(s) return setmetatable({ s = s }, mt) end

-- drop zero digits from the top
local function norm(a)
	local n = #a
	while n > 0 and a[n] == 0 do
		a[n] = nil
		n = n - 1
	end
	if n == 0 then a.s = 1 end
	return a
end

-- a number from an integer, numbers pass through
local function from(x)
	if getmetatable(x) == mt then return x end
	x = math.tointeger(x)
	local a = new(x < 0 and -1 or 1)
	x = math.abs(x)
	local i = 1
	while x > 0 do
		a[i] = x % B
		x = x // B
		i = i + 1
	end
	return a
end

-- compare |a| & |b|, -1 0 or 1
local function cmpabs(a, b)
	if #a ~= #b then return #a < #b and -1 or 1 end
	for i = #a, 1, -1 do
		if a[i] ~= b[i] then return a[i] < b[i] and -1 or 1 end
	end
	return 0
end

-- |a| + |b| with sign s
local function addabs(a, b, s)
	local r, c = new(s), 0
	for i = 1, math.max(#a, #b) do
		local x = (a[i] or 0) + (b[i] or 0) + c
		if x >= B then r[i] = x - B; c = 1 else r[i] = x; c = 0 end
	end
	if c > 0 then r[#r + 1] = c end
	return r
end

-- |a| - |b| with sign s, needs |a| >= |b|
local function subabs(a, b, s)
	local r, c = new(s), 0
	for i = 1, #a do
		local x = a[i] - (b[i] or 0) - c
		if x < 0 then r[i] = x + B; c = 1 else r[i] = x; c = 0 end
	end
	return norm(r)
end

-- a with sign as plus b with sign bs
local function addsg(a, as, b, bs)
	if as == bs then return addabs(a, b, as) end
	if cmpabs(a, b) >= 0 then return subabs(a, b, as) end
	return subabs(b, a, bs)
end

local function mul(a, b)
	local r = new(a.s * b.s)
	local na, nb = #a, #b
	for i = 1, na + nb do r[i] = 0 end
	for i = 1, na do
		local ai, c = a[i], 0
		if ai ~= 0 then
			for j = 1, nb do
				local x = r[i + j - 1] + ai * b[j] + c
				c = x // B
				r[i + j - 1] = x % B
			end
			local k = i + nb
			while c > 0 do
				local x = r[k] + c
				c = x // B
				r[k] = x % B
				k = k + 1
			end
		end
	end
	return norm(r)
end

-- floor of a / b for a >= 0 & b > 0, long division one base 1e7 digit at a time
local function div(a, b)
	assert(a.s > 0 and b.s > 0 and #b > 0, "div wants a >= 0 & b > 0")
	local n = #b
	-- the top two digits of b, the guess for each quotient digit divides by this
	local fb = b[n] * B + (b[n - 1] or 0)
	-- the quotient has at most #a - n + 1 digits, so r starts as the top n - 1 digits of a
	local q, r = new(1), new(1)
	local top = #a - n + 1
	for i = top + 1, #a do r[i - top] = a[i] end
	for i = top, 1, -1 do
		table.insert(r, 1, a[i])
		norm(r)
		local d = 0
		if cmpabs(r, b) >= 0 then
			local fr = ((r[n + 1] or 0) * B + r[n]) * B + (r[n - 1] or 0)
			d = math.floor(fr / fb)
			if d >= B then d = B - 1 end
			local t = mul(b, from(d))
			while cmpabs(t, r) > 0 do
				d = d - 1
				t = subabs(t, b, 1)
			end
			r = subabs(r, t, 1)
			while cmpabs(r, b) >= 0 do
				d = d + 1
				r = subabs(r, b, 1)
			end
		end
		q[i] = d
	end
	return norm(q)
end

-- compare a & b with signs, -1 0 or 1
local function cmp(a, b)
	if a.s ~= b.s then return a.s < b.s and -1 or 1 end
	return a.s * cmpabs(a, b)
end

mt.__lt = function(a, b) return cmp(from(a), from(b)) < 0 end
mt.__le = function(a, b) return cmp(from(a), from(b)) <= 0 end
mt.__eq = function(a, b) return cmp(a, b) == 0 end

M.number = from
function M.tonumber(a)
	local v = 0
	for i = #a, 1, -1 do v = v * B + a[i] end
	return a.s * v
end
function M.add(a, b)
	a, b = from(a), from(b)
	return addsg(a, a.s, b, b.s)
end
function M.sub(a, b)
	a, b = from(a), from(b)
	return addsg(a, a.s, b, -b.s)
end
function M.mul(a, b) return mul(from(a), from(b)) end
function M.div(a, b) return div(from(a), from(b)) end
return M

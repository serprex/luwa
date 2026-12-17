local _luwa <const> = ...
_G = _ENV

math.mininteger = -9223372036854775807 - 1 -- 9223372036854775808 alone is a float
math.maxinteger = 9223372036854775807
math.pi = 0x1.921fb54442d18p1
math.huge = 1./0.
package.config = '/\n;\n?\n!\n-\n'
package.loaded = {
	_G = _ENV,
	coroutine = coroutine,
	debug = debug,
	io = io,
	math = math,
	os = os,
	package = package,
	string = string,
	table = table,
	utf8 = utf8,
}

-- capture globals so that behavior doesn't change if rebound
local _rawget <const>, _rawset <const>, _type <const> = rawget, rawset, type
local _setmetatable <const>, _rawequal <const> = setmetatable, rawequal
local _error, _next <const>, _select <const>, _pcall <const> = error, next, select, pcall
local debug_getmetatable <const>, debug_setmetatable <const> = debug.getmetatable, debug.setmetatable
local math_type <const> = math.type
local string_byte <const>, string_char <const> = string.byte, string.char
local table_unpack = table.unpack
local co_create <const>, co_resume <const>, co_running <const> = coroutine.create, coroutine.resume, coroutine.running
local math_floor <const>, math_ceil = math.floor, math.ceil
local pkg <const> = package
local minint <const>, maxint <const> = math.mininteger, math.maxinteger
-- How many args the function level frames under the caller got, up to its paramc: level 1 is the function
-- calling argsof. Only for functions that aren't vararg, see frame.dotsof. Tells a missing arg from nil without
-- taking ..., as a vararg function costs more to call. It's slow itself, so only call it once an arg is nil
local _frame <const> = _luwa.frame
local fmod <const> = _luwa.fmod
local argsof <const> = function(level)
	local _, _, _, _, n = _frame(nil, level + 1)
	return n
end
-- prelude functions defined below, set once they are
local _tonumber, string_rep, string_upper, string_find, string_gsub, string_gmatch, table_concat
local package_searchpath

-- A float with an integer value becomes that integer, anything else but an integer gives nil.
-- A number string converts first
local tointeger <const> = function(x)
	if _type(x) == 'string' then
		x = _tonumber(x)
	end
	local ty = math_type(x)
	if ty == 'integer' then
		return x
	elseif ty == 'float' and x >= -0x1p63 and x < 0x1p63 and x == x // 1 then
		return math_floor(x)
	end
end
math.tointeger = tointeger

-- Remainder of a / b, rounded toward zero, so it has the sign of a, like C fmod
function math.fmod(a, b)
	if math_type(a) == 'integer' and math_type(b) == 'integer' then
		if b == 0 then
			_error("bad argument #2 to 'fmod' (zero)", 2)
		elseif b == -1 then
			return 0 -- avoids minint % -1
		end
		local m = a % b
		-- Lua's % has the sign of b, flip it to the sign of a
		if m ~= 0 and (m ~ a) < 0 then
			m = m - b
		end
		return m
	end
	local x, y = _tonumber(a), _tonumber(b)
	if not x then
		_error("bad argument #1 to 'fmod' (number expected, got " .. _type(a) .. ")", 2)
	elseif not y then
		_error("bad argument #2 to 'fmod' (number expected, got " .. _type(b) .. ")", 2)
	end
	return fmod(x * 1.0, y * 1.0)
end



-- String metatable. Arith metamethods get added below, like Lua 5.4
local strmt = { __index = string }
debug_setmetatable('', strmt)

local _assert <const> = assert

-- table.unpack is native
table_unpack = table.unpack
local string_sub <const> = string.sub
local reinterp <const> = _luwa.reinterp

-- string.pack, string.unpack & string.packsize, following lstrlib.c
local packsizes <const> = {
	[98] = 1, [66] = 1, -- b B
	[104] = 2, [72] = 2, -- h H
	[105] = 4, [73] = 4, -- i I
	[108] = 8, [76] = 8, -- l L
	[106] = 8, [74] = 8, -- j J
	[84] = 8, -- T
}
-- Set below: the name of the prelude function the running Lua code called, & how it was called
local argsite
-- Raises C Lua's error for a bad arg k of the prelude function the running Lua code called.
-- Names it like luaL_argerror does, else name
local argerr <const> = function(k, name, msg)
	local site, what = argsite()
	if what == 'method' then
		-- a method's self isn't counted
		k = k - 1
		if k == 0 then
			_error("calling '" .. (site or name) .. "' on bad self (" .. msg .. ")")
		end
	end
	_error("bad argument #" .. k .. " to '" .. (site or name) .. "' (" .. msg .. ")")
end
-- Userdata standing for light userdata, see debug.upvalueid
local islight <const> = debug_setmetatable({}, { __mode = 'k' })
-- Argument checks like C Lua's luaL_check*. What luaL_typeerror calls v: 'no value' when there's no such arg, else its metatable's __name
-- if that's a string, else its type. A light userdata is 'light userdata'
local argtypename <const> = function(v, none)
	if none then
		return 'no value'
	end
	local mt = debug_getmetatable(v)
	local tn = mt and _rawget(mt, '__name')
	if _type(tn) == 'string' then
		return tn
	end
	return islight[v] and 'light userdata' or _type(v)
end
-- argc is how many args a function got, arg n past it is "no value" rather than nil.
-- The check functions below take nil for argc to mean the args of the function calling them, see argsof
local argtype <const> = function(v, n, argc)
	return argtypename(v, n > argc)
end
local argexpect <const> = { s = 'string', i = 'number', n = 'number', t = 'table', T = 'table or string', m = 'nil or table', f = 'function' }
-- v as arg letter c wants it, or nil & what's wrong. none is when there's no such arg
local function argconv(c, opt, v, none)
	if none and c == 'v' and not opt then
		return nil, 'value expected'
	end
	-- b: an int in 0..255
	if c == 'b' then
		local x, msg = argconv('i', opt, v, none)
		if x and (x < 0 or x > 255) then
			return nil, 'value out of range'
		end
		return x, msg
	end
	local ty = _type(v)
	if c == 'v' or (opt or c == 'm') and v == nil then
		return v
	elseif c == 's' then
		if ty == 'string' then
			return v
		elseif ty == 'number' then
			return v .. ''
		end
	elseif c == 'i' or c == 'n' then
		local x = ty == 'string' and _tonumber(v) or v
		if math_type(x) == 'integer' then
			return c == 'n' and ty == 'string' and x + 0.0 or x
		elseif math_type(x) == 'float' then
			if c == 'n' then
				return x
			end
			local y = tointeger(x)
			if y then
				return y
			end
			return nil, 'number has no integer representation'
		end
	elseif c == 'f' then
		if ty == 'function' then
			return v
		end
	elseif ty == 'table' or c == 'T' and ty == 'string' then
		return v
	end
	return nil, argexpect[c] .. ' expected, got ' .. argtypename(v, none)
end
-- v as arg letter c wants it, else raises C Lua's error for arg n of fname.
-- none is when there's no such arg
local checkarg <const> = function(c, v, n, fname, none)
	local x, msg = argconv(c, false, v, none)
	if msg then
		argerr(n, fname, msg)
	end
	return x
end
-- v as an integer, number strings & floats with an integer value convert
local checkint <const> = function(v, n, fname, argc)
	if math_type(v) == 'integer' then
		return v
	end
	local x = checkarg('i', v, n, fname, v == nil and n > (argc or argsof(2)))
	return x
end
-- v as a float, number strings convert, like luaL_checknumber
local checkflt <const> = function(v, n, fname, argc)
	return checkarg('n', v, n, fname, v == nil and n > (argc or argsof(2))) + 0.0
end
-- s as a string, numbers turn into strings
local checkstr <const> = function(s, n, fname, argc)
	if _type(s) == 'string' then
		return s
	end
	local x = checkarg('s', s, n, fname, s == nil and n > (argc or argsof(2)))
	return x
end
-- Arg k of string.pack as arg letter c wants it. A number for 'n' is always a float.
-- A missing arg is nil, as C Lua's pack pushes a nil after its args
local packarg <const> = function(c, k, v)
	local x = checkarg(c, v, k, 'pack', false)
	-- only ints get + 0.0, as -0.0 + 0.0 is 0.0
	if c == 'n' and math_type(x) == 'integer' then
		return x + 0.0
	end
	return x
end
-- Reads one option, like getoption in lstrlib.c.
-- Gives the next i, option byte, size & maxalign, which '!' sets
local sizeopt <const> = function(fmt, i, maxalign)
	local c = string_byte(fmt, i)
	i = i + 1
	-- digits after the option, nil if none. Stops before overflow like getnum
	local n
	local start = i
	local d = string_byte(fmt, i)
	if d and d >= 48 and d <= 57 then
		n = 0
		repeat
			n = n * 10 + d - 48
			i = i + 1
			d = string_byte(fmt, i)
		until not (d and d >= 48 and d <= 57 and n <= (0x7fffffffffffffff - 9) // 10)
	end
	if c == 105 or c == 73 or c == 115 or c == 33 then -- i I s !
		local def = c == 33 and 16 or c == 115 and 8 or 4
		if n and (n < 1 or n > 16) then
			_error("integral size (" .. n .. ") out of limits [1,16]")
		end
		if c == 33 then
			return i, c, 0, n or def
		end
		return i, c, n or def, maxalign
	elseif c == 99 then -- c
		if not n then
			_error("missing size for format option 'c'")
		end
		return i, c, n, maxalign
	end
	-- options other than i I s ! c don't take digits, so give them back
	i = start
	if packsizes[c] then
		return i, c, packsizes[c], maxalign
	elseif c == 100 or c == 110 then -- d n
		return i, c, 8, maxalign
	elseif c == 102 then -- f
		return i, c, 4, maxalign
	elseif c == 120 then -- x
		return i, c, 1, maxalign
	elseif c == 122 or c == 88 or c == 60 or c == 61 or c == 62 or c == 32 then -- z X < = > space
		return i, c, 0, maxalign
	end
	_error("invalid format option '" .. string_char(c) .. "'")
end
-- One option & the padding to align it at offset total, like getdetails.
-- Gives the next i, option byte, size, padding & maxalign
local packstep <const> = function(fmt, i, n, total, maxalign, name)
	local c, sz, align
	i, c, sz, maxalign = sizeopt(fmt, i, maxalign)
	align = sz
	if c == 88 then -- X aligns to the next option, which takes no space
		local c2
		if i <= n then
			i, c2, align, maxalign = sizeopt(fmt, i, maxalign)
		end
		if not c2 or c2 == 99 or align == 0 then
			argerr(1, name, "invalid next option for option 'X'")
		end
	end
	local pad = 0
	if align > 1 and c ~= 99 then
		if align > maxalign then
			align = maxalign
		end
		if align & (align - 1) ~= 0 then
			argerr(1, name, "format asks for alignment not power of 2")
		end
		pad = (align - (total & (align - 1))) & (align - 1)
	end
	return i, c, sz, pad, maxalign
end
-- n bytes of x, bytes past 8 are 255 when neg else 0
local intbytes <const> = function(x, n, little, neg)
	local b = {}
	for j = 0, n - 1 do
		b[little and j + 1 or n - j] = j < 8 and (x >> (j * 8) & 255) or (neg and 255 or 0)
	end
	return string_char(table_unpack(b, 1, n))
end
-- Reads an int of sz bytes at pos. Bytes past 8 must be sign or zero fill
local getint <const> = function(s, pos, sz, little, signed)
	local x = 0
	for j = (sz < 8 and sz or 8) - 1, 0, -1 do
		x = x << 8 | string_byte(s, little and pos + j or pos + sz - 1 - j)
	end
	if sz < 8 then
		if signed then
			local m = 1 << (sz * 8 - 1)
			x = (x ~ m) - m
		end
	elseif sz > 8 then
		local fill = (not signed or x >= 0) and 0 or 255
		for j = 8, sz - 1 do
			if string_byte(s, little and pos + j or pos + sz - 1 - j) ~= fill then
				_error(sz .. "-byte integer does not fit into Lua Integer")
			end
		end
	end
	return x
end
function string.pack(fmt, ...)
	-- the common case, from luwa's compiler
	if fmt == '<i4' then
		local x = ...
		if math_type(x) == 'integer' and x >= -0x80000000 and x < 0x80000000 then
			return string_char(x & 255, x >> 8 & 255, x >> 16 & 255, x >> 24 & 255)
		end
	end
	local out, argi, little, maxalign, total = {}, 1, true, 1, 0
	local i, n = 1, #fmt
	while i <= n do
		local c, sz, pad
		i, c, sz, pad, maxalign = packstep(fmt, i, n, total, maxalign, 'pack')
		if sz + pad > 0x7fffffffffffffff - total then
			argerr(argi, 'pack', 'result too long')
		end
		total = total + sz + pad
		if pad > 0 then
			out[#out + 1] = string_rep('\0', pad)
		end
		if c == 60 or c == 61 then -- < =
			little = true
		elseif c == 62 then -- >
			little = false
		elseif packsizes[c] then
			argi = argi + 1
			local v = packarg('i', argi, _select(argi - 1, ...))
			local signed = c >= 97
			if sz < 8 then
				if signed then
					local lim = 1 << (sz * 8 - 1)
					if v < -lim or v >= lim then
						argerr(argi, 'pack', 'integer overflow')
					end
				elseif v < 0 or v >= 1 << (sz * 8) then
					argerr(argi, 'pack', 'unsigned overflow')
				end
			end
			out[#out + 1] = intbytes(v, sz, little, signed and v < 0)
		elseif c == 100 or c == 110 then -- d n
			argi = argi + 1
			out[#out + 1] = intbytes(reinterp(packarg('n', argi, _select(argi - 1, ...))), 8, little, false)
		elseif c == 102 then -- f
			argi = argi + 1
			out[#out + 1] = intbytes(reinterp(packarg('n', argi, _select(argi - 1, ...)), 32), 4, little, false)
		elseif c == 99 then -- c
			argi = argi + 1
			local s = packarg('s', argi, _select(argi - 1, ...))
			if #s > sz then
				argerr(argi, 'pack', 'string longer than given size')
			end
			out[#out + 1] = s
			if #s < sz then
				out[#out + 1] = string_rep('\0', sz - #s)
			end
		elseif c == 115 then -- s
			argi = argi + 1
			local s = packarg('s', argi, _select(argi - 1, ...))
			if sz < 8 and #s >= 1 << (sz * 8) then
				argerr(argi, 'pack', 'string length does not fit in given size')
			end
			out[#out + 1] = intbytes(#s, sz, little, false)
			out[#out + 1] = s
			total = total + #s
		elseif c == 122 then -- z
			argi = argi + 1
			local s = packarg('s', argi, _select(argi - 1, ...))
			if string_find(s, '\0', 1, true) then
				argerr(argi, 'pack', 'string contains zeros')
			end
			out[#out + 1] = s
			out[#out + 1] = '\0'
			total = total + #s + 1
		elseif c == 120 then -- x
			out[#out + 1] = '\0'
		end
	end
	return table_concat(out)
end
function string.packsize(fmt)
	local size, i, n, maxalign = 0, 1, #fmt, 1
	while i <= n do
		local c, sz, pad
		i, c, sz, pad, maxalign = packstep(fmt, i, n, size, maxalign, 'packsize')
		if c == 115 or c == 122 then -- s z
			argerr(1, 'packsize', 'variable-length format')
		end
		sz = sz + pad
		if size > 0x7fffffffffffffff - sz then
			argerr(1, 'packsize', 'format result too large')
		end
		size = size + sz
	end
	return size
end
function string.unpack(fmt, s, pos)
	if _type(s) == 'number' then
		s = s .. ''
	end
	local ld = #s
	pos = pos or 1
	if pos < 0 then
		pos = pos < -ld and 1 or ld + pos + 1
	elseif pos == 0 then
		pos = 1
	end
	if pos - 1 > ld then
		argerr(3, 'unpack', 'initial position out of string')
	end
	-- the common case, from luwa's compiler
	if fmt == '<i4' then
		local a, b, c, d = string_byte(s, pos, pos + 3)
		if not d then
			argerr(2, 'unpack', 'data string too short')
		end
		local x = a | b << 8 | c << 16 | d << 24
		if x >= 0x80000000 then
			x = x - 0x100000000
		end
		return x, pos + 4
	end
	local res, little, maxalign = {}, true, 1
	local i, n = 1, #fmt
	while i <= n do
		local c, sz, pad
		i, c, sz, pad, maxalign = packstep(fmt, i, n, pos - 1, maxalign, 'unpack')
		if pad + sz > ld - pos + 1 then
			argerr(2, 'unpack', 'data string too short')
		end
		pos = pos + pad
		if c == 60 or c == 61 then -- < =
			little = true
		elseif c == 62 then -- >
			little = false
		elseif packsizes[c] then
			res[#res + 1] = getint(s, pos, sz, little, c >= 97)
		elseif c == 100 or c == 110 then -- d n
			res[#res + 1] = reinterp(getint(s, pos, 8, little, true))
		elseif c == 102 then -- f
			res[#res + 1] = reinterp(getint(s, pos, 4, little, false), 32)
		elseif c == 99 then -- c
			res[#res + 1] = string_sub(s, pos, pos + sz - 1)
		elseif c == 115 then -- s
			local len = getint(s, pos, sz, little, false)
			if len < 0 or len > ld - pos + 1 - sz then
				argerr(2, 'unpack', 'data string too short')
			end
			res[#res + 1] = string_sub(s, pos + sz, pos + sz + len - 1)
			pos = pos + len
		elseif c == 122 then -- z
			local e = string_find(s, '\0', pos, true)
			if not e then
				argerr(2, 'unpack', "unfinished string for format 'z'")
			end
			res[#res + 1] = string_sub(s, pos, e - 1)
			pos = e + 1
		end
		pos = pos + sz
	end
	res[#res + 1] = pos
	return table_unpack(res)
end

local _getmetatable <const> = function(object)
	object = debug_getmetatable(object)
	return (_type(object) == 'table' and _rawget(object, '__metatable')) or object
end
getmetatable = _getmetatable

-- Object id as 8 hex digits, what tostring shows in place of an address
local hexdigits <const> = '0123456789abcdef'
local hexid <const> = function(v)
	local id = _luwa.objid(v) & 0xffffffff
	local out = {}
	for i = 8, 1, -1 do
		out[i] = string_byte(hexdigits, (id & 15) + 1)
		id = id >> 4
	end
	return '0x' .. string_char(table_unpack(out, 1, 8))
end

local _tostring <const> = function(v)
	local ty = _type(v)
	if ty == 'string' then
		return v
	elseif ty == 'number' then
		return v .. ''
	elseif v == nil then
		return 'nil'
	elseif v == true then
		return 'true'
	elseif v == false then
		return 'false'
	else
		local mt = debug_getmetatable(v)
		local __tostring = mt and _rawget(mt, '__tostring')
		if __tostring then
			local s = __tostring(v)
			local sty = _type(s)
			if sty == 'string' then
				return s
			elseif sty == 'number' then
				return s .. ''
			else
				_error("'__tostring' must return a string")
			end
		else
			-- a string __name replaces the type name, like C
			local name = mt and _rawget(mt, '__name')
			return (_type(name) == 'string' and name or ty) .. ': ' .. hexid(v)
		end
	end
end
function tostring(v)
	if v == nil and argsof(1) == 0 then
		_error("bad argument #1 to 'tostring' (value expected)")
	end
	return _tostring(v)
end

local digits <const> = {}
for i=0,9 do
	digits[48+i] = i
end
for i=10,35 do
	digits[55+i] = i
	digits[87+i] = i
end
local string_unpack <const> = string.unpack
local tonum <const> = _luwa.tonum
-- whitespace that tonumber skips around a number
local spaces <const> = { [9] = true, [10] = true, [11] = true, [12] = true, [13] = true, [32] = true }
-- First & last non space position of s, and whether there's a sign there.
-- Returns i, j, neg, where s[i..j] is what's left after the sign
local numbounds <const> = function(s)
	local i, j = 1, #s
	while i <= j and spaces[string_byte(s, i)] do
		i = i + 1
	end
	while i <= j and spaces[string_byte(s, j)] do
		j = j - 1
	end
	local ch = i <= j and string_byte(s, i)
	local neg = ch == 45 -- '-'
	if neg or ch == 43 then -- '+'
		i = i + 1
	end
	return i, j, neg
end
function tonumber(num, base)
	if base == nil then
		if num == nil and argsof(1) == 0 then
			_error("bad argument #1 to 'tonumber' (value expected)")
		end
		if _type(num) == 'number' then
			return num
		elseif _type(num) ~= 'string' then
			return nil
		end
		return tonum(num)
	else
		base = _assert(tointeger(base), "bad argument #2 to 'tonumber' (number expected, got string)")
		_assert(_type(num) == 'string', "bad argument #1 to 'tonumber' (string expected, got number)")
		_assert(base > 1 and base < 37, "bad argument #2 to 'tonumber' (base out of range)")
		local i, j, neg = numbounds(num)
		if i > j then
			return nil
		end
		-- integers wrap on overflow, like Lua
		local ret = 0
		for k = i, j do
			local ch = digits[string_byte(num, k)]
			if not ch or ch >= base then
				return nil
			end
			ret = ret * base + ch
		end
		return neg and -ret or ret
	end
end
_tonumber = tonumber

function math.deg(x)
	return x * (180./0x1.921fb54442d18p1)
end
-- math.max & math.min are wasm, which leaves anything but numbers to argerror, which calls these.
-- argerror raises when there are no args
local mathmax <const> = function(...)
	local n = _select('#', ...)
	local x = ...
	for i = 2, n do
		local m = _select(i, ...)
		if m > x then
			x = m
		end
	end
	return x
end
local mathmin <const> = function(...)
	local n = _select('#', ...)
	local x = ...
	for i = 2, n do
		local m = _select(i, ...)
		if m < x then
			x = m
		end
	end
	return x
end
-- Integer part as a float rounded toward zero, then the fraction. An integer is its own integer part
function math.modf(x)
	if math_type(x) == 'integer' then
		return x, 0.0
	end
	if _type(x) == 'string' then
		x = _tonumber(x) or x
	end
	if not math_type(x) then
		_error("bad argument #1 to 'modf' (number expected, got " .. _type(x) .. ")")
	end
	local ip = x < 0 and -(-x // 1.0) or x // 1.0
	return ip, x == ip and 0.0 or x - ip
end
function math.rad(x)
	return x * (0x1.921fb54442d18p1/180.)
end
-- 2^n as a float, for n in -1022..1023
local pow2 <const> = function(n)
	return reinterp((n + 1023) << 52)
end
-- x = m * 2^e, with m in [0.5, 1) or 0. 0, inf & NaN are their own m with e 0
function math.frexp(x)
	x = checkflt(x, 1, 'frexp')
	if x == 0 or x ~= x or x == 1 / 0 or x == -1 / 0 then
		return x, 0
	end
	local bits = reinterp(x)
	local e = (bits >> 52) & 0x7ff
	local adj = 0
	if e == 0 then
		-- subnormal: scale it up to a normal float first
		bits = reinterp(x * 0x1p64)
		e = (bits >> 52) & 0x7ff
		adj = 64
	end
	-- set the exponent to 2^-1
	return reinterp((bits & ~(0x7ff << 52)) | (1022 << 52)), e - 1022 - adj
end
-- m * 2^e, rounded once like C's ldexp. Big steps first so the scale stays a normal float
function math.ldexp(m, e)
	m = checkflt(m, 1, 'ldexp')
	e = checkint(e, 2, 'ldexp')
	if e > 1023 then
		m = m * 0x1p1023
		e = e - 1023
		if e > 1023 then
			m = m * 0x1p1023
			e = e - 1023
			if e > 1023 then
				e = 1023
			end
		end
	elseif e < -1022 then
		-- 2^-1022 * 2^53 keeps m's low bits until the last step
		m = m * 0x1p-969
		e = e + 969
		if e < -1022 then
			m = m * 0x1p-969
			e = e + 969
			if e < -1022 then
				e = -1022
			end
		end
	end
	return m * pow2(e)
end
-- xoshiro256**, same as lua-5.5.1/lmathlib.c, so a given seed gives the same numbers
local rs0, rs1, rs2, rs3 = 0, 0, 0, 0
local nextrand <const> = function()
	local s0, s1 = rs0, rs1
	local s2, s3 = rs2 ~ s0, rs3 ~ s1
	local x = s1 * 5
	local res = ((x << 7) | (x >> 57)) * 9
	rs0 = s0 ~ s3
	rs1 = s1 ~ s2
	rs2 = s2 ~ (s1 << 17)
	rs3 = (s3 << 45) | (s3 >> 19)
	return res
end
local setseed <const> = function(n1, n2)
	rs0, rs1, rs2, rs3 = n1, 0xff, n2, 0
	-- throw away the first 16 to spread the seed around
	for i = 1, 16 do
		nextrand()
	end
	return n1, n2
end
-- C Lua's luaL_makeseed mixes time & an address into 32 bits, we ask the host
local makeseed <const> = function()
	return math_floor(_luwa.random() * 0x1p32)
end
setseed(makeseed(), 0)
-- Unsigned compare, same as math.ult
local ult <const> = function(m, n)
	if m >= 0 then
		return n < 0 or m < n
	else
		return n < 0 and m < n
	end
end
-- Random integer in [0, n], n unsigned. Masks down to the smallest 2^b-1 >= n, retries when over n
local project <const> = function(ran, n)
	local lim, sh = n, 1
	while lim & (lim + 1) ~= 0 do
		lim = lim | (lim >> sh)
		sh = sh * 2
	end
	ran = ran & lim
	while ult(n, ran) do
		ran = nextrand() & lim
	end
	return ran
end
-- Takes ... as it needs its exact arg count on every call, which argsof is too slow for
function math.random(...)
	local rv = nextrand()
	local argc = _select('#', ...)
	local low, up
	if argc == 0 then
		-- top 53 bits as a float in [0, 1)
		return (rv >> 11) * 0x1p-53
	elseif argc == 1 then
		low = 1
		up = checkint((...), 1, 'random', 1)
		if up == 0 then
			return rv
		end
	elseif argc == 2 then
		low, up = ...
		low = checkint(low, 1, 'random', 2)
		up = checkint(up, 2, 'random', 2)
	else
		_error("wrong number of arguments")
	end
	if low > up then
		_error("bad argument #1 to 'random' (interval is empty)")
	end
	return project(rv, up - low) + low
end
function math.randomseed(n1, n2)
	if n1 == nil and argsof(1) == 0 then
		-- mix in the current state in case the seed isn't that random
		return setseed(makeseed(), nextrand())
	end
	n1 = checkint(n1, 1, 'randomseed')
	-- luaL_optinteger, nil means 0
	n2 = n2 == nil and 0 or checkint(n2, 2, 'randomseed')
	return setseed(n1, n2)
end
function math.ult(m, n)
	m = tointeger(m)
	_assert(m, "bad argument #1 to 'ult'")
	n = tointeger(n)
	_assert(n, "bad argument #2 to 'ult'")
	return ult(m, n)
end

function string.len(s)
	if _type(s) == 'string' then
		return #s
	end
	return #checkstr(s, 1, 'len')
end
-- Fallback when a string won't convert: try y's metamethod
local smtfb <const> = function(meth, x, y)
	local yt = _type(y)
	if yt ~= 'string' then
		local mt = debug_getmetatable(y)
		if mt then
			local fn = _rawget(mt, meth)
			if fn then
				return fn(x, y)
			end
		end
	end
	return _error("attempt to " .. meth .. " a '" .. _type(x) .. "' with a '" .. yt .. "'")
end
function strmt.__add(x, y)
	local nx, ny = _tonumber(x), _tonumber(y)
	if nx ~= nil and ny ~= nil then
		return nx + ny
	else
		return smtfb('__add', x, y)
	end
end
function strmt.__sub(x, y)
	local nx, ny = _tonumber(x), _tonumber(y)
	if nx ~= nil and ny ~= nil then
		return nx - ny
	else
		return smtfb('__sub', x, y)
	end
end
function strmt.__mul(x, y)
	local nx, ny = _tonumber(x), _tonumber(y)
	if nx ~= nil and ny ~= nil then
		return nx * ny
	else
		return smtfb('__mul', x, y)
	end
end
function strmt.__mod(x, y)
	local nx, ny = _tonumber(x), _tonumber(y)
	if nx ~= nil and ny ~= nil then
		return nx % ny
	else
		return smtfb('__mod', x, y)
	end
end
function strmt.__pow(x, y)
	local nx, ny = _tonumber(x), _tonumber(y)
	if nx ~= nil and ny ~= nil then
		return nx ^ ny
	else
		return smtfb('__pow', x, y)
	end
end
function strmt.__div(x, y)
	local nx, ny = _tonumber(x), _tonumber(y)
	if nx ~= nil and ny ~= nil then
		return nx / ny
	else
		return smtfb('__div', x, y)
	end
end
function strmt.__idiv(x, y)
	local nx, ny = _tonumber(x), _tonumber(y)
	if nx ~= nil and ny ~= nil then
		return nx // ny
	else
		return smtfb('__idiv', x, y)
	end
end
function strmt:__unm()
	local nx = _tonumber(self)
	if nx ~= nil then
		return -nx
	else
		return _error("attempt to unm a 'string'")
	end
end

-- Position i of a string of length len, negative counts from the end
local posrelat <const> = function(i, len)
	if i >= 0 then
		return i
	elseif -i > len then
		return 0
	else
		return len + i + 1
	end
end

-- Largest byte array the wasm engine makes (V8's limit). Past it C Lua would run out of memory
local MAXSTR <const> = 0x3fffffe0

-- byte loops are wasm builtins (rt/stdstr.lua)
local strmap <const>, strrep <const> = _luwa.strmap, _luwa.strrep
function string.rep(s, n, sep)
	s = checkstr(s, 1, 'rep')
	n = checkint(n, 2, 'rep')
	sep = sep == nil and '' or checkstr(sep, 3, 'rep')
	if n <= 0 then
		return ''
	end
	local unit = #s + #sep
	if unit > 0x7fffffffffffffff // n then
		_error('resulting string too large')
	elseif unit * n - #sep > MAXSTR then
		_error('not enough memory')
	end
	return strrep(s, n, sep)
end
string_rep = string.rep
function string.upper(s)
	if _type(s) ~= 'string' then
		s = checkstr(s, 1, 'upper')
	end
	return strmap(s, 0)
end
string_upper = string.upper
function string.lower(s)
	if _type(s) ~= 'string' then
		s = checkstr(s, 1, 'lower')
	end
	return strmap(s, 1)
end
function string.reverse(s)
	if _type(s) ~= 'string' then
		s = checkstr(s, 1, 'reverse')
	end
	return strmap(s, 2)
end

-- Lua patterns. The matcher is in wasm (rt/stdstr.lua), a port of lstrlib.c's.
-- wmatch(s, p, si, pi, anchor, lastmatch) gives start, end (just past the match), capture count & the first
-- capture (the whole match when there are none), start 0 when there's no match, -code for an error.
-- The captures of the last match stay in wasm
local wmatch <const>, wcapture <const>, wcaptures <const>, wgsub <const>, wfind <const> = _luwa.match, _luwa.capture, _luwa.captures, _luwa.gsub, _luwa.find
local matcherrs <const> = {
	"malformed pattern (ends with '%')",
	"malformed pattern (missing ']')",
	"malformed pattern (missing arguments to '%b')",
	"missing '[' after '%f' in pattern",
	'invalid pattern capture',
	'too many captures',
	'pattern too complex',
	"invalid use of '%' in replacement string",
	'unfinished capture',
}
local matcherr <const> = function(code)
	code = -code
	if code >= 16 then
		_error('invalid capture index %' .. (code - 16))
	end
	_error(matcherrs[code])
end

-- capture i of the last match s..e-1
local getcapture <const> = function(i, s, e)
	local v = wcapture(i, s, e)
	if v == nil then
		_error('invalid capture index %' .. i)
	elseif v == false then
		_error('unfinished capture')
	end
	return v
end
local checkcaps <const> = function(c, ...)
	if c == false then
		_error('unfinished capture')
	end
	return c, ...
end
-- all the captures of the last match, which has level of them, or the whole match when there are none
local getcaptures <const> = function(level, s, e, whole)
	if level == 0 then
		if whole then
			return wcapture(1, s, e)
		end
		return
	end
	return checkcaps(wcaptures())
end

local findplain <const> = _luwa.findplain
local smatch <const>, sfind <const>, gmstep <const> = _luwa.smatch, _luwa.sfind, _luwa.gmstep
local tconcat <const> = _luwa.concat
-- Where p first matches s from init: start, end (just past the match) & capture count, or nil.
-- A plain find has no captures
local strfind <const> = function(s, p, init, plain, find)
	local name = find and 'find' or 'match'
	s = checkstr(s, 1, name, 2)
	p = checkstr(p, 2, name, 2)
	local slen = #s
	if init == nil then
		init = 1
	else
		init = posrelat(checkint(init, 3, name, 3), slen)
	end
	if init < 1 then
		init = 1
	elseif init > slen + 1 then
		return nil
	end
	local s1, e, level = wfind(s, p, init, not find and -1 or plain and 1 or 0)
	if s1 <= 0 then
		if s1 < 0 then
			matcherr(s1)
		end
		return nil
	end
	return s1, e, level
end
-- string.find's long way, for what sfind doesn't do
local findslow <const> = function(s, p, init, plain)
	local s1, e, level = strfind(s, p, init, plain, true)
	if not s1 then
		return nil
	elseif level == 0 then
		return s1, e - 1
	end
	return s1, e - 1, checkcaps(wcaptures())
end
-- sfind, smatch & gmstep end with the capture count when there are 2 or more (1 or more for sfind),
-- nil when there are fewer, & false when it takes the long way. They give the first 1 or 2 captures,
-- none of them unfinished, & the rest are taken with wcapture, or past 4 with _luwa.captures.
-- That's in functions of their own, so string.find, string.match & gmatch's iterator stay small enough
-- for the JIT to inline them

-- string.find's result for what sfind gave when it isn't 0 or 1 captures: a match with lv captures
-- (2 or more), a the first, or with lv false the long way, where s1 & e are init & plain
local findmore <const> = function(s, p, s1, e, a, lv)
	if lv == false then
		return findslow(s, p, s1, e)
	elseif lv == 2 then
		local b = wcapture(2, 0, 0)
		return s1, e, a, b
	elseif lv == 3 then
		local b, c = wcapture(2, 0, 0), wcapture(3, 0, 0)
		return s1, e, a, b, c
	elseif lv == 4 then
		local b, c, d = wcapture(2, 0, 0), wcapture(3, 0, 0), wcapture(4, 0, 0)
		return s1, e, a, b, c, d
	end
	return s1, e, wcaptures()
end
-- The captures of a match with lv of them (3 or more), a & b the first 2.
-- lv false is the long way for a match with an unfinished capture, which raises the error
local morecaps <const> = function(a, b, lv)
	if lv == 3 then
		local c = wcapture(3, 0, 0)
		return a, b, c
	elseif lv == 4 then
		local c, d = wcapture(3, 0, 0), wcapture(4, 0, 0)
		return a, b, c, d
	end
	return checkcaps(wcaptures())
end
function string.find(s, p, init, plain)
	local s1, e, a, lv = sfind(s, p, init, plain)
	if lv == nil then
		if s1 then
			return s1, e
		end
		return nil
	elseif lv == 1 then
		return s1, e, a
	end
	return findmore(s, p, s1, e, a, lv)
end
string_find = string.find
-- string.match's long way, for what smatch doesn't do.
-- Takes 1 or 2 captures into locals: a vararg function called directly costs more than this
local matchslow <const> = function(s, p, init)
	local s1, e, level = strfind(s, p, init, false, false)
	if not s1 then
		return nil
	elseif level == 0 then
		return (getcapture(1, s1, e))
	elseif level <= 2 then
		local a, b = wcaptures()
		if a == false then
			_error('unfinished capture')
		end
		if level == 1 then
			return a
		end
		return a, b
	end
	return checkcaps(wcaptures())
end
function string.match(s, p, init)
	local a, b, lv = smatch(s, p, init)
	if lv == nil then
		return a
	elseif lv == 2 then
		return a, b
	elseif lv then
		return morecaps(a, b, lv)
	end
	return matchslow(s, p, init)
end
function string.gmatch(s, p, init)
	s = s .. ''
	p = p .. ''
	local pos = 1
	if init ~= nil then
		pos = posrelat(checkint(init, 3, 'gmatch', 3), #s)
		if pos < 1 then
			pos = 1
		end
	end
	local lastmatch = 0
	-- pos is read first so it's upvalue 1, as the tests of C closures' upvalues want one there
	return function()
		local at = pos
		local e, a, b, lv = gmstep(s, p, at, lastmatch)
		if e then
			pos = e
			lastmatch = e
			if lv == nil then
				return a
			elseif lv == 2 then
				return a, b
			end
			return morecaps(a, b, lv)
		elseif a then
			matcherr(a)
		end
	end
end
string_gmatch = string.gmatch
-- repl's parts for gsub: strings to copy & capture numbers, 0 for the whole match.
-- false when repl has a bad %, which is an error only once something matches
local replparts <const> = function(repl)
	local parts, n, i, rl = {}, 0, 1, #repl
	while i <= rl do
		local c = string_byte(repl, i)
		n = n + 1
		if c == 37 then
			i = i + 1
			local d = string_byte(repl, i)
			if d == 37 then
				parts[n] = '%'
			elseif d and d >= 48 and d <= 57 then
				parts[n] = d - 48
			else
				return false
			end
		else
			-- copy up to the next %
			local j = i
			while j < rl and string_byte(repl, j + 1) ~= 37 do
				j = j + 1
			end
			parts[n] = string_sub(repl, i, j)
			i = j
		end
		i = i + 1
	end
	return parts, n
end
-- string.gsub's long way, for what wgsub doesn't do. tried is what wgsub gave on these args,
-- nil when it wasn't called. repl isn't a function, gsubfn does those
local gsubslow <const> = function(s, p, repl, maxn, tried)
	if _type(s) ~= 'string' then
		s = s .. ''
	end
	if _type(p) ~= 'string' then
		p = p .. ''
	end
	if maxn ~= nil then
		maxn = checkint(maxn, 4, 'gsub', 4)
	end
	local rty = _type(repl)
	if rty == 'number' then
		repl = repl .. ''
		rty = 'string'
	end
	if rty ~= 'string' and rty ~= 'table' then
		_error("bad argument #3 to 'gsub' (string/function/table expected, got " .. rty .. ")")
	end
	-- done in wasm, unless it gives false
	local r = tried
	if r == nil then
		local n
		r, n = wgsub(s, p, repl, maxn)
		if n then
			return r, n
		end
	end
	if r then
		matcherr(r)
	end
	local istbl = rty == 'table'
	maxn = maxn or #s + 1
	local pstart, anchor = 1, 0
	if string_byte(p, 1) == 94 then
		pstart, anchor = 2, 1
	end
	-- a string repl with a % is split into parts once
	local rparts, rn
	if not istbl and findplain(repl, '%', 1) ~= 0 then
		rparts, rn = replparts(repl)
	end
	-- the result's pieces, made at the first change
	local out, on = nil, 0
	local from, copyfrom, n, lastmatch = 1, 1, 0, 0
	while n < maxn do
		-- a is the first capture, or the whole match when there are none, false when a capture is unfinished
		local s1, e, level, a = wmatch(s, p, from, pstart, anchor, lastmatch)
		if s1 <= 0 then
			if s1 < 0 then
				matcherr(s1)
			end
			break
		end
		n = n + 1
		if not istbl then
			if not out then
				out = {}
			end
			if copyfrom < s1 then
				on = on + 1
				out[on] = string_sub(s, copyfrom, s1 - 1)
			end
			copyfrom = e
			if rparts == nil then
				on = on + 1
				out[on] = repl
			elseif rparts == false then
				_error("invalid use of '%' in replacement string")
			else
				for k = 1, rn do
					local v = rparts[k]
					if _type(v) == 'number' then
						if v == 0 then
							v = string_sub(s, s1, e - 1)
						else
							v = getcapture(v, s1, e)
							if _type(v) == 'number' then
								v = v .. ''
							end
						end
					end
					on = on + 1
					out[on] = v
				end
			end
		else
			if a == false then
				a = getcapture(1, s1, e)
			end
			local v = repl[a]
			-- a false or nil v keeps the match, which stays in the text copied from copyfrom
			if v then
				if _type(v) ~= 'string' then
					local vty = _type(v)
					if vty == 'number' then
						v = v .. ''
					else
						_error('invalid replacement value (a ' .. vty .. ')')
					end
				end
				if not out then
					out = {}
				end
				if copyfrom < s1 then
					on = on + 1
					out[on] = string_sub(s, copyfrom, s1 - 1)
				end
				on = on + 1
				out[on] = v
				copyfrom = e
			end
		end
		from = e
		lastmatch = e
		if anchor == 1 then
			break
		end
	end
	if not out then
		return s, n
	end
	on = on + 1
	out[on] = string_sub(s, copyfrom)
	local r = tconcat(out, '', 1, on)
	if not r then
		_error('not enough memory')
	end
	return r, n
end
-- string.gsub with a function repl. The result is built in wasm by gsput, in buf with used bytes taken.
-- buf starts as '', which gsput never writes to as it has no room
local gsput <const> = _luwa.gsput
local gsubfn <const> = function(s, p, repl, maxn)
	if _type(s) ~= 'string' then
		s = s .. ''
	end
	if _type(p) ~= 'string' then
		p = p .. ''
	end
	if maxn == nil then
		maxn = #s + 1
	else
		maxn = checkint(maxn, 4, 'gsub', 4)
	end
	local pstart, anchor = 1, 0
	if string_byte(p, 1) == 94 then
		pstart, anchor = 2, 1
	end
	local buf, used, changed = '', 0, false
	local from, copyfrom, n, lastmatch = 1, 1, 0, 0
	while n < maxn do
		-- a is the first capture, or the whole match when there are none, false when a capture is unfinished
		local s1, e, level, a = wmatch(s, p, from, pstart, anchor, lastmatch)
		if s1 <= 0 then
			if s1 < 0 then
				matcherr(s1)
			end
			break
		end
		n = n + 1
		-- up to 4 captures without getcaptures, which is vararg
		local v
		if a == false then
			_error('unfinished capture')
		elseif level <= 1 then
			v = repl(a)
		elseif level == 2 then
			local b = wcapture(2, s1, e)
			v = repl(a, b)
		elseif level == 3 then
			local b, c = wcapture(2, s1, e), wcapture(3, s1, e)
			v = repl(a, b, c)
		elseif level == 4 then
			local b, c, d = wcapture(2, s1, e), wcapture(3, s1, e), wcapture(4, s1, e)
			v = repl(a, b, c, d)
		else
			v = repl(getcaptures(level, s1, e, true))
		end
		-- a false or nil v keeps the match, which stays in the text copied from copyfrom
		if v then
			local nb, nu = gsput(buf, used, s, copyfrom, s1, v)
			if nb == nil then
				local vty = _type(v)
				if vty ~= 'number' then
					_error('invalid replacement value (a ' .. vty .. ')')
				end
				nb, nu = gsput(buf, used, s, copyfrom, s1, v .. '')
			end
			if not nb then
				_error('not enough memory')
			end
			buf, used, copyfrom, changed = nb, nu, e, true
		end
		from = e
		lastmatch = e
		if anchor == 1 then
			break
		end
	end
	if not changed then
		return s, n
	end
	local r = gsput(buf, used, s, copyfrom, #s + 1)
	if not r then
		_error('not enough memory')
	end
	return r, n
end
-- wgsub gives r & n, else nil when the args don't suit it, false or an error code.
-- It takes a string or table repl
function string.gsub(s, p, repl, maxn)
	if _type(repl) == 'function' then
		return gsubfn(s, p, repl, maxn)
	end
	local r, n = wgsub(s, p, repl, maxn)
	if n then
		return r, n
	end
	return gsubslow(s, p, repl, maxn, r)
end
string_gsub = string.gsub

-- %q of a string: escapes ", \, newline & control chars, like lstrlib.c
local quotestr <const> = function(s)
	local out = { '"' }
	local i, n = 1, #s
	while i <= n do
		-- copy plain bytes in runs
		local j = i
		while j <= n do
			local c = string_byte(s, j)
			if c == 34 or c == 92 or c < 32 or c == 127 then
				break
			end
			j = j + 1
		end
		if j > i then
			out[#out + 1] = string_sub(s, i, j - 1)
		end
		if j > n then
			break
		end
		local c = string_byte(s, j)
		if c == 34 or c == 92 or c == 10 then
			out[#out + 1] = '\\' .. string_char(c)
		else
			local nx = string_byte(s, j + 1)
			if nx and nx >= 48 and nx <= 57 then
				local d = c .. ''
				out[#out + 1] = '\\' .. string_rep('0', 3 - #d) .. d
			else
				out[#out + 1] = '\\' .. c
			end
		end
		i = j + 1
	end
	out[#out + 1] = '"'
	return table_concat(out)
end

-- Number formats for string.format. wasm gives exact rounded digits (rt/stdstr.lua), these lay them out like C
local fltdigits <const>, fmtint <const> = _luwa.fltdigits, _luwa.fmtint

-- a >= 0 with p digits after the point
local fmtfixed <const> = function(a, p)
	local d = fltdigits(a, p)
	if p == 0 then
		return d
	end
	if #d <= p then
		d = string_rep('0', p + 1 - #d) .. d
	end
	local n = #d - p
	return string_sub(d, 1, n) .. '.' .. string_sub(d, n + 1)
end

-- a >= 0 rounded to n significant digits: the digits & the exponent of the first
local sigdigits <const> = function(a, n)
	if a == 0 then
		return string_rep('0', n), 0
	end
	-- guess the exponent from the binary one, then fix k until there are n digits.
	-- A 0 means k is far too small, which the guess can be for subnormals
	local k = n - 1 - (((reinterp(a) >> 52) - 1023) * 78913) // 262144
	local d = fltdigits(a, k)
	while #d ~= n or d == '0' do
		k = k + (d == '0' and 20 or n - #d)
		d = fltdigits(a, k)
	end
	return d, n - 1 - k
end

local expstr <const> = function(x)
	if x < 0 then
		return x > -10 and '-0' .. -x or x .. ''
	end
	return x < 10 and '+0' .. x or '+' .. x
end

-- a >= 0 as d.ddde+xx with p digits after the point
local fmtexp <const> = function(a, p, alt)
	local r, x = sigdigits(a, p + 1)
	local dot = (p > 0 or alt) and '.' or ''
	return string_sub(r, 1, 1) .. dot .. string_sub(r, 2) .. 'e' .. expstr(x)
end

-- a >= 0 the way %g does: p significant digits, %e's form when the exponent is under -4 or p or more
local fmtgen <const> = function(a, p, alt)
	if p == 0 then
		p = 1
	end
	local r, x = sigdigits(a, p)
	local ip, frac, tail
	if p > x and x >= -4 then
		if x >= 0 then
			ip, frac = string_sub(r, 1, x + 1), string_sub(r, x + 2)
		else
			ip, frac = '0', string_rep('0', -x - 1) .. r
		end
		tail = ''
	else
		ip, frac, tail = string_sub(r, 1, 1), string_sub(r, 2), 'e' .. expstr(x)
	end
	if not alt then
		local z = #frac
		while z > 0 and string_byte(frac, z) == 48 do
			z = z - 1
		end
		frac = string_sub(frac, 1, z)
	end
	if frac ~= '' or alt then
		return ip .. '.' .. frac .. tail
	end
	return ip .. tail
end

-- a >= 0 as 0x1.hhhp+e like glibc's %a, p hex digits after the point (nil for as many as needed)
local fmthex <const> = function(a, p, alt)
	local bits = reinterp(a)
	local e, frac, lead = bits >> 52, bits & 0xfffffffffffff, 1
	if a == 0 then
		e, lead = 0, 0
	elseif e == 0 then
		e, lead = -1022, 0
	else
		e = e - 1023
	end
	local h
	if p and p < 13 then
		-- round to p hex digits, half to even
		local sh = (13 - p) * 4
		local v = (lead << 52) | frac
		local q, rest, half = v >> sh, v & ((1 << sh) - 1), 1 << (sh - 1)
		if rest > half or (rest == half and q & 1 == 1) then
			q = q + 1
		end
		lead = q >> (p * 4)
		h = p > 0 and fmtint(q & ((1 << (p * 4)) - 1), 16, 0) or ''
		h = string_rep('0', p - #h) .. h
	else
		h = fmtint(frac, 16, 0)
		h = string_rep('0', 13 - #h) .. h
		local z = 13
		while z > 0 and string_byte(h, z) == 48 do
			z = z - 1
		end
		h = string_sub(h, 1, z)
		if p then
			h = h .. string_rep('0', p - #h)
		end
	end
	if h ~= '' or alt then
		h = '.' .. h
	end
	return '0x' .. lead .. h .. 'p' .. (e < 0 and e or '+' .. e)
end

-- Spec flags as bits: - + space # 0
local FMINUS <const> = 1
local FPLUS <const> = 2
local FSPACE <const> = 4
local FALT <const> = 8
local FZERO <const> = 16
local flagbits <const> = { [45] = FMINUS, [43] = FPLUS, [32] = FSPACE, [35] = FALT, [48] = FZERO }

-- Pads v with spaces to width w, on the right with the - flag
local padw <const> = function(fl, w, v)
	if #v >= w then
		return v
	elseif fl & FMINUS ~= 0 then
		return v .. string_rep(' ', w - #v)
	end
	return string_rep(' ', w - #v) .. v
end
-- Sign, prefix (like 0x) & body laid out to width w, as C does.
-- zeros says the 0 flag may pad with zeros, false for inf, nan & ints with a precision
local padnum <const> = function(fl, w, sign, prefix, body, zeros)
	local n = #sign + #prefix + #body
	if n >= w then
		return sign .. prefix .. body
	elseif fl & FMINUS ~= 0 then
		return sign .. prefix .. body .. string_rep(' ', w - n)
	elseif zeros and fl & FZERO ~= 0 then
		return sign .. prefix .. string_rep('0', w - n) .. body
	end
	return string_rep(' ', w - n) .. sign .. prefix .. body
end
local possign <const> = function(fl)
	if fl & FPLUS ~= 0 then
		return '+'
	elseif fl & FSPACE ~= 0 then
		return ' '
	end
	return ''
end

-- %d %i %u %o %x %X of integer v
local fmtintspec <const> = function(conv, v, fl, w, p)
	local sign, prefix, body = '', '', nil
	if conv == 100 or conv == 105 then
		if v < 0 then
			sign = '-'
			-- -mininteger is mininteger, which reads right as unsigned
			v = -v
		else
			sign = possign(fl)
		end
		body = fmtint(v, 10, 0)
	else
		body = fmtint(v, conv == 117 and 10 or conv == 111 and 8 or 16, conv == 88 and 1 or 0)
	end
	if p then
		if p == 0 and v == 0 then
			body = ''
		elseif #body < p then
			body = string_rep('0', p - #body) .. body
		end
	end
	if fl & FALT ~= 0 then
		if conv == 111 then
			if string_byte(body, 1) ~= 48 then
				body = '0' .. body
			end
		elseif v ~= 0 then
			prefix = conv == 88 and '0X' or '0x'
		end
	end
	return padnum(fl, w, sign, prefix, body, not p)
end

-- %a %A %e %E %f %g %G of float v
local fmtfltspec <const> = function(conv, v, fl, w, p)
	local upper = conv == 65 or conv == 69 or conv == 71
	local sign = reinterp(v) < 0 and '-' or possign(fl)
	local a = v < 0 and -v or v
	local alt = fl & FALT ~= 0
	local body
	if a ~= a then
		body = 'nan'
	elseif a == 1/0 then
		body = 'inf'
	else
		local prefix = ''
		if conv == 102 then
			body = fmtfixed(a, p or 6)
			if alt and p == 0 then
				body = body .. '.'
			end
		elseif conv == 101 or conv == 69 then
			body = fmtexp(a, p or 6, alt)
		elseif conv == 103 or conv == 71 then
			body = fmtgen(a, p or 6, alt)
		else
			prefix = '0x'
			body = string_sub(fmthex(a, p, alt), 3)
		end
		if upper then
			prefix, body = string_upper(prefix), string_upper(body)
		end
		return padnum(fl, w, sign, prefix, body, true)
	end
	if upper then
		body = string_upper(body)
	end
	return padnum(fl, w, sign, '', body, false)
end

-- Like lstrlib's checkformat, for the spec fmt[j..k], j at the % & k at the conversion byte:
-- only flags in allowed (flag bits), a width of up to 2 digits & when prec is set, a precision of up to 2.
-- Gives the flags, width & precision (nil for none)
local checkformat <const> = function(fmt, j, k, allowed, prec)
	local i, fl = j + 1, 0
	local c = string_byte(fmt, i)
	while i < k do
		local b = flagbits[c]
		if not b or b & allowed == 0 then
			break
		end
		fl = fl | b
		i = i + 1
		c = string_byte(fmt, i)
	end
	local w, p = 0, nil
	-- a width can't start with 0
	if c ~= 48 then
		for _ = 1, 2 do
			if c >= 48 and c <= 57 then
				w = w * 10 + c - 48
				i = i + 1
				c = string_byte(fmt, i)
			end
		end
		if prec and c == 46 then
			p = 0
			i = i + 1
			c = string_byte(fmt, i)
			for _ = 1, 2 do
				if c >= 48 and c <= 57 then
					p = p * 10 + c - 48
					i = i + 1
					c = string_byte(fmt, i)
				end
			end
		end
	end
	if i ~= k then
		_error("invalid conversion specification: '" .. string_sub(fmt, j, k) .. "'")
	end
	return fl, w, p
end

local FL_C <const> = FMINUS
local FL_I <const> = FMINUS | FPLUS | FZERO | FSPACE
local FL_U <const> = FMINUS | FZERO
local FL_X <const> = FMINUS | FALT | FZERO
local FL_F <const> = FMINUS | FPLUS | FALT | FZERO | FSPACE

local host <const> = _luwa.host
local wfmt <const> = _luwa.fmt
function string.format(...)
	-- the usual formats in wasm, the rest here
	local r = wfmt(...)
	if r then
		return r
	end
	local argc = _select('#', ...)
	local fmt = ...
	fmt = checkstr(fmt, 1, 'format', argc)
	local out, on = {}, 0
	local argi = 1
	local i, n = 1, #fmt
	while i <= n do
		local j = i
		while j <= n and string_byte(fmt, j) ~= 37 do
			j = j + 1
		end
		if j > i then
			on = on + 1
			out[on] = string_sub(fmt, i, j - 1)
		end
		if j > n then
			break
		end
		local k = j + 1
		if string_byte(fmt, k) == 37 then
			on = on + 1
			out[on] = '%'
			i = k + 1
		else
			argi = argi + 1
			if argi > argc then
				_error("bad argument #" .. argi .. " to 'format' (no value)")
			end
			-- flags, width & precision, then the conversion byte
			local conv = string_byte(fmt, k)
			while conv == 45 or conv == 43 or conv == 35 or conv == 32 or conv == 46 or (conv and conv >= 48 and conv <= 57) do
				k = k + 1
				conv = string_byte(fmt, k)
			end
			if k - j >= 22 then
				_error("invalid format (too long)")
			end
			local plain = k == j + 1
			local arg = _select(argi, ...)
			if conv == 100 and plain then
				on = on + 1
				out[on] = checkint(arg, argi, 'format', argc) .. ''
			elseif conv == 115 and plain then
				on = on + 1
				out[on] = _tostring(arg)
			elseif conv == 99 then -- c, as a raw byte
				local fl, w = checkformat(fmt, j, k, FL_C, false)
				local v = checkint(arg, argi, 'format', argc)
				on = on + 1
				out[on] = padw(fl, w, string_char(v & 255))
			elseif conv == 100 or conv == 105 or conv == 117 or conv == 111 or conv == 120 or conv == 88 then
				local v = checkint(arg, argi, 'format', argc)
				local fl, w, p = checkformat(fmt, j, k, (conv == 100 or conv == 105) and FL_I or conv == 117 and FL_U or FL_X, true)
				on = on + 1
				out[on] = fmtintspec(conv, v, fl, w, p)
			elseif conv == 97 or conv == 65 or conv == 101 or conv == 69 or conv == 102 or conv == 103 or conv == 71 then
				-- C checks %a's spec before its argument, the others after
				local fl, w, p
				local hexa = conv == 97 or conv == 65
				if hexa then
					fl, w, p = checkformat(fmt, j, k, FL_F, true)
				end
				local v = _tonumber(arg)
				if _type(v) ~= 'number' then
					_error("bad argument #" .. argi .. " to 'format' (number expected, got " .. argtype(arg, argi, argc) .. ")")
				end
				if not hexa then
					fl, w, p = checkformat(fmt, j, k, FL_F, true)
				end
				-- * 1.0 keeps -0.0
				on = on + 1
				out[on] = fmtfltspec(conv, v * 1.0, fl, w, p)
			elseif conv == 112 then -- p
				local fl, w = checkformat(fmt, j, k, FL_C, false)
				local ty = _type(arg)
				if ty == 'table' or ty == 'function' or ty == 'thread' or ty == 'string' or ty == 'userdata' then
					on = on + 1
					out[on] = padw(fl, w, hexid(arg))
				else
					on = on + 1
					out[on] = padw(fl, w, '(null)')
				end
			elseif conv == 113 then -- q
				if not plain then
					_error("specifier '%q' cannot have modifiers")
				end
				local ty = math_type(arg)
				if _type(arg) == 'string' then
					on = on + 1
					out[on] = quotestr(arg)
				elseif ty == 'integer' then
					on = on + 1
					out[on] = arg == minint and '0x8000000000000000' or arg .. ''
				elseif ty == 'float' then
					if arg ~= arg then
						on = on + 1
						out[on] = '(0/0)'
					elseif arg == 1/0 then
						on = on + 1
						out[on] = '1e9999'
					elseif arg == -1/0 then
						on = on + 1
						out[on] = '-1e9999'
					else
						on = on + 1
						out[on] = (reinterp(arg) < 0 and '-' or '') .. fmthex(arg < 0 and -arg or arg)
					end
				elseif arg == nil or arg == true or arg == false then
					on = on + 1
					out[on] = _tostring(arg)
				else
					_error("bad argument #" .. argi .. " to 'format' (value has no literal form)")
				end
			elseif conv == 115 then -- s
				local v = _tostring(arg)
				if string_find(v, '\0', 1, true) then
					_error("bad argument #" .. argi .. " to 'format' (string contains zeros)")
				end
				local fl, w, p = checkformat(fmt, j, k, FL_C, true)
				-- precision cuts
				if p then
					v = string_sub(v, 1, p)
				end
				on = on + 1
				out[on] = padw(fl, w, v)
			else
				_error("invalid conversion '" .. string_sub(fmt, j, k) .. "' to 'format'")
			end
			i = k + 1
		end
	end
	if on == 0 then
		return ''
	end
	local r = tconcat(out, '', 1, on)
	if not r then
		_error('not enough memory')
	end
	return r
end

-- utf8, like lutf8lib.c. Strict unless lax: no surrogates or values past 10FFFF.
-- Lax allows up to 7FFFFFFF in up to 6 bytes
local utf8limits <const> = { 0x80, 0x800, 0x10000, 0x200000, 0x4000000 }
local iscont <const> = function(c)
	return c and c & 0xc0 == 0x80
end
-- Gives codepoint & index after it, or nil
local utf8dec <const> = function(s, i, strict)
	local c = string_byte(s, i)
	local res
	if c < 0x80 then
		res = c
	else
		local count = 0
		res = 0
		while c & 0x40 ~= 0 do
			count = count + 1
			local cc = string_byte(s, i + count)
			if not iscont(cc) then
				return nil
			end
			res = res << 6 | (cc & 0x3f)
			c = c << 1
		end
		if count == 0 or count > 5 then -- a lone continuation byte, or too long
			return nil
		end
		res = res | ((c & 0x7f) << (count * 5))
		if res > 0x7fffffff or res < utf8limits[count] then
			return nil
		end
		i = i + count
	end
	if strict and (res > 0x10ffff or (res >= 0xd800 and res <= 0xdfff)) then
		return nil
	end
	return res, i + 1
end
local utf8int <const> = function(x, n, fname)
	local v = tointeger(x)
	if v == nil then
		_error("bad argument #" .. n .. " to '" .. fname .. "' (number expected, got " .. _type(x) .. ")")
	end
	return v
end
function utf8.len(s, i, j, lax)
	local len = #s
	i = posrelat(utf8int(i or 1, 2, 'len'), len)
	j = posrelat(utf8int(j or -1, 3, 'len'), len)
	if i < 1 or i - 1 > len then
		_error("bad argument #2 to 'len' (initial position out of bounds)")
	end
	if j > len then
		_error("bad argument #3 to 'len' (final position out of bounds)")
	end
	local n = 0
	while i <= j do
		local cp, ni = utf8dec(s, i, not lax)
		if not cp then
			return nil, i
		end
		i = ni
		n = n + 1
	end
	return n
end
local utf8enc <const> = function(x)
	if x < 0x80 then
		return string_char(x)
	end
	-- bytes come out last first, so flip them after
	local b, mfb = {}, 0x3f
	repeat
		b[#b + 1] = 0x80 | (x & 0x3f)
		x = x >> 6
		mfb = mfb >> 1
	until x <= mfb
	b[#b + 1] = (~mfb << 1 | x) & 0xff
	local n = #b
	for k = 1, n // 2 do
		b[k], b[n + 1 - k] = b[n + 1 - k], b[k]
	end
	return string_char(table_unpack(b))
end
function utf8.char(...)
	local out = {}
	for k = 1, _select('#', ...) do
		local c = utf8int(_select(k, ...), k, 'char')
		if c < 0 or c > 0x7fffffff then
			_error("bad argument #" .. k .. " to 'char' (value out of range)")
		end
		out[k] = utf8enc(c)
	end
	return table_concat(out)
end
function utf8.codepoint(s, i, j, lax)
	local len = #s
	i = posrelat(utf8int(i or 1, 2, 'codepoint'), len)
	j = posrelat(utf8int(j or i, 3, 'codepoint'), len)
	if i < 1 then
		_error("bad argument #2 to 'codepoint' (out of bounds)")
	end
	if j > len then
		_error("bad argument #3 to 'codepoint' (out of bounds)")
	end
	local out = {}
	while i <= j do
		local cp, ni = utf8dec(s, i, not lax)
		if not cp then
			_error('invalid UTF-8 code')
		end
		out[#out + 1] = cp
		i = ni
	end
	return table_unpack(out)
end
function utf8.offset(s, n, i)
	local len = #s
	n = utf8int(n, 2, 'offset')
	i = posrelat(utf8int(i or (n >= 0 and 1 or len + 1), 3, 'offset'), len)
	-- i is 0 based from here, like lutf8lib.c
	if i < 1 or i - 1 > len then
		_error("bad argument #3 to 'offset' (position out of bounds)")
	end
	i = i - 1
	if n == 0 then
		while i > 0 and iscont(string_byte(s, i + 1)) do
			i = i - 1
		end
	else
		if iscont(string_byte(s, i + 1)) then
			_error('initial position is a continuation byte')
		end
		if n < 0 then
			while n < 0 and i > 0 do
				repeat
					i = i - 1
				until i <= 0 or not iscont(string_byte(s, i + 1))
				n = n + 1
			end
		else
			n = n - 1
			while n > 0 and i < len do
				repeat
					i = i + 1
				until not iscont(string_byte(s, i + 1))
				n = n - 1
			end
		end
	end
	if n ~= 0 then
		return nil
	end
	local start = i + 1
	local c = string_byte(s, i + 1)
	if c and c & 0x80 ~= 0 then
		if iscont(c) then
			_error('initial position is a continuation byte')
		end
		while iscont(string_byte(s, i + 2)) do
			i = i + 1
		end
	end
	return start, i + 1
end
local function utf8iter(strict)
	return function(s, n)
		local len = #s
		n = tointeger(n) or 0
		-- n is the 1 based start of the last char, so n is the 0 based index after its first byte
		if n < 0 then
			return nil
		end
		if n < len then
			while iscont(string_byte(s, n + 1)) do
				n = n + 1
			end
		end
		if n >= len then
			return nil
		end
		local cp, ni = utf8dec(s, n + 1, strict)
		if not cp or iscont(string_byte(s, ni)) then
			_error('invalid UTF-8 code')
		end
		return n + 1, cp
	end
end
local utf8strict <const>, utf8lax <const> = utf8iter(true), utf8iter(false)
function utf8.codes(s, lax)
	if iscont(string_byte(s, 1)) then
		_error("bad argument #1 to 'codes' (invalid UTF-8 code)")
	end
	return lax and utf8lax or utf8strict, s, 0
end

-- concat halves, so long lists don't copy the same bytes over & over.
-- For tables with a metatable, so __index & __len are used
local function concatrange(t, sep, i, j)
	if i == j then
		local v = t[i]
		local ty = _type(v)
		if ty == 'number' then
			return v .. ''
		elseif ty ~= 'string' then
			_error("invalid value (" .. ty .. ") at index " .. i .. " in table for 'concat'")
		end
		return v
	end
	local m = i + (j - i) // 2
	return concatrange(t, sep, i, m) .. sep .. concatrange(t, sep, m + 1, j)
end
-- Like ltablib.c's checktab: t is a table, or has a metatable with __index when r, __newindex when w,
-- & __len when l (a string has a length without it)
local checktab <const> = function(t, n, fname, argc, r, w, l)
	local ty = _type(t)
	if ty == 'table' then
		return
	end
	local mt = debug_getmetatable(t)
	if _type(mt) ~= 'table' or (r and _rawget(mt, '__index') == nil) or (w and _rawget(mt, '__newindex') == nil)
		or (l and ty ~= 'string' and _rawget(mt, '__len') == nil) then
		argerr(n, fname, 'table expected, got ' .. argtype(t, n, argc or argsof(2)))
	end
end
-- #t as an integer, like luaL_len
local lenint <const> = function(t)
	local n = #t
	if math_type(n) == 'integer' then
		return n
	end
	n = tointeger(n)
	if not n then
		_error('object length is not an integer')
	end
	return n
end
function table.concat(t, sep, i, j)
	checktab(t, 1, 'concat', nil, true, false, true)
	local len = lenint(t)
	sep = sep == nil and '' or checkstr(sep, 2, 'concat')
	i = i == nil and 1 or checkint(i, 3, 'concat')
	if j == nil then
		j = len
	else
		j = checkint(j, 4, 'concat')
	end
	if i > j then
		return ''
	end
	if _type(t) ~= 'table' or debug_getmetatable(t) then
		return concatrange(t, sep, i, j)
	end
	local r, bad = tconcat(t, sep, i, j)
	if r then
		return r
	elseif not bad then
		_error('not enough memory')
	end
	_error("invalid value (" .. _type(_rawget(t, bad)) .. ") at index " .. bad .. " in table for 'concat'")
end
table_concat = table.concat

utf8.charpattern = "[\0-\x7F\xC2-\xFD][\x80-\xBF]*"

function table.pack(...)
	return { n = _select('#', ...), ... }
end
local tblnew <const> = _luwa.tblnew
function table.create(narr, nrec)
	nrec = nrec or 0
	_assert(math_type(narr) == 'integer', "bad argument #1 to 'create' (number has no integer representation)")
	_assert(math_type(nrec) == 'integer', "bad argument #2 to 'create' (number has no integer representation)")
	_assert(narr >= 0 and narr <= 0x7fffffff, "bad argument #1 to 'create' (out of range)")
	_assert(nrec >= 0 and nrec <= 0x7fffffff, "bad argument #2 to 'create' (out of range)")
	_assert(nrec <= 1 << 30, "table overflow")
	if narr > 1 << 26 or nrec > 1 << 25 then
		_error('not enough memory')
	end
	return tblnew(narr, nrec)
end
-- table.insert is wasm, which leaves anything but an append to a table without __len & __newindex to argerror,
-- which calls this
local tinsert <const> = function(list, ...)
	local n = _select('#', ...)
	checktab(list, 1, 'insert', n + 1, true, true, true)
	local e = lenint(list) + 1
	if n == 1 then
		list[e] = ...
	elseif n == 2 then
		local pos, value = ...
		pos = checkint(pos, 2, 'insert', 3)
		-- pos has to be in 1..e
		if not ult(pos - 1, e) then
			argerr(2, 'insert', 'position out of bounds')
		end
		for i = e, pos + 1, -1 do
			list[i] = list[i-1]
		end
		list[pos] = value
	else
		_error("wrong number of arguments to 'insert'")
	end
end
function table.remove(list, pos)
	checktab(list, 1, 'remove', nil, true, true, true)
	local size = lenint(list)
	if pos == nil then
		pos = size
	else
		pos = checkint(pos, 2, 'remove', 2)
		-- a pos other than size has to be in 1..size+1
		if pos ~= size and ult(size, pos - 1) then
			argerr(2, 'remove', 'position out of bounds')
		end
	end
	local ret = list[pos]
	while pos < size do
		list[pos] = list[pos+1]
		pos = pos + 1
	end
	list[pos] = nil
	return ret
end
function table.move(a1, f, e, t, a2)
	f = checkint(f, 2, 'move')
	e = checkint(e, 3, 'move')
	t = checkint(t, 4, 'move')
	local same = a2 == nil
	if same then
		a2 = a1
	end
	checktab(a1, 1, 'move', nil, true, false, false)
	checktab(a2, same and 1 or 5, 'move', nil, false, true, false)
	if e >= f then
		if not (f > 0 or e < maxint + f) then
			argerr(3, 'move', 'too many elements to move')
		end
		local n = e - f + 1
		if t > maxint - n + 1 then
			argerr(4, 'move', 'destination wrap around')
		end
		if t > e or t <= f or (not same and a1 ~= a2) then
			for i = 0, n - 1 do
				a2[t + i] = a1[f + i]
			end
		else
			for i = n - 1, 0, -1 do
				a2[t + i] = a1[f + i]
			end
		end
	end
	return a2
end

-- table.sort, ltablib.c's quicksort: median of 3 pivots, a random pivot after a bad split
local lessthan <const> = function(a, b)
	return a < b
end
local sortpart <const> = function(list, lt, lo, up, pivot)
	local i, j = lo, up - 1
	while true do
		i = i + 1
		local ai = list[i]
		while lt(ai, pivot) do
			if i == up - 1 then
				_error('invalid order function for sorting')
			end
			i = i + 1
			ai = list[i]
		end
		j = j - 1
		local aj = list[j]
		while lt(pivot, aj) do
			if j < i then
				_error('invalid order function for sorting')
			end
			j = j - 1
			aj = list[j]
		end
		if j < i then
			list[up - 1] = ai
			list[i] = pivot
			return i
		end
		list[i] = aj
		list[j] = ai
	end
end
local function auxsort(list, lt, lo, up, rnd)
	while lo < up do
		local alo, aup = list[lo], list[up]
		if lt(aup, alo) then
			list[lo] = aup
			list[up] = alo
		end
		if up - lo == 1 then
			return
		end
		local p
		if up - lo < 100 or rnd == 0 then
			p = (lo + up) // 2
		else
			local r4 = (up - lo) // 4
			p = (rnd ~ lo ~ up) % (r4 * 2) + lo + r4
		end
		local ap
		ap, alo = list[p], list[lo]
		if lt(ap, alo) then
			list[p] = alo
			list[lo] = ap
		else
			aup = list[up]
			if lt(aup, ap) then
				list[p] = aup
				list[up] = ap
			end
		end
		if up - lo == 2 then
			return
		end
		local pivot = list[p]
		list[p] = list[up - 1]
		list[up - 1] = pivot
		p = sortpart(list, lt, lo, up, pivot)
		local n
		if p - lo < up - p then
			auxsort(list, lt, lo, p - 1, rnd)
			n = p - lo
			lo = p + 1
		else
			auxsort(list, lt, p + 1, up, rnd)
			n = up - p
			up = p - 1
		end
		if (up - lo) // 128 > n then
			rnd = makeseed()
		end
	end
end
function table.sort(list, comp)
	checktab(list, 1, 'sort', nil, true, true, true)
	local n = lenint(list)
	if n > 1 then
		if n >= 0x7fffffff then
			argerr(1, 'sort', 'array too big')
		end
		if comp == nil then
			comp = lessthan
		elseif _type(comp) ~= 'function' then
			argerr(2, 'sort', 'function expected, got ' .. argtype(comp, 2, 2))
		end
		auxsort(list, comp, 1, n, 0)
	end
end

-- Files are userdata with iometa as metatable. fds has the host's file number of each open one.
-- The host (hostio.js) buffers them like C's stdio
local iometa <const> = {}
local fds <const> = debug_setmetatable({}, { __mode = 'k' })
local udnew <const> = _luwa.udnew
local mkfile <const> = function(fd)
	local f = udnew(iometa)
	fds[f] = fd
	return f
end
-- nil, message & errno of the host op that just failed, like luaL_fileresult.
-- The message starts with name when there is one
local ioerr <const> = function(name)
	local msg = host('errmsg')
	if name then
		msg = name .. ': ' .. msg
	end
	return nil, msg, host('errno')
end
-- C's 3 results of how a process ended, from the host's 'exit 0' or 'signal 9'
local execresult <const> = function(r)
	local sp = string_find(r, ' ', 1, true)
	local what, code = string_sub(r, 1, sp - 1), _tonumber(string_sub(r, sp + 1))
	return what == 'exit' and code == 0 or nil, what, code
end
local function io_type(f)
	if debug_getmetatable(f) == iometa then
		return fds[f] and 'file' or 'closed file'
	end
end
io.type = io_type
-- f's host file number, like tofile in liolib.c. none is when there's no arg
local tofile <const> = function(f, fname, none)
	if _type(f) ~= 'userdata' or debug_getmetatable(f) ~= iometa then
		argerr(1, fname, 'FILE* expected, got ' .. argtypename(f, none))
	end
	local fd = fds[f]
	if not fd then
		_error('attempt to use a closed file')
	end
	return fd
end
local io_open <const> = function(...)
	local argc = _select('#', ...)
	local filename, mode = ...
	filename = checkstr(filename, 1, 'open', argc)
	mode = mode == nil and 'r' or checkstr(mode, 2, 'open', argc)
	-- r w or a, then maybe +, then b's
	if not string_find(mode, '^[rwa]%+?b*$') then
		argerr(2, 'open', 'invalid mode')
	end
	-- without the b's it's a mode node knows
	local fd = host('open', filename, (string_gsub(mode, 'b', '')))
	if fd == false then
		return ioerr(filename)
	end
	return mkfile(fd)
end
io.open = io_open
function io.popen(...)
	local argc = _select('#', ...)
	local prog, mode = ...
	prog = checkstr(prog, 1, 'popen', argc)
	mode = mode == nil and 'r' or checkstr(mode, 2, 'popen', argc)
	if mode ~= 'r' and mode ~= 'w' then
		argerr(2, 'popen', 'invalid mode')
	end
	local fd = host('popen', prog, mode)
	if fd == false then
		return ioerr(prog)
	end
	return mkfile(fd)
end
function io.tmpfile()
	local fd = host('tmpfile')
	if fd == false then
		return ioerr()
	end
	return mkfile(fd)
end
local stdin <const>, stdout <const>, stderr = mkfile(0), mkfile(1), mkfile(2)
io.stdin, io.stdout, io.stderr = stdin, stdout, stderr
local io_in, io_out = stdin, stdout

-- Reads one format, the arg number argn of argc. false when the host op failed
local readfmt <const> = function(fd, fmt, argn, argc)
	if _type(fmt) == 'number' then
		fmt = checkint(fmt, argn, 'read', argc)
		-- a negative count is huge as C's size_t
		return host('read', fd, fmt < 0 and maxint or fmt)
	end
	fmt = checkstr(fmt, argn, 'read', argc)
	local c = string_byte(fmt, 1)
	if c == 42 then -- old style '*a'
		c = string_byte(fmt, 2)
	end
	if c == 110 then -- n
		local v = host('read', fd, 'n')
		if v then
			v = _tonumber(v)
		end
		return v
	elseif c == 108 then -- l
		return host('read', fd, 'l')
	elseif c == 76 or c == 97 then -- L a
		return host('read', fd, string_char(c))
	end
	argerr(argn, 'read', 'invalid format')
end
-- Reads each format, like g_read in liolib.c. first is the arg number of the first format.
-- Stops at the first that fails, giving nil for it
local readfmts <const> = function(fd, first, ...)
	local n = _select('#', ...)
	local v
	if n == 0 then
		v = host('read', fd, 'l')
	elseif n == 1 then
		v = readfmt(fd, ..., first, first)
	else
		local res = {}
		for i = 1, n do
			v = readfmt(fd, (_select(i, ...)), i + first - 1, n + first - 1)
			if v == false then
				return ioerr()
			end
			res[i] = v
			if v == nil then
				return table_unpack(res, 1, i)
			end
		end
		return table_unpack(res, 1, n)
	end
	if v == false then
		return ioerr()
	end
	return v
end
-- Writes the args joined in one host call, like g_write. On failure also gives how many bytes got written
local writeargs <const> = function(f, fd, first, ...)
	local n = _select('#', ...)
	if n == 0 then
		return f
	end
	local s
	if n == 1 then
		s = ...
		if _type(s) == 'number' then
			s = s .. ''
		else
			s = checkstr(s, first, 'write', first)
		end
	else
		local parts = { ... }
		for i = 1, n do
			local ty = _type(parts[i])
			if ty ~= 'string' and ty ~= 'number' then
				-- like C Lua, the args before a bad one are written
				if i > 1 then
					host('write', fd, table_concat(parts, '', 1, i - 1))
				end
				checkstr(parts[i], i + first - 1, 'write', n + first - 1)
			end
		end
		s = table_concat(parts, '', 1, n)
	end
	if host('write', fd, s) == false then
		local a, b, c = ioerr()
		return a, b, c, 0
	end
	return f
end
-- Closes f, the standard files stay open
local fileclose <const> = function(f, fd)
	if fd <= 2 then
		return nil, 'cannot close standard file'
	end
	fds[f] = nil
	local r = host('close', fd)
	if r == false then
		return ioerr()
	elseif r == true then
		return true
	end
	return execresult(r)
end
-- The function lines gives, like io_readline. close is when lines opened the file
local readline <const> = function(f, close, ...)
	if ... then
		return ...
	end
	if _select('#', ...) > 1 then
		_error((_select(2, ...)))
	end
	if close and fds[f] then
		fileclose(f, fds[f])
	end
end
local filelines <const> = function(f, close, ...)
	local n <const> = _select('#', ...)
	if n > 250 then
		argerr(252, 'lines', 'too many arguments')
	end
	-- no formats reads a line, without readfmts' varargs
	if n == 0 then
		return function()
			local fd = fds[f]
			if not fd then
				_error('file is already closed')
			end
			local v = host('read', fd, 'l')
			if v then
				return v
			elseif v == false then
				return readline(f, close, ioerr())
			end
			return readline(f, close, nil)
		end
	end
	local fmts <const> = { ... }
	return function()
		local fd = fds[f]
		if not fd then
			_error('file is already closed')
		end
		return readline(f, close, readfmts(fd, 2, table_unpack(fmts, 1, n)))
	end
end
-- A file named by s opened in mode, or an error
local opencheck <const> = function(s, mode)
	local f, err = io_open(s, mode)
	if not f then
		_error("cannot open file '" .. s .. "' (" .. string_sub(err, #s + 3) .. ")")
	end
	return f
end
-- The default input or output, it mustn't be closed
local iofile <const> = function(f, what)
	local fd = fds[f]
	if not fd then
		_error('default ' .. what .. ' file is closed')
	end
	return fd
end

iometa.__index = iometa
iometa.__name = 'FILE*'
function iometa.read(...)
	local f = ...
	return readfmts(tofile(f, 'read', _select('#', ...) == 0), 2, _select(2, ...))
end
function iometa.write(...)
	local f = ...
	return writeargs(f, tofile(f, 'write', _select('#', ...) == 0), 2, _select(2, ...))
end
function iometa.lines(...)
	local f = ...
	tofile(f, 'lines', _select('#', ...) == 0)
	return filelines(f, false, _select(2, ...))
end
function iometa.close(...)
	local f = ...
	return fileclose(f, tofile(f, 'close', _select('#', ...) == 0))
end
-- local f <close> = io.open(...) closes f, unless it's closed already
function iometa:__close()
	local fd = fds[self]
	if fd then
		fileclose(self, fd)
	end
end
function iometa.__gc(...)
	local f = ...
	if _type(f) ~= 'userdata' or debug_getmetatable(f) ~= iometa then
		_error("bad argument #1 to '__gc' (FILE* expected, got " .. argtypename(f, _select('#', ...) == 0) .. ')')
	end
	local fd = fds[f]
	if fd then
		fileclose(f, fd)
	end
end
local fileflush <const> = function(fd)
	if host('flush', fd) == false then
		return ioerr()
	end
	return true
end
function iometa.flush(...)
	local f = ...
	return fileflush(tofile(f, 'flush', _select('#', ...) == 0))
end
-- n of the option names in opts, like luaL_checkoption
local checkoption <const> = function(v, n, fname, argc, opts, def)
	if v == nil and def then
		v = def
	end
	v = checkstr(v, n, fname, argc)
	for i = 1, #opts do
		if opts[i] == v then
			return v
		end
	end
	argerr(n, fname, "invalid option '" .. v .. "'")
end
local seekops <const> = { 'set', 'cur', 'end' }
local seekhost <const> = { set = 'seekset', cur = 'seekcur', ['end'] = 'seekend' }
function iometa.seek(...)
	local argc = _select('#', ...)
	local f, whence, offset = ...
	local fd = tofile(f, 'seek', argc == 0)
	whence = checkoption(whence, 2, 'seek', argc, seekops, 'cur')
	offset = offset == nil and 0 or checkint(offset, 3, 'seek', argc)
	local r = host(seekhost[whence], fd, offset)
	if r == false then
		return ioerr()
	end
	return r
end
local vbufops <const> = { 'no', 'full', 'line' }
function iometa.setvbuf(...)
	local argc = _select('#', ...)
	local f, mode, size = ...
	local fd = tofile(f, 'setvbuf', argc == 0)
	mode = checkoption(mode, 2, 'setvbuf', argc, vbufops)
	if size ~= nil then
		checkint(size, 3, 'setvbuf', argc)
	end
	host('setvbuf', fd, mode)
	return true
end
function iometa:__tostring()
	if fds[self] then
		return 'file (' .. hexid(self) .. ')'
	end
	return 'file (closed)'
end

-- io.input & io.output, like g_iofile
local setiofile <const> = function(file, fname, mode)
	if _type(file) == 'string' or _type(file) == 'number' then
		return opencheck(file .. '', mode)
	end
	tofile(file, fname)
	return file
end
function io.input(file)
	if file ~= nil then
		io_in = setiofile(file, 'input', 'r')
	end
	return io_in
end
function io.output(file)
	if file ~= nil then
		io_out = setiofile(file, 'output', 'w')
	end
	return io_out
end
function io.read(...)
	return readfmts(iofile(io_in, 'input'), 1, ...)
end
function io.write(...)
	return writeargs(io_out, iofile(io_out, 'output'), 1, ...)
end
function io.flush()
	return fileflush(iofile(io_out, 'output'))
end
function io.lines(...)
	local fname = ...
	if fname == nil then
		tofile(io_in, 'lines')
		return filelines(io_in, false, _select(2, ...))
	end
	local f = opencheck(checkstr(fname, 1, 'lines', 1), 'r')
	return filelines(f, true, _select(2, ...)), nil, nil, f
end
function io.close(...)
	local f = ...
	if _select('#', ...) == 0 then
		f = io_out
	end
	return fileclose(f, tofile(f, 'close'))
end

function os.getenv(...)
	return host('getenv', checkstr(..., 1, 'getenv', _select('#', ...)))
end
function os.clock()
	return host('clock')
end
-- Field k of a date table less delta, like getfield in loslib.c. d is used when it's absent, if there is one
local datefield <const> = function(t, k, d, delta)
	local v = t[k]
	local x = tointeger(v)
	if not x then
		if v ~= nil then
			_error("field '" .. k .. "' is not an integer")
		elseif not d then
			_error("field '" .. k .. "' missing in date table")
		end
		return d
	end
	if x >= 0 and x - delta > 0x7fffffff or x < 0 and -0x80000000 + delta > x then
		_error("field '" .. k .. "' is out-of-bound")
	end
	return x - delta
end
local datekeys <const> = { 'year', 'month', 'day', 'hour', 'min', 'sec', 'yday', 'wday', 'isdst' }
-- Days since 1970-01-01 of a date, & back, from Howard Hinnant's chrono algorithms
local daysfrom <const> = function(y, m, d)
	if m <= 2 then
		y = y - 1
	end
	local era = y // 400
	local yoe = y - era * 400
	local doy = (153 * (m > 2 and m - 3 or m + 9) + 2) // 5 + d - 1
	return era * 146097 + yoe * 365 + yoe // 4 - yoe // 100 + doy - 719468
end
local civil <const> = function(z)
	z = z + 719468
	local era = z // 146097
	local doe = z - era * 146097
	local yoe = (doe - doe // 1460 + doe // 36524 - doe // 146096) // 365
	local doy = doe - (365 * yoe + yoe // 4 - yoe // 100)
	local mp = (5 * doy + 2) // 153
	local d = doy - (153 * mp + 2) // 5 + 1
	local m = mp < 10 and mp + 3 or mp - 9
	return yoe + era * 400 + (m <= 2 and 1 or 0), m, d
end
-- Date table of time t, in UTC or local time, & its offset from UTC in seconds.
-- nil when the year doesn't fit C's int, like C's struct tm
local tm <const> = function(t, utc)
	local off = utc and 0 or host('tzoff', t)
	local lt = t + off
	local days = lt // 86400
	local secs = lt - days * 86400
	local y, m, d = civil(days)
	if y - 1900 > 0x7fffffff or y - 1900 < -0x80000000 then
		return nil
	end
	return {
		year = y, month = m, day = d,
		hour = secs // 3600, min = secs // 60 % 60, sec = secs % 60,
		yday = days - daysfrom(y, 1, 1) + 1, wday = (days + 4) % 7 + 1,
		isdst = not utc and host('isdst', t),
	}, off
end
-- C's mktime: local fields, out of range ones carry into the next, to a time. nil when the year doesn't fit C's int.
-- year is less 1900 & mon is 0 to 11, as datefield gives them
local mktime <const> = function(year, mon, mday, hour, min, sec)
	local months = year * 12 + mon
	local y, m = months // 12 + 1900, months % 12 + 1
	local lt = (daysfrom(y, m, 1) + mday - 1) * 86400 + hour * 3600 + min * 60 + sec
	-- the offset where the time is, found from where it would be in UTC
	local t = lt - host('tzoff', lt - host('tzoff', lt))
	local d = tm(t, false)
	return d and t, d
end
-- ISO 8601 week & its year
local leap <const> = function(y)
	return y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0)
end
local isoweek <const> = function(d)
	local wd = (d.wday + 5) % 7 -- monday is 0
	local year, yday = d.year, d.yday - 1
	local week = (yday - wd + 10) // 7
	if week < 1 then
		year = year - 1
		week = (yday + (leap(year) and 366 or 365) - wd + 10) // 7
	elseif week == 53 and yday - wd + 3 >= (leap(year) and 366 or 365) then
		-- the week is in next year when its thursday is
		year = year + 1
		week = 1
	end
	return week, year
end
local daynames <const> = { 'Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday' }
local monthnames <const> = { 'January', 'February', 'March', 'April', 'May', 'June', 'July',
	'August', 'September', 'October', 'November', 'December' }
-- n as text, with c in front to make it w long
local pad <const> = function(n, w, c)
	local s = n .. ''
	return string_rep(c, w - #s) .. s
end
-- strftime's conversions in the C locale, each a function of date table d, time t, its offset from UTC in seconds,
-- & whether it's UTC. A string is a format to do instead
local strfconv <const> = {
	a = function(d) return string_sub(daynames[d.wday], 1, 3) end,
	A = function(d) return daynames[d.wday] end,
	b = function(d) return string_sub(monthnames[d.month], 1, 3) end,
	B = function(d) return monthnames[d.month] end,
	c = '%a %b %e %H:%M:%S %Y',
	C = function(d) return pad(d.year // 100, 2, '0') end,
	d = function(d) return pad(d.day, 2, '0') end,
	D = '%m/%d/%y',
	e = function(d) return pad(d.day, 2, ' ') end,
	F = '%Y-%m-%d',
	g = function(d)
		local _, y = isoweek(d)
		return pad(y % 100, 2, '0')
	end,
	G = function(d)
		local _, y = isoweek(d)
		return y .. ''
	end,
	H = function(d) return pad(d.hour, 2, '0') end,
	I = function(d) return pad(d.hour % 12 == 0 and 12 or d.hour % 12, 2, '0') end,
	j = function(d) return pad(d.yday, 3, '0') end,
	m = function(d) return pad(d.month, 2, '0') end,
	M = function(d) return pad(d.min, 2, '0') end,
	n = function() return '\n' end,
	p = function(d) return d.hour < 12 and 'AM' or 'PM' end,
	r = '%I:%M:%S %p',
	R = '%H:%M',
	S = function(d) return pad(d.sec, 2, '0') end,
	t = function() return '\t' end,
	T = '%H:%M:%S',
	u = function(d) return (d.wday == 1 and 7 or d.wday - 1) .. '' end,
	U = function(d) return pad((d.yday + 6 - (d.wday - 1)) // 7, 2, '0') end,
	V = function(d) return pad(isoweek(d), 2, '0') end,
	w = function(d) return (d.wday - 1) .. '' end,
	W = function(d) return pad((d.yday + 6 - (d.wday + 5) % 7) // 7, 2, '0') end,
	y = function(d) return pad(d.year % 100, 2, '0') end,
	Y = function(d) return d.year .. '' end,
	z = function(d, t, off)
		local m = (off < 0 and -off or off) // 60
		return (off < 0 and '-' or '+') .. pad(m // 60, 2, '0') .. pad(m % 60, 2, '0')
	end,
	Z = function(d, t, off, utc) return utc and 'GMT' or host('tzname', t) end,
	['%'] = function() return '%' end,
}
strfconv.h, strfconv.x, strfconv.X = strfconv.b, strfconv.D, strfconv.T
-- strftime for date table d. os.date checked the specifiers, E & O modifiers do nothing in this locale
local function strftime(fmt, d, t, off, utc)
	return (string_gsub(fmt, '%%[EO]?(.)', function(c)
		local f = strfconv[c]
		if _type(f) == 'string' then
			return strftime(f, d, t, off, utc)
		end
		return f(d, t, off, utc)
	end))
end
function os.time(...)
	local t = ...
	if t == nil then
		return host('time')
	end
	checkarg('t', t, 1, 'time', false)
	local year = datefield(t, 'year', nil, 1900)
	local month = datefield(t, 'month', nil, 1)
	local day = datefield(t, 'day', nil, 0)
	local hour = datefield(t, 'hour', 12, 0)
	local min = datefield(t, 'min', 0, 0)
	local sec = datefield(t, 'sec', 0, 0)
	local r, d = mktime(year, month, day, hour, min, sec)
	if not r then
		_error('time result cannot be represented in this installation')
	end
	-- the fields are set normalized, like C's mktime does
	for i = 1, #datekeys do
		local k = datekeys[i]
		t[k] = d[k]
	end
	return r
end
-- strftime's conversions, like LUA_STRFTIMEOPTIONS for C99
local dateconv1 <const> = 'aAbBcCdDeFgGhHIjmMnprRStTuUVwWxXyYzZ%'
local dateconv2 <const> = {
	Ec = true, EC = true, Ex = true, EX = true, Ey = true, EY = true,
	Od = true, Oe = true, OH = true, OI = true, Om = true, OM = true, OS = true,
	Ou = true, OU = true, OV = true, Ow = true, OW = true, Oy = true,
}
function os.date(...)
	local argc = _select('#', ...)
	local fmt, t = ...
	fmt = fmt == nil and '%c' or checkstr(fmt, 1, 'date', argc)
	t = t == nil and host('time') or checkint(t, 2, 'date', argc)
	local utc = string_byte(fmt, 1) == 33 -- !
	local i = utc and 2 or 1
	local istable = string_sub(fmt, i) == '*t'
	if not istable then
		-- each conversion must be one strftime knows
		while true do
			local p = string_find(fmt, '%', i, true)
			if not p then
				break
			end
			local one = string_sub(fmt, p + 1, p + 1)
			if one ~= '' and string_find(dateconv1, one, 1, true) then
				i = p + 2
			elseif dateconv2[string_sub(fmt, p + 1, p + 2)] then
				i = p + 3
			else
				argerr(1, 'date', "invalid conversion specifier '%" .. string_sub(fmt, p + 1) .. "'")
			end
		end
	end
	local d, off = tm(t, utc)
	if not d then
		_error('date result cannot be represented in this installation')
	end
	if istable then
		return d
	end
	return strftime(utc and string_sub(fmt, 2) or fmt, d, t, off, utc)
end
function os.exit(code)
	if code == nil or code == true then
		code = 0
	elseif code == false then
		code = 1
	end
	host('exit', code)
end
function os.remove(...)
	local name = checkstr(..., 1, 'remove', _select('#', ...))
	if host('remove', name) == false then
		return ioerr(name)
	end
	return true
end
function os.rename(...)
	local argc = _select('#', ...)
	local from, to = ...
	from = checkstr(from, 1, 'rename', argc)
	to = checkstr(to, 2, 'rename', argc)
	if host('rename', from, to) == false then
		return ioerr()
	end
	return true
end
function os.tmpname()
	local r = host('tmpname')
	if r == false then
		_error('unable to generate a unique filename')
	end
	return r
end
function os.execute(...)
	local cmd = ...
	if cmd ~= nil then
		cmd = checkstr(cmd, 1, 'execute', 1)
	end
	local r = host('execute', cmd)
	if r == false then
		return ioerr()
	elseif cmd == nil then
		return r
	end
	return execresult(r)
end
function os.difftime(...)
	local argc = _select('#', ...)
	local t2, t1 = ...
	return (checkint(t2, 1, 'difftime', argc) - checkint(t1, 2, 'difftime', argc)) + 0.0
end
function os.setlocale(locale)
	if not locale or locale == '' or locale == 'C' then
		return 'C'
	else
		return nil
	end
end

-- coroutine.wrap is with the to-be-closed variable helpers
-- the wasm status traps on a non coroutine, so check here
local co_status <const> = coroutine.status
function coroutine.status(co)
	if _type(co) ~= 'thread' then
		_error("bad argument #1 to 'status' (coroutine expected)")
	end
	return co_status(co)
end
-- prelude runs on the main coroutine, so this is it
local co_main <const> = co_running()
function coroutine.isyieldable(co)
	if co == nil then
		local a, ismain = co_running()
		return not ismain
	end
	return co ~= co_main
end

function print(...)
	local n = _select('#', ...)
	local t = {}
	for i = 1, n do
		t[i] = _tostring((_select(i, ...)))
	end
	host('write', 1, table_concat(t, '\t', 1, n) .. '\n')
	-- like C Lua's lua_writeline, print writes stdout's buffer out
	host('flush', 1)
end

-- Warnings are off until warn('@on')
local warnon = false
function warn(msg, ...)
	local n = _select('#', ...)
	_assert(_type(msg) == 'string', "bad argument #1 to 'warn' (string expected, got " .. _type(msg) .. ")")
	for i = 1, n do
		local s = _select(i, ...)
		_assert(_type(s) == 'string', "bad argument #" .. (i + 1) .. " to 'warn' (string expected, got " .. _type(s) .. ")")
	end
	if n == 0 and msg:sub(1, 1) == '@' then
		if msg == '@on' then warnon = true elseif msg == '@off' then warnon = false end
		return
	end
	if warnon then
		host('write', 2, 'Lua warning: ' .. table_concat({ msg, ... }) .. '\n')
	end
end

local _warn <const> = warn
local gcsync <const>, gccollect <const> = _luwa.gcsync, _luwa.gc
-- set below, once stackof is
local cleardead
-- The wasm engine frees memory, but which objects are unreachable is worked out by rt/gc.lua, for weak tables & __gc.
-- true while __gc runs. collectgarbage does nothing then, like C Lua's
local infin = false
-- Run the __gc of each object in fin. Errors in them become warnings
local runfin <const> = function(fin)
	infin = true
	for i = 1, #fin do
		local o = fin[i]
		local mt = debug_getmetatable(o)
		local gc = mt and _rawget(mt, '__gc')
		if gc ~= nil then
			local ok, e = _pcall(gc, o)
			if not ok then
				_warn('error in __gc (' .. (_type(e) == 'string' and e or 'error object is not a string') .. ')')
			end
		end
	end
	infin = false
end
-- true while fullgc walks the stack & collects. cleardead makes ids as it goes, which would start autogc again on top
local ingc = false
-- A full collect, then the __gc of each object it found unreachable
local fullgc <const> = function()
	ingc = true
	gcsync()
	cleardead()
	local fin = gccollect()
	ingc = false
	if fin then
		runfin(fin)
	end
end
-- for collects the runtime starts on its own, unless collectgarbage'stop'
local gcstopped = false
_luwa.gcfn(function()
	if not gcstopped and not infin and not ingc then
		fullgc()
	end
end)
local gccount <const> = _luwa.gccount

-- Other options only answer like Lua would
local gcopts <const> = { collect = 0, stop = 0, restart = 0, step = true }
local gcmode = 'incremental'
local gcparams <const> = { minormul = 20, majorminor = 50, minormajor = 70, pause = 200, stepmul = 200, stepsize = 13 }
function collectgarbage(opt, name, value)
	opt = opt or 'collect'
	if infin then
		return false
	end
	if opt == 'collect' or opt == 'step' then
		fullgc()
		return gcopts[opt]
	elseif opt == 'stop' or opt == 'restart' then
		gcstopped = opt == 'stop'
		return 0
	elseif opt == 'isrunning' then
		return not gcstopped
	elseif opt == 'count' then
		return gccount()
	end
	-- changing mode gives the mode before
	if opt == 'incremental' or opt == 'generational' then
		local prev = gcmode
		gcmode = opt
		return prev
	end
	-- param gives the value before, & sets it when value is given
	if opt == 'param' then
		local prev = gcparams[name]
		if prev == nil then
			_error("bad argument #2 to 'collectgarbage' (invalid option '" .. _tostring(name) .. "')")
		end
		if value ~= nil then
			gcparams[name] = value
		end
		return prev
	end
	local r = gcopts[opt]
	if r == nil then
		_error("bad argument #1 to 'collectgarbage' (invalid option '" .. _tostring(opt) .. "')")
	end
	return r
end

function pairs(t)
	if t == nil and argsof(1) == 0 then
		_error("bad argument #1 to 'pairs' (value expected)")
	end
	local mt = _getmetatable(t)
	if mt then
		local __pairs = mt.__pairs
		if __pairs then
			-- the 4th is the loop's to-be-closed value
			local a, b, c, d = __pairs(t)
			return a, b, c, d
		end
	end
	return _next, t, nil
end
local _pairs = pairs

-- ipairs' iterator: key then value, stops at the first nil
local inext <const> = function(a, b)
	b = b + 1
	local v = a[b]
	if v ~= nil then
		return b, v
	end
end
function ipairs(t)
	if t == nil and argsof(1) == 0 then
		_error("bad argument #1 to 'ipairs' (value expected)")
	end
	return inext, t, 0
end

-- Error positions, runtime error messages & the debug library, from the call frames
-- (_luwa.frame) & the info table load gives each function (_luwa.fn_info).
-- Functions without info are builtins (info false) or prelude Lua (nil). Prelude functions stand in
-- for C functions, so errors they raise get the position of the Lua code calling them
local rawerror <const> = _error
local fn_info <const> = _luwa.fn_info
local string_find <const>, string_match <const> = string.find, string.match
local CALLTY <const> = 3 -- calltypes.call in frame.lua: the frame under it hasn't started yet
-- frame.TAILBIT: a frame's extra has it when it came from a tail call, the rest counts __call objects
local TAILBIT <const> = 0x10000
-- To-be-closed variable helpers, defined below. Their frames are hidden, so __close looks called
-- by the function whose variable it is
local tbcpush, tbcclose, tbcunwind
-- Runs debug hooks, defined below. Its frame is hidden too, the hook looks called by the hooked function.
-- While a call or return hook runs, hookxfer is { ftransfer, ntransfer, slot of the first } for getinfo's 'r'
local hookrun, hookxfer
-- id of the first object made after the prelude ran, set at its end. Builtins & prelude functions made before it
-- stand in for C functions without upvalues, closures made after for C closures, like gmatch's iterator
local preludeid

-- co's frames from the top, as { fn, pc, ty, pend, base, dd, lo, fs, top, extra, hook, hooked }. Frames of outer
-- calls in a call chain that haven't started are left out, pend counts them under each frame.
-- base is the slot of param 0, base+dd, base+lo & base+fs the first vararg, local & operand stack slot.
-- top is the slot of the function the frame called, nil for the top frame.
-- extra counts the __call objects put in front of the args, plus TAILBIT.
-- hook is set on a hook function's frame, hooked on the frame it was called for. That frame's pc is
-- its next op's, as hookrun runs before it: it's made 1 more, to be after the op like other frames' pcs.
-- With max, stops once list has that many, so errors deep in a recursion don't walk the whole stack
local stackof <const> = function(co, max)
	local list, n, above, abovebase, inhook = {}, 0, nil, nil, false
	while not max or #list < max do
		local fn, pc, ty, base, dd, lo, extra, fs = _frame(co, n)
		if not pc then
			break
		end
		if fn ~= nil and fn == hookrun then
			if list[#list] then
				list[#list].hook = true
			end
			inhook = true
		elseif above == CALLTY then
			local last = list[#list]
			last.pend = last.pend + 1
		elseif fn == rawerror then
			-- error is the prelude function & this builtin, count them as 1 like C Lua's error
		elseif fn == tbcpush or fn == tbcclose or fn == tbcunwind then
			-- also the pcall these call __close with
			if list[#list] and list[#list].fn == _pcall then
				list[#list] = nil
			end
		else
			list[#list+1] = { fn = fn, pc = inhook and pc + 1 or pc, ty = ty, pend = 0, base = base, dd = dd, lo = lo,
				fs = fs, top = abovebase and abovebase - 1, extra = extra, hooked = inhook }
			inhook = false
		end
		above, abovebase = ty, base
		n = n + 1
	end
	return list
end
-- The running coro's frames. list[off] is the function calling levels, list[off+1] its caller...
-- Above it are _frame, stackof & levels. Only the top n frames, enough for error positions & names
local levels <const> = function(n)
	return stackof(nil, 4 + (n or 2) + 32), 4
end
-- The prelude's argfn, set below
local argerror
-- The fn & pc of each frame stackof(nil, max) lists, & how many, without a table per frame. For where,
-- so it stops past frame i once it has one where would stop at: a Lua function or builtin.
-- Not pcall, which a tbc helper under it hides, nor a builtin argerror ran a prelude function for
local leanframes <const> = function(max, i)
	-- the top 3 are always _frame's, this one's & leanlevels', so start under them
	local fns, pcs, k, n, above, inhook = {}, {}, 3, 3, 0, false
	while k < max do
		if k >= i then
			local fn = fns[k]
			if not _rawequal(fn, _pcall) and not _rawequal(fns[k-1], argerror) and (fn == nil or fn_info(fn) ~= nil) then
				break
			end
		end
		local fn, pc, ty = _frame(nil, n)
		if not pc then
			break
		end
		if fn ~= nil and _rawequal(fn, hookrun) then
			inhook = true
		elseif above == CALLTY or _rawequal(fn, rawerror) then
			-- left out, see stackof
		elseif _rawequal(fn, tbcpush) or _rawequal(fn, tbcclose) or _rawequal(fn, tbcunwind) then
			if k > 0 and _rawequal(fns[k], _pcall) then
				fns[k] = nil
				k = k - 1
			end
		else
			k = k + 1
			fns[k], pcs[k] = fn, inhook and pc + 1 or pc
			inhook = false
		end
		above = ty
		n = n + 1
	end
	return fns, pcs, k
end
-- levels for where: fns, pcs & how many. fns[4] is the function calling this, like levels' list
local leanlevels <const> = function(n)
	return leanframes(4 + n + 32, 4 + n)
end
-- Frames of co & where level 0 is, for debug functions taking an optional thread
local threadlevels <const> = function(co)
	if co == nil or co == co_running() then
		local list = stackof(nil)
		-- _frame, stackof, threadlevels, then the debug function calling this
		return list, 4
	end
	return stackof(co), 1
end

-- Each local has its own slot, which keeps its last value after the local goes out of scope.
-- Before a collect, nil the slots of the running coro's locals that are out of scope, so the collect doesn't reach them.
-- A captured local's box is left as is, closures still share it
-- Slots no local is named for, like a for loop's step & control value, stay. A frame's pc is after its current op, or for a frame
-- autogc stopped, the op it carries on at, so a local starting at pc counts as in scope too
local gcslot <const> = _luwa.slot
function cleardead()
	local list = stackof(nil)
	for i = 1, #list do
		local fr = list[i]
		local info = fr.base and fn_info(fr.fn)
		local lv = info and info.locvars
		if lv then
			local pc, live = fr.pc, {}
			for j = 1, #lv do
				local v = lv[j]
				if not v[2] and v[4] <= pc and pc <= v[5] then
					live[v[3]] = true
				end
			end
			for j = 1, #lv do
				local v = lv[j]
				if not v[2] and v[3] >= 0 and not live[v[3]] then
					gcslot(nil, fr.base + fr.lo + v[3], 2, nil)
				end
			end
		end
	end
end

-- Line of the op before pc, -1 if unknown. A frame's pc is just after its current op
local currentline <const> = function(info, pc)
	local li = info.lines
	local n = li and #li >> 1 or 0
	if n == 0 then
		return -1
	end
	local lo, hi, best = 1, n, 1
	while lo <= hi do
		local mid = (lo + hi) >> 1
		if li[2*mid-1] <= pc - 1 then
			best = mid
			lo = mid + 1
		else
			hi = mid - 1
		end
	end
	return li[2*best]
end

-- "src:line: " for frame i of leanlevels' k frames, or '' for builtins. Prelude frames pass it on to their caller
-- Position prefix for an error in frame i, like luaL_where. For a runtime error (rt), a stripped function
-- gives ?:?: like luaG_addinfo
local where <const> = function(fns, pcs, k, i, rt)
	while i <= k do
		local fn = fns[i]
		local info = fn_info(fn)
		if info then
			if rt and info.stripped then
				return '?:?: '
			end
			local line = currentline(info, pcs[i])
			return line > 0 and info.short_src .. ':' .. line .. ': ' or ''
		elseif info == false and not rt and i > 1 and fns[i-1] == argerror then
			-- a builtin whose argerror called a prelude function, which raised the error like C Lua's luaL_error:
			-- it passes it on too
		elseif info == false or fn == nil then
			return ''
		end
		i = i + 1
	end
	return ''
end

-- What list[i] was called as, from its caller's call site: name, namewhat.
-- A tail call's caller is gone, so it has no name
local callname <const> = function(list, i)
	local fr = list[i]
	if fr and fr.hook then
		return '?', 'hook'
	elseif fr and fr.extra & TAILBIT ~= 0 then
		return nil, ''
	end
	local caller = list[i+1]
	if caller and caller.fn == _pcall and list[i+2] and list[i+2].fn == runfin then
		-- a finalizer, runfin calls it with pcall
		return '__gc', 'metamethod'
	end
	local info = caller and fn_info(caller.fn)
	local names = info and info.names[caller.pc]
	if names and not names.call and names.mm then
		-- an op called its metamethod
		return names.mm, 'metamethod'
	end
	local d = names and names.call and names[1 + list[i].pend]
	if d then
		local what, name = string_match(d, "^(.-) '(.*)'$")
		return name, what
	end
	return nil, ''
end

function error(msg, level)
	level = level or 1
	if _type(msg) == 'string' and _type(level) == 'number' and level > 0 then
		local fns, pcs, k = leanlevels(level)
		msg = where(fns, pcs, k, 4 + level) .. msg
	end
	return rawerror(msg)
end
_error = error
-- Raise msg as a runtime error of the function that called the caller, like luaG_runerror
local rtraise <const> = function(msg)
	local fns, pcs, k = leanlevels(2)
	return rawerror(where(fns, pcs, k, 4 + 2, true) .. msg)
end

-- To-be-closed variables. Each coroutine has a list of the values of its <close> variables in scope:
-- l[2i-1] is a value, l[2i] the frame count when it was declared << 16 | how many the function had in scope before it.
-- The compiler emits calls to tbcpush & tbcclose
local tbclist <const>, fdepth <const> = _luwa.tbclist, _luwa.fdepth
-- local x <close> = v, after v is stored. open is how many the function has in scope before it.
-- nil & false have nothing to close
function tbcpush(v, name, open)
	if not v then
		return
	end
	local mt = debug_getmetatable(v)
	if not (mt and _rawget(mt, '__close')) then
		-- tbcpush is hidden, so level 1 is the function declaring the variable
		_error("variable '" .. name .. "' got a non-closable value", 1)
	end
	local l = tbclist()
	local n = l.n + 1
	l.n = n
	l[2*n-1] = v
	l[2*n] = fdepth() << 16 | open
end
-- Take the newest value off co's list
local tbcpop <const> = function(l)
	local n = l.n
	local v = l[2*n-1]
	l[2*n-1], l[2*n] = nil, nil
	l.n = n - 1
	return v
end
local closemeta <const> = function(v)
	local mt = debug_getmetatable(v)
	return mt and _rawget(mt, '__close')
end
-- Leaving the scope of the function's variables past the first open: call their __close(v), newest first.
-- An error goes on like any error, tbcunwind then closes the rest
function tbcclose(open)
	local l = tbclist()
	local lim = fdepth() << 16 | open
	while l.n > 0 and l[2*l.n] >= lim do
		local v = tbcpop(l)
		local c = closemeta(v)
		if c == nil then
			_error("metamethod 'close' is nil", 1)
		end
		c(v)
	end
end
-- pcall caught msg, called from the wasm throw once frames above pcall are gone (depth is how many are left).
-- Closes the variables of those frames with __close(v, msg). An error in one becomes msg for the rest.
-- Gives the error pcall returns
function tbcunwind(msg, depth)
	local l = tbclist()
	-- a variable's count was taken in fdepth, called by tbcpush, called by the function declaring it.
	-- Those functions above pcall's frame are gone
	while l.n > 0 and l[2*l.n] >> 16 > depth + 2 do
		local v = tbcpop(l)
		local ok, e = _pcall(closemeta(v), v, msg)
		if not ok then
			msg = e
		end
	end
	return msg
end
-- Close all of co's variables, giving false & the last error from a __close, else true & msg
local tbccloseall <const> = function(co, msg)
	local l = tbclist(co)
	local ok = true
	while l.n > 0 do
		local v = tbcpop(l)
		local ok2, e = _pcall(closemeta(v), v, msg)
		if not ok2 then
			ok, msg = false, e
		end
	end
	return ok, msg
end
local corodetach <const>, coroexit <const>, cororeset <const>, clua <const> =
	_luwa.corodetach, _luwa.coroexit, _luwa.cororeset, _luwa.clua
-- The running coro closes its variables & ends. err is the error that killed it, nil if none.
-- Its resume returns true, or false & the last error from a __close, else err
local closeself <const> = function(err)
	local co = co_running()
	local caller = corodetach(co)
	local ok, msg = tbccloseall(co, err)
	ok = ok and err == nil
	if caller == nil then
		-- a __close closed it again, the first close goes on
		if ok then
			return true
		end
		return false, msg
	end
	return coroexit(caller, ok, msg)
end
-- Close co, which isn't running. Like C Lua, it runs its own __close: its stack starts over with closeself.
-- A closing coro has no caller, so resume's limit doesn't see closes inside __close of closes:
-- closedepth counts them, like C Lua's limit of 200 C calls
local closedepth = 0
local closeother <const> = function(co)
	if closedepth >= 200 and clua() then
		_error('C stack overflow')
	end
	local err = cororeset(co, closeself)
	closedepth = closedepth + 1
	local ok, msg = co_resume(co, err)
	closedepth = closedepth - 1
	if ok then
		return true
	end
	return false, msg
end
-- An error in a wrapped coroutine closes its variables, then goes on to the caller.
-- Only when it died: resuming it while it runs fails too
local wrapret <const> = function(c, ok, ...)
	if ok then
		return ...
	end
	local e = ...
	if co_status(c) == 'dead' then
		local ok2, e2 = closeother(c)
		if not ok2 then
			e = e2
		end
	end
	return rawerror(e)
end
function coroutine.wrap(...)
	local f <const> = ...
	if _type(f) ~= 'function' then
		argerr(1, 'wrap', 'function expected, got ' .. argtypename(f, _select('#', ...) == 0))
	end
	local c <const> = co_create(f)
	return function(...)
		return wrapret(c, co_resume(c, ...))
	end
end
-- Closes co's variables & leaves it dead. With no co it's the running one, which then ends:
-- its resume returns true, or false & the error from a __close
function coroutine.close(...)
	local co = ...
	local cur = co_running()
	if _select('#', ...) == 0 then
		co = cur
	elseif _type(co) ~= 'thread' then
		_error("bad argument #1 to 'close' (coroutine expected)")
	end
	if co == cur then
		-- not running()'s 2nd result, a closing coro has no caller either
		if co == co_main then
			_error('cannot close main thread')
		end
		return closeself(nil)
	end
	if co_status(co) == 'normal' then
		_error('cannot close a normal coroutine')
	end
	return closeother(co)
end

-- Called by the Error mop: kind of operation & its operands. Raises the error like C Lua words it.
-- The op's operand names are in its function's info.names at the op's pc
-- Type name for runtime errors: a table's or userdata's metatable can name it with a string __name, like C's luaT_objtypename
local objtypename <const> = function(v)
	local ty = _type(v)
	if ty == 'table' or ty == 'userdata' then
		local mt = debug_getmetatable(v)
		local name = mt and _rawget(mt, '__name')
		if _type(name) == 'string' then
			return name
		end
	end
	return ty
end
local rterror <const> = function(kind, a, b, c)
	if kind == 'for' then
		-- ForPrep met a value that isn't a number, or a zero step: a, b, c are init, limit & step.
		-- Like C Lua, strings are turned into numbers, & a string init or step makes it a float loop
		local i, l, s = _tonumber(a), _tonumber(b), _tonumber(c)
		local function bad(what, v)
			return _error("bad 'for' " .. what .. ' (number expected, got ' .. objtypename(v) .. ')', 3)
		end
		if not l then bad('limit', b) end
		if not s then bad('step', c) end
		if not i then bad('initial value', a) end
		if s == 0 then return _error("'for' step is zero", 2) end
		if _type(a) == 'string' or _type(c) == 'string' then
			return i + 0.0, l + 0.0, s + 0.0
		end
		return i, l, s
	end
	local list, off = levels()
	local fr = list[off+1]
	local info = fr and fn_info(fr.fn)
	local names <const> = info and info.names[fr.pc]
	local function nm(k)
		local d = names and names[k]
		return d and ' (' .. d .. ')' or ''
	end
	local msg
	if kind == 'index' then
		msg = 'attempt to index a ' .. objtypename(a) .. ' value' .. nm(1)
	elseif kind == 'arith' or kind == 'bitwise' then
		-- blame the first operand unless it's a number
		local k, v = 1, a
		if math_type(a) then
			k, v = 2, b
		end
		msg = 'attempt to perform ' .. (kind == 'arith' and 'arithmetic' or 'bitwise operation') ..
			' on a ' .. objtypename(v) .. ' value' .. nm(k)
	elseif kind == 'concat' then
		local k, v = 1, a
		if _type(a) == 'string' or _type(a) == 'number' then
			k, v = 2, b
		end
		msg = 'attempt to concatenate a ' .. objtypename(v) .. ' value' .. nm(k)
	elseif kind == 'compare' then
		local ta, tb = objtypename(a), objtypename(b)
		msg = ta == tb and 'attempt to compare two ' .. ta .. ' values' or 'attempt to compare ' .. ta .. ' with ' .. tb
	elseif kind == 'len' then
		msg = 'attempt to get length of a ' .. objtypename(a) .. ' value' .. nm(1)
	elseif kind == 'defined' then
		msg = "global '" .. a .. "' already defined"
	elseif kind == 'overflow' then
		msg = 'stack overflow'
	elseif kind == 'badkey' then
		msg = 'table index is ' .. (a == nil and 'nil' or 'NaN')
	elseif kind == 'toint' then
		-- blame the first operand without an int value
		local k = 1
		if math_type(a) ~= 'float' or tointeger(a) then
			k = 2
		end
		msg = 'number' .. nm(k) .. ' has no integer representation'
	elseif kind == 'idivzero' then
		msg = 'attempt to divide by zero'
	elseif kind == 'modzero' then
		msg = "attempt to perform 'n%0'"
	else
		msg = 'invalid operation'
	end
	return rtraise(msg)
end
-- Called in place of an __index or __newindex function when indexing can't go on, with the value the
-- walk got to & the key, & for a store the value to store. v can't be indexed, the key to store is nil or NaN,
-- or the chain is too long
local function idxerror(v, k, ...)
	local store = _select('#', ...) > 0
	local msg
	local mt = debug_getmetatable(v)
	if _type(v) ~= 'table' and not (mt and _rawget(mt, store and '__newindex' or '__index')) then
		-- reached through __index or __newindex, so it has no name
		msg = 'attempt to index a ' .. objtypename(v) .. ' value'
	elseif store and (k == nil or k ~= k) then
		msg = 'table index is ' .. (k == nil and 'nil' or 'NaN')
	else
		msg = "'" .. (store and '__newindex' or '__index') .. "' chain too long; possible loop"
	end
	return rtraise(msg)
end
-- Events of metamethods an operator calls
local mmevents <const> = { 'add', 'sub', 'mul', 'mod', 'pow', 'div', 'idiv', 'band', 'bor', 'bxor', 'shl', 'shr',
	'unm', 'bnot', 'lt', 'le', 'concat', 'len', 'eq' }
-- Called in place of a value that can't be called, with the value & the args
-- Also called with a value whose __call chain is too long
local callerror <const> = function(v, ...)
	local mt = debug_getmetatable(v)
	if mt and _rawget(mt, '__call') ~= nil then
		return rtraise("'__call' chain too long")
	end
	local list, off = levels()
	local name, what = callname(list, off)
	local caller = list[off + 1]
	local info = not name and caller and fn_info(caller.fn)
	local names = info and info.names[caller.pc]
	if names and not names.call then
		-- an operator's metamethod: the event one of the operands' metatables has v for
		for k = 1, _select('#', ...) do
			local mt = debug_getmetatable((_select(k, ...)))
			if mt then
				for _, e in _next, mmevents do
					if _rawget(mt, '__' .. e) == v then
						name, what = e, 'metamethod'
						break
					end
				end
			end
			if name then
				break
			end
		end
	end
	return rtraise('attempt to call a ' .. objtypename(v) .. ' value' .. (name and ' (' .. what .. " '" .. name .. "')" or ''))
end

-- Name of a global function, like C Lua's tracebacks find: 'print', 'string.rep'
local globalname <const> = function(fn)
	if fn == nil then
		return nil
	end
	for mod, t in _next, pkg.loaded do
		if _type(t) == 'table' then
			for k, v in _next, t do
				if v == fn and _type(k) == 'string' then
					return mod == '_G' and k or mod .. '.' .. k
				end
			end
		end
	end
end
-- For argerr: the name of the outermost of the prelude frames on top, from its call site, else its
-- global name. The 2nd result is how it was called, 'method' when its self isn't counted
function argsite()
	local list, i = levels()
	local function isprelude(fr)
		return fr and fr.fn ~= nil and fn_info(fr.fn) == nil
	end
	while isprelude(list[i + 1]) do
		i = i + 1
		-- argerror called a prelude function for a builtin: name the builtin
		if list[i].fn == argerror then
			i = i + 1
			break
		end
		-- a library function called from the prelude, like from C: luaL_argerror names it by its global name
		if isprelude(list[i + 1]) and list[i + 1].fn ~= argerror then
			local g = globalname(list[i].fn)
			if g then
				return g
			end
		end
	end
	local name, what = callname(list, i)
	return name or globalname(list[i].fn), what
end

-- The args the wasm builtins that call argerror take, one letter each: s string (a number turns into one),
-- i integer (a number string turns into a number, a float with an integer value into an integer),
-- n number (a number string turns into a float), t table, T table or string, m nil or table, f function, v anything but no arg,
-- b integer in 0..255. ? after a letter lets that arg be nil, * after the last one makes it every arg from there on.
-- Args past the letters stay as they are
local math_max <const>, math_min <const>, table_insert <const> = math.max, math.min, table.insert
local argspecs <const> = {
	[_rawget] = 't', [rawset] = 't', [rawlen] = 'T', [_next] = 't', [_select] = 'i',
	[string_byte] = 'si?i?', [string_sub] = 'si?i?', [table_unpack] = 'ti?i?', [string_char] = 'b*',
	[_setmetatable] = 'tm', [_assert] = 'v', [debug_setmetatable] = 'vm', [math.log] = 'nn?', [math.atan] = 'nn?', [_type] = 'v',
	[_pcall] = 'v', [co_create] = 'f', [math_max] = 'v', [math_min] = 'v',
}
for _, k in _next, { 'abs', 'ceil', 'floor', 'sqrt', 'sin', 'cos', 'tan', 'asin', 'acos', 'exp' } do
	argspecs[math[k]] = 'n'
end
for fn, spec in _next, argspecs do
	local list = {}
	for c, opt in string.gmatch(spec, '(%a)([%?%*]?)') do
		list[#list+1] = { c, opt == '?' }
		list.rep = opt == '*'
	end
	argspecs[fn] = list
end
-- table.unpack for what its wasm code leaves to argerror: a table with a metatable,
-- where # & indexing use metamethods, or a range too long for the stack
local unpackmeta <const> = function(t, i, j)
	i = i == nil and 1 or checkint(i, 2, 'unpack', 3)
	j = j == nil and #t or checkint(j, 3, 'unpack', 3)
	if i > j then
		return
	end
	if not ult(j - i, 1000000) then
		_error("too many results to unpack")
	end
	local out = {}
	for k = 0, j - i do
		out[k + 1] = t[i + k]
	end
	return table_unpack(out, 1, j - i + 1)
end
-- Called by a builtin with its args when one is one it can't use (see frame.badargs & microbc's ArgErr).
-- Converts them like C Lua does & calls the builtin again, or raises C Lua's error
function argerror(...)
	-- the builtin, the frame under this one. Frame 0 is _frame's
	local fn = _frame(nil, 2)
	local n = _select('#', ...)
	-- assert(v, ...) of a false v
	if fn == _assert and n > 0 then
		if n == 1 then
			return _error('assertion failed!', 3)
		end
		return _error((_select(2, ...)), 3)
	end
	local spec = argspecs[fn]
	local args = { ... }
	-- like ltablib.c's checktab: anything with __index & __len in its metatable can be unpacked
	if fn == table_unpack and _type(args[1]) ~= 'table' then
		local mt = debug_getmetatable(args[1])
		if _type(mt) == 'table' and _rawget(mt, '__index') ~= nil and _rawget(mt, '__len') ~= nil then
			return unpackmeta(...)
		end
	end
	-- not a tail call, so where & argsite see argerror under it
	if fn == table_insert then
		tinsert(...)
		return
	end
	local changed = false
	local cnt = spec and #spec or 0
	if cnt > 0 and spec.rep and n > cnt then
		cnt = n
	end
	for i = 1, cnt do
		local sp = spec[i] or spec[#spec]
		local v, msg = argconv(sp[1], sp[2], args[i], i > n)
		if msg then
			-- like luaL_argerror: a method's self isn't counted
			local list, off = levels()
			local name, what = callname(list, off + 1)
			local argn = i
			if what == 'method' then
				argn = i - 1
				if argn == 0 then
					return _error("calling '" .. name .. "' on bad self (" .. msg .. ')', 3)
				end
			end
			return _error('bad argument #' .. argn .. " to '" .. (name or globalname(fn) or '?') .. "' (" .. msg .. ')', 3)
		end
		changed = changed or v ~= args[i] or math_type(v) ~= math_type(args[i])
		args[i] = v
	end
	if not changed then
		if fn == table_unpack then
			return unpackmeta(...)
		end
		if fn == _next then
			return _error("invalid key to 'next'", 3)
		end
		if fn == math_max then
			return mathmax(...)
		end
		if fn == math_min then
			return mathmin(...)
		end
		if fn == _setmetatable then
			return _error('cannot change a protected metatable', 3)
		end
		if fn == _rawset then
			return _error('table index is ' .. (args[2] == nil and 'nil' or 'NaN'), 3)
		end
		return _error("bad argument to '" .. (globalname(fn) or '?') .. "'", 3)
	end
	return fn(table_unpack(args, 1, n))
end
_luwa.seterrfns(rterror, callerror, tbcunwind, argerror, idxerror, inext)

-- How a traceback names list[i], like 5.5: call site name, main chunk, global name, then where it's defined
local funcdesc <const> = function(list, i, info)
	local name, what = callname(list, i)
	if name then
		return what .. " '" .. name .. "'"
	elseif info and info.what == 'main' then
		return 'main chunk'
	end
	local g = globalname(list[i].fn)
	if g then
		return "function '" .. g .. "'"
	elseif info then
		return 'function <' .. info.short_src .. ':' .. info.linedefined .. '>'
	end
	return '?'
end

function debug.traceback(co, msg, level)
	if _type(co) ~= 'thread' then
		co, msg, level = nil, co, msg
	end
	if msg ~= nil and _type(msg) ~= 'string' and _type(msg) ~= 'number' then
		return msg
	end
	local list, off = threadlevels(co)
	if off > 1 then
		level = level or 1
	else
		level = level or 0
	end
	-- lines, a run of frames without info (builtins & prelude) makes 1 [C] line
	local lines = {}
	local i = off + level
	while list[i] do
		local fr = list[i]
		local info = fn_info(fr.fn)
		if info then
			local cl = currentline(info, fr.pc)
			lines[#lines+1] = info.short_src .. ':' .. (cl > 0 and cl .. ':' or '') .. ' in ' .. funcdesc(list, i, info)
			if fr.extra & TAILBIT ~= 0 then
				lines[#lines+1] = '(...tail calls...)'
			end
			i = i + 1
		elseif fr.fn == nil then
			i = i + 1
		else
			-- name the run by how its bottom frame was called, else its first global function from the bottom.
			-- Runtime error helpers are hidden
			local j, hide, desc = i, false, nil
			while list[j] and list[j].fn ~= nil and not fn_info(list[j].fn) do
				if list[j].fn == rterror or list[j].fn == callerror then
					hide = true
				end
				j = j + 1
			end
			local name, what = callname(list, j - 1)
			if name then
				desc = what .. " '" .. name .. "'"
			end
			for k = j - 1, i, -1 do
				local g = not desc and globalname(list[k].fn)
				if g then
					desc = "function '" .. g .. "'"
					break
				end
			end
			if not hide then
				lines[#lines+1] = '[C]: in ' .. (desc or '?')
			end
			i = j
		end
	end
	-- like C Lua, long tracebacks keep the first 10 & last 11 levels
	local out = { msg ~= nil and msg .. '\nstack traceback:' or 'stack traceback:' }
	for k = 1, #lines do
		if #lines > 22 and k == 11 then
			out[#out+1] = '\n\t...\t(skipping ' .. (#lines - 21) .. ' levels)'
		end
		if #lines <= 22 or k <= 10 or k > #lines - 11 then
			out[#out+1] = '\n\t' .. lines[k]
		end
	end
	return table_concat(out)
end

local upval <const> = _luwa.upval
function debug.getinfo(co, f, what)
	if _type(co) ~= 'thread' then
		co, f, what = nil, co, f
	end
	local argn = co and 2 or 1
	what = what or 'flnSrtu'
	if _type(what) ~= 'string' or string_find(what, '[^SlnrutfL]') then
		_error("bad argument #" .. (argn + 1) .. " to 'getinfo' (invalid option)")
	end
	local fn, list, i
	if _type(f) == 'function' then
		fn = f
	elseif math_type(f) == 'integer' or (_type(f) == 'number' and tointeger(f)) then
		local off
		list, off = threadlevels(co)
		i = off + tointeger(f)
		if f < 0 or not list[i] then
			return nil
		end
		fn = list[i].fn
	else
		_error("bad argument #" .. argn .. " to 'getinfo' (function or level expected)")
	end
	local info = fn_info(fn)
	local t = {}
	if string_find(what, 'S', 1, true) then
		if info then
			t.source, t.short_src, t.what = info.source, info.short_src, info.what
			t.linedefined, t.lastlinedefined = info.linedefined, info.lastlinedefined
		else
			t.source, t.short_src, t.what = '=[C]', '[C]', 'C'
			t.linedefined, t.lastlinedefined = -1, -1
		end
	end
	if string_find(what, 'l', 1, true) then
		t.currentline = list and info and currentline(info, list[i].pc) or -1
	end
	if string_find(what, 'u', 1, true) then
		if info then
			t.nups = info.nups
		elseif _luwa.objid(fn) > preludeid then
			t.nups = _select(6, _luwa.fn_get(fn, 0))
		else
			t.nups = 0
		end
		t.nparams = info and info.nparams or 0
		t.isvararg = not info or info.isvararg
	end
	if string_find(what, 'n', 1, true) then
		if list then
			t.name, t.namewhat = callname(list, i)
		else
			t.namewhat = ''
		end
	end
	if string_find(what, 'r', 1, true) then
		local x = list and list[i].hooked and hookxfer
		t.ftransfer, t.ntransfer = x and x[1] or 0, x and x[2] or 0
	end
	if string_find(what, 't', 1, true) then
		local extra = list and list[i].extra or 0
		t.istailcall = extra & TAILBIT ~= 0
		t.extraargs = extra & 0xffff
	end
	if string_find(what, 'f', 1, true) then
		t.func = fn
	end
	if string_find(what, 'L', 1, true) and info then
		local al, li = {}, info.lines
		for k = 2, #li, 2 do
			al[li[k]] = true
		end
		t.activelines = al
	end
	return t
end

local slot <const> = _luwa.slot
-- Name & stack slot of frame fr's nth local in scope at its pc, or for n < 0 its -nth vararg.
-- Past the locals in scope, temporaries like C Lua's
local frlocal <const> = function(fr, n)
	if n < 0 then
		-- only vararg Lua functions have varargs, extra args to others are dropped
		local info = fn_info(fr.fn)
		if fr.base and info and info.isvararg and -n <= fr.lo - fr.dd then
			return '(vararg)', fr.base + fr.dd - n - 1
		end
		return nil
	end
	local info = fn_info(fr.fn)
	local lv = info and info.locvars
	local k = 0
	if lv then
		-- pc is after the frame's current op
		local pc = fr.pc
		for i = 1, #lv do
			local v = lv[i]
			if v[4] < pc and pc <= v[5] then
				k = k + 1
				if k == n then
					-- '(vararg table)' has no slot
					return v[1], v[3] >= 0 and fr.base + (v[2] and 0 or fr.lo) + v[3] or nil
				end
			end
		end
	end
	if not fr.base or n < 1 then
		return nil
	end
	local i
	local x = fr.hooked and hookxfer
	if x and n >= x[1] and n < x[1] + x[2] then
		-- the values a call or return hook is about
		i = x[3] + n - x[1]
	elseif info and info.stripped then
		-- no names, so C Lua's registers from the first: params, locals, then the operand stack
		local np, regs = info.nparams, info.regs or {}
		local nl = #regs
		if n <= np then
			i = fr.base + n - 1
		elseif n <= np + nl then
			i = fr.base + fr.lo + regs[n - np]
		else
			i = fr.base + fr.fs + n - np - nl - 1
		end
	elseif info then
		-- C Lua's registers past the locals in scope: the operand stack
		i = fr.base + fr.fs + n - k - 1
	elseif n <= fr.lo or n > fr.fs then
		-- builtins & prelude functions stand in for C functions: their args, then their operand stack
		i = fr.base + n - 1
	else
		return nil
	end
	-- below the function the frame called
	if not fr.top or i < fr.top then
		return info and '(temporary)' or '(C temporary)', i
	elseif info and fr.hooked and n - k <= fr.fs - fr.lo then
		-- a hook sees all of a Lua function's registers in C Lua, as many as it has local slots here
		return '(temporary)', nil
	end
end
-- Frame of co at level, for getlocal & setlocal
local localframe <const> = function(fname, co, level)
	local argn = co and 2 or 1
	local lv = tointeger(level)
	if not lv then
		_error("bad argument #" .. argn .. " to '" .. fname .. "' (number expected, got " .. _type(level) .. ")")
	end
	-- off counts getlocal as level 0, this function is between them
	local list, off = threadlevels(co)
	if off > 1 then
		off = off + 1
	end
	local fr = lv >= 0 and list[off + lv]
	if not fr then
		_error("bad argument #" .. argn .. " to '" .. fname .. "' (level out of range)")
	end
	return fr
end
-- Takes varargs, so at level 0 its temporaries are only its args
function debug.getlocal(...)
	local co, level, n = ...
	if _type(co) ~= 'thread' then
		co, level, n = nil, co, level
	end
	n = tointeger(n)
	if _type(level) == 'function' then
		-- the nth param's name
		local info = fn_info(level)
		local v = info and info.locvars and info.locvars[n]
		if v and v[2] and v[4] == 0 then
			return v[1]
		end
		return nil
	end
	local name, i = frlocal(localframe('getlocal', co, level), n)
	if i then
		return name, slot(co, i)
	elseif name then
		return name, nil
	end
end
function debug.setlocal(co, level, n, v)
	if _type(co) ~= 'thread' then
		co, level, n, v = nil, co, level, n
	end
	local name, i = frlocal(localframe('setlocal', co, level), tointeger(n))
	if name then
		slot(co, i, 1, v)
		return name
	end
end

-- Source name to show in messages, like C Lua's luaO_chunkid
-- Lexing errors from _luwa.lexgen, by code
local lexerrors <const> = {
	'invalid escape sequence', 'hexadecimal digit expected', 'decimal escape too large',
	"missing '{' in \\u{xxxx}", 'UTF-8 value too large', "missing '}' in \\u{xxxx}",
	'unfinished string', 'unfinished long string', 'unfinished long comment',
	'unexpected symbol', 'invalid long string delimiter', 'malformed number',
}
-- C Lua's message for a lexing error. The token's text is src[s+1, e], or <eof> when e is -1.
-- The line counts line ends before the text's last char
local lexerror <const> = function(chunk, src, code, s, e)
	local stop = e < 0 and #src or e - 1
	local line, i = 1, 1
	while i <= stop do
		local c = string_byte(src, i)
		if c == 10 or c == 13 then
			line = line + 1
			-- \r\n & \n\r are one line end
			if string_byte(src, i + 1) == 23 - c then
				i = i + 1
			end
		end
		i = i + 1
	end
	local near = '<eof>'
	if e >= 0 then
		local txt = string_sub(src, s + 1, e)
		local c = string_byte(txt)
		if code == 10 and (c < 32 or c >= 127) then
			txt = '<\\' .. c .. '>'
		end
		near = "'" .. txt .. "'"
	end
	return chunk .. ':' .. line .. ': ' .. lexerrors[code] .. ' near ' .. near
end
local chunkid <const> = function(src)
	local c = string_byte(src)
	if c == 61 then -- =name
		return string_sub(src, 2, 60)
	elseif c == 64 then -- @file
		return #src <= 60 and string_sub(src, 2) or '...' .. string_sub(src, -56)
	end
	local nl = string_find(src, '\n', 1, true)
	if not nl and #src < 45 then
		return '[string "' .. src .. '"]'
	end
	local l = string_sub(src, 1, nl and nl - 1 or #src)
	if #l > 45 then
		l = string_sub(l, 1, 45)
	end
	return '[string "' .. l .. '..."]'
end

-- In a function with a named vararg table t, ... reads t[1..t.n]. The compiler emits calls to this
local vargunpack <const> = function(t)
	local n = _rawget(t, 'n')
	if math_type(n) ~= 'integer' or n < 0 or n > 0x3fffffff then
		_error("vararg table has no proper 'n'", 2)
	end
	return table_unpack(t, 1, n)
end

-- Token text for compile errors, by the lexer's token bytes (lex.lua)
local toknames <const> = { [0] = '<eof>', [64] = '<name>', [128] = '<string>', [192] = '<number>',
	'and', 'break', 'do', 'else', 'elseif', 'end', 'false', 'for', 'function', 'goto', 'if', 'in', 'local',
	'nil', 'not', 'or', 'repeat', 'return', 'then', 'true', 'until', 'while',
	'+', '-', '*', '/', '%', '^', '#', '&', '~', '|', '<<', '>>', '//', '==', '~=', '<', '>', '<=', '>=', '=',
	'(', ')', '{', '}', '[', ']', '::', ';', ':', ',', '.', '..', '...',
}
local tokstr <const> = function(t)
	local s = toknames[t]
	if t == 0 or t >= 64 then
		return s
	end
	return "'" .. s .. "'"
end
-- Messages of compile errors from _luwa.compile, by code (see lcode.lua). arg & arg2 are names, n a line
local semerrors <const> = {
	[10] = function(a) return "attempt to assign to const variable '" .. a .. "'" end,
	[11] = function(a) return "variable '" .. a .. "' not declared" end,
	[12] = function(a) return "_ENV is global when accessing variable '" .. a .. "'" end,
	[13] = function(a) return "unknown attribute '" .. a .. "'" end,
	[14] = function() return 'multiple to-be-closed variables in local list' end,
	[15] = function() return 'global variables cannot be to-be-closed' end,
	[16] = function(a, a2, n) return "label '" .. a .. "' already defined on line " .. n end,
	[17] = function() return 'break outside of loop' end,
	[18] = function(a, a2, n) return "no visible label '" .. a .. "' for <goto> at line " .. n end,
	[19] = function(a, a2, n) return '<goto ' .. a .. '> at line ' .. n .. " jumps into the scope of '" .. a2 .. "'" end,
	[20] = function() return "cannot use '...' outside a vararg function" end,
}
-- by the limit kind, see lcode.lua
local limitnames <const> = { 'registers (limit is 255)', 'local variables (limit is 200)', 'upvalues (limit is 255)', 'returns (limit is 255)' }
-- What a syntax error of code 7 says is expected, by its n
local expectwhat <const> = { 'function arguments', "'=' or 'in'", "<name> or '...'" }
local compileerror <const> = function(chunk, src, code, line, s, e, tok, n, n2, arg, arg2)
	if code == 4 then
		return lexerror(chunk, src, n, s, e)
	elseif code == 21 then
		return 'C stack overflow'
	end
	local msg
	if code >= 10 then
		msg = semerrors[code](arg, arg2, n)
	else
		local near = e < 0 and '<eof>' or "'" .. string_sub(src, s + 1, e) .. "'"
		if code == 1 or (code == 3 and n == line) then
			msg = tokstr(tok) .. ' expected near ' .. near
		elseif code == 3 then
			msg = tokstr(tok) .. ' expected (to close ' .. tokstr(n2) .. ' at line ' .. n .. ') near ' .. near
		elseif code == 2 then
			msg = 'unexpected symbol near ' .. near
		elseif code == 6 then
			msg = 'too many ' .. limitnames[n] .. ' in ' ..
				(n2 == 0 and 'main function' or 'function at line ' .. n2) .. ' near ' .. near
		elseif code == 7 then
			msg = expectwhat[n] .. ' expected near ' .. near
		else
			msg = 'syntax error near ' .. near
		end
	end
	return chunk .. ':' .. line .. ': ' .. msg
end

local fn_set_frees <const>, vec_new <const> = _luwa.fn_set_frees, _luwa.vec_new

-- Binary chunks from string.dump: C Lua's header, the upvalue count, then the function as a value.
-- A value is a tag byte & its data.
-- A string, table or function gets a number when first written, a ref (tag 6) to that number repeats it.
-- Counts, lengths & refs are varints: 7 bits a byte, low first, the top bit set on all but the last
local string_pack <const> = string.pack
local fn_get <const>, fn_new <const> = _luwa.fn_get, _luwa.fn_new
local fn_set_bc <const>, fn_set_consts <const>, fn_set_info <const> = _luwa.fn_set_bc, _luwa.fn_set_consts, _luwa.fn_set_info
local fn_set_localc <const>, fn_set_paramc <const>, fn_set_isdotdotdot <const> = _luwa.fn_set_localc, _luwa.fn_set_paramc, _luwa.fn_set_isdotdotdot
local dumphead <const> = string_pack('c4BBc6BiBI4BjBn', '\27Lua', 0x55, 0, '\x19\x93\r\n\x1a\n',
	4, -0x5678, 4, 0x12345678, 8, -0x5678, 8, -370.5)
-- Prelude functions the compiler puts in consts, written as tags 10, 11 & 12
local dumphelpers <const> = { tbcpush, tbcclose, vargunpack }
local varint <const> = function(n)
	local b = {}
	while n >= 128 do
		b[#b+1] = (n & 127) | 128
		n = n >> 7
	end
	b[#b+1] = n
	return string_char(table_unpack(b))
end
-- Tags: 0 nil, 1 false, 2 true, 3 integer >= 0 as a varint, 9 negative integer, 4 float, 5 string,
-- 6 ref, 7 table, 8 function. A table is a count n, values 1..n, then its other key, value pairs
-- ended by a nil key. A function is localc, paramc, whether it takes ..., its bytecode,
-- const count, consts & info table
local function dumpval(st, v)
	local out = st.out
	if v == nil then
		out[#out+1] = '\0'
	elseif v == false then
		out[#out+1] = '\1'
	elseif v == true then
		out[#out+1] = '\2'
	elseif math_type(v) == 'integer' then
		out[#out+1] = v >= 0 and '\3' .. varint(v) or string_pack('<Bj', 9, v)
	elseif math_type(v) == 'float' then
		out[#out+1] = string_pack('<Bn', 4, v)
	else
		local id = st.seen[v]
		if id then
			out[#out+1] = '\6' .. varint(id)
			return
		end
		for k = 1, 3 do
			if v == dumphelpers[k] then
				out[#out+1] = string_char(9 + k)
				return
			end
		end
		local ty = _type(v)
		st.n = st.n + 1
		st.seen[v] = st.n
		if ty == 'string' then
			out[#out+1] = '\5' .. varint(#v) .. v
		elseif ty == 'table' then
			local n = 0
			while _rawget(v, n + 1) ~= nil do
				n = n + 1
			end
			out[#out+1] = '\7' .. varint(n)
			for i = 1, n do
				dumpval(st, _rawget(v, i))
			end
			for k, x in _next, v do
				if not (math_type(k) == 'integer' and k >= 1 and k <= n) then
					dumpval(st, k)
					dumpval(st, x)
				end
			end
			out[#out+1] = '\0'
		elseif ty == 'function' then
			local bc, nk, localc, paramc, vararg = fn_get(v, 0)
			out[#out+1] = '\8' .. varint(localc) .. varint(paramc) .. (vararg and '\1' or '\0')
			dumpval(st, bc)
			out[#out+1] = varint(nk)
			for i = 1, nk do
				dumpval(st, fn_get(v, i))
			end
			local info = fn_info(v)
			if st.strip and info then
				-- like C Lua's stripped functions: no source, lines or names
				local ups = {}
				for i = 1, info.nups do
					ups[i] = '(no name)'
				end
				-- the locals' slots in the order they're declared, which debug.getlocal numbers them by
				local regs = {}
				local lvs = info.locvars
				for i = 1, #lvs do
					local lv = lvs[i]
					if not lv[2] and lv[3] >= 0 then
						regs[#regs+1] = lv[3]
					end
				end
				info = { stripped = true, source = '=?', short_src = '?', what = info.what, linedefined = info.linedefined,
					lastlinedefined = info.lastlinedefined, lines = {}, names = {}, nparams = info.nparams,
					isvararg = info.isvararg, nups = info.nups, upnames = ups, locvars = {}, regs = regs }
			end
			dumpval(st, info)
		else
			_error('unable to dump given function')
		end
	end
end
function string.dump(f, strip)
	if _type(f) ~= 'function' then
		_error("bad argument #1 to 'dump' (function expected, got " .. (f == nil and 'no value' or _type(f)) .. ")")
	end
	if _type(fn_info(f)) ~= 'table' then
		_error('unable to dump given function')
	end
	local _, _, _, _, _, nfree = fn_get(f, 0)
	local st = { out = { dumphead, varint(nfree) }, seen = {}, n = 0, strip = strip }
	dumpval(st, f)
	return table_concat(st.out)
end

-- Raised when a binary chunk ends early
local truncated <const> = {}
-- The function in binary chunk s & its upvalue count
local undump <const> = function(s)
	local pos, refs <const> = #dumphead + 1, {}
	local need <const> = function(n)
		if pos + n - 1 > #s then
			_error(truncated)
		end
	end
	local u8 <const> = function()
		need(1)
		pos = pos + 1
		return string_byte(s, pos - 1)
	end
	local unpack <const> = function(fmt, n)
		need(n)
		local v
		v, pos = string_unpack(fmt, s, pos)
		return v
	end
	local uvar <const> = function()
		local n, sh = 0, 0
		while true do
			local b = u8()
			n = n | ((b & 127) << sh)
			if b < 128 then
				return n
			end
			sh = sh + 7
		end
	end
	local function val()
		local t = u8()
		if t <= 2 then
			if t == 0 then
				return nil
			end
			return t == 2
		elseif t == 3 then
			return uvar()
		elseif t == 9 then
			return unpack('<j', 8)
		elseif t == 4 then
			return unpack('<n', 8)
		elseif t == 5 then
			local n = uvar()
			need(n)
			local v = string_sub(s, pos, pos + n - 1)
			pos = pos + n
			refs[#refs+1] = v
			return v
		elseif t == 6 then
			local v = refs[uvar()]
			if v == nil then
				_error('bad ref')
			end
			return v
		elseif t == 7 then
			local tb = {}
			refs[#refs+1] = tb
			for i = 1, uvar() do
				_rawset(tb, i, val())
			end
			while true do
				local k = val()
				if k == nil then
					return tb
				end
				_rawset(tb, k, val())
			end
		elseif t == 8 then
			local fn = fn_new()
			refs[#refs+1] = fn
			fn_set_localc(fn, uvar())
			fn_set_paramc(fn, uvar())
			fn_set_isdotdotdot(fn, u8() == 1)
			local bc = val()
			if _type(bc) ~= 'string' then
				_error('bad bytecode')
			end
			fn_set_bc(fn, bc)
			local nk, ks = uvar(), {}
			for i = 1, nk do
				ks[i] = val()
			end
			fn_set_consts(fn, vec_new(table_unpack(ks, 1, nk)))
			fn_set_info(fn, val())
			return fn
		elseif t >= 10 and t <= 12 then
			return dumphelpers[t - 9]
		end
		_error('bad tag')
	end
	local nfree = uvar()
	local fn = val()
	if _type(fn) ~= 'function' or pos ~= #s + 1 then
		_error('bad chunk')
	end
	return fn, nfree
end
-- load of binary chunk s. Its first upvalue is env
local loadbinary <const> = function(s, name, env)
	local short = chunkid(name)
	if string_sub(s, 1, #dumphead) ~= dumphead then
		if #s < #dumphead and string_sub(dumphead, 1, #s) == s then
			return nil, short .. ': bad binary format (truncated chunk)'
		end
		return nil, short .. ': bad binary format (bad header)'
	end
	local ok, fn, nfree = _pcall(undump, s)
	if not ok then
		return nil, short .. ': bad binary format (' .. (fn == truncated and 'truncated chunk' or 'bad chunk') .. ')'
	end
	fn_set_frees(fn, nfree)
	if nfree > 0 then
		upval(fn, 1, 1, env)
	end
	return fn
end

local _load <const> = function(src, name, mode, env)
	if name == nil then
		name = _type(src) == 'string' and src or '=(load)'
	elseif _type(name) == 'number' then
		name = _tostring(name)
	elseif _type(name) ~= 'string' then
		_error("bad argument #2 to 'load' (string expected, got " .. _type(name) .. ")")
	end
	if _type(src) == 'function' then
		-- a function giving pieces until nil or ''. Its errors are load's error message
		local parts = {}
		while true do
			local ok, piece = _pcall(src)
			if not ok then
				return nil, piece
			elseif piece == nil or piece == '' then
				break
			elseif _type(piece) ~= 'string' then
				return nil, _select(2, _pcall(rtraise, 'reader function must return a string'))
			end
			parts[#parts + 1] = piece
		end
		src = table_concat(parts)
	end
	local binary = _type(src) == 'string' and string_byte(src) == 27
	if mode ~= nil and not string_find(mode, binary and 'b' or 't', 1, true) then
		return nil, 'attempt to load a ' .. (binary and 'binary' or 'text') .. " chunk (mode is '" .. mode .. "')"
	end
	if binary then
		return loadbinary(src, name, env)
	end
	local short = chunkid(name)
	local fn, code, line, s, e, tok, n, n2, arg, arg2 = _luwa.compile(src, name, short, tbcpush, tbcclose, vargunpack)
	if not fn then
		return nil, compileerror(short, src, code, line, s, e, tok, n, n2, arg, arg2)
	end
	-- _ENV is the chunk's upvalue 1
	fn_set_frees(fn, 1)
	upval(fn, 1, 1, env)
	return fn
end
-- load(s, name, mode, nil) gives nil as env, load(s, name, mode) gives _ENV
-- Lua code can't load with mode B, fixed buffers are for C
local checkloadmode <const> = function(mode, n, fname)
	if _type(mode) == 'string' and string_find(mode, 'B', 1, true) then
		argerr(n, fname, 'invalid mode')
	end
end
function load(src, name, mode, ...)
	checkloadmode(mode, 3, 'load')
	local env = ...
	if _select('#', ...) == 0 then
		env = _ENV
	end
	return _load(src, name, mode, env)
end
local _loadfile <const> = function(fname, mode, env)
	checkloadmode(mode, 2, 'loadfile')
	local file, err
	if fname == nil then
		file = io_in
	else
		file, err = io_open(fname)
		if not file then
			return nil, 'cannot open ' .. err
		end
	end
	local src, rerr = file:read('a')
	if fname ~= nil then
		file:close()
	end
	if not src then
		return nil, 'cannot read ' .. (fname or 'stdin') .. ': ' .. rerr
	end
	-- skip a UTF-8 byte order mark
	if string_sub(src, 1, 3) == '\xEF\xBB\xBF' then
		src = string_sub(src, 4)
	end
	-- skip a first line starting with #, like a #! line. As a comment, so line numbers stay the same.
	-- A binary chunk can follow it, then the line is cut
	if string_byte(src, 1) == 35 then
		local nl = string_find(src, '\n', 1, true)
		if nl and string_byte(src, nl + 1) == 27 then
			src = string_sub(src, nl + 1)
		else
			src = '--' .. src
		end
	end
	return _load(src, fname and '@' .. fname or '=stdin', mode, env)
end
-- loadfile(f, mode, nil) gives nil as env, loadfile(f, mode) gives _ENV
function loadfile(fname, mode, ...)
	local env = ...
	if _select('#', ...) == 0 then
		env = _ENV
	end
	return _loadfile(fname, mode, env)
end
function dofile(fname)
	local f = _assert(_loadfile(fname, nil, _ENV))
	return f()
end

package.path = os.getenv('LUA_PATH') or './?.lua;./?/init.lua'
package.cpath = ''
local loaded <const> = package.loaded
local preload <const> = {}
package.preload = preload
-- First file name from path's templates that can be opened, with sep in name as rep
local searchpath <const> = function(name, path, sep, rep)
	if sep ~= '' then
		name = string_gsub(name, string_gsub(sep, '%p', '%%%0'), (string_gsub(rep, '%%', '%%%%')))
	end
	path = string_gsub(path, '%?', (string_gsub(name, '%%', '%%%%')))
	local i = 1
	while true do
		local j = string_find(path, ';', i, true)
		local fname = string_sub(path, i, j and j - 1)
		local f = io_open(fname)
		if f then
			f:close()
			return fname
		end
		if not j then break end
		i = j + 1
	end
	return nil, "no file '" .. string_gsub(path, ';', "'\n\tno file '") .. "'"
end
function package.searchpath(name, path, sep, rep)
	name = checkstr(name, 1, 'searchpath', 4)
	path = checkstr(path, 2, 'searchpath', 4)
	if sep == nil then sep = '.' else sep = checkstr(sep, 3, 'searchpath', 4) end
	if rep == nil then rep = '/' else rep = checkstr(rep, 4, 'searchpath', 4) end
	return searchpath(name, path, sep, rep)
end
package_searchpath = package.searchpath
local findfile <const> = function(name, pname)
	local path = pkg[pname]
	local ty = _type(path)
	if ty ~= 'string' and ty ~= 'number' then
		_error("'package." .. pname .. "' must be a string")
	end
	return searchpath(name, path .. '', '.', '/')
end
local searcher_C <const> = function(name)
	local fname, err = findfile(name, 'cpath')
	if not fname then
		return err
	end
	_error("error loading module '" .. name .. "' from file '" .. fname .. "':\n\tdynamic libraries not enabled")
end
local searchers = {
	function(name)
		local pre = preload[name]
		if pre == nil then
			return "no field package.preload['" .. name .. "']"
		end
		return pre, ':preload:'
	end,
	function(name)
		local fname, err = findfile(name, 'path')
		if not fname then
			return err
		end
		local f, err = _loadfile(fname, nil, _ENV)
		if not f then
			_error("error loading module '" .. name .. "' from file '" .. fname .. "':\n\t" .. err)
		end
		return f, fname
	end,
	searcher_C,
	function(name)
		local dot = string_find(name, '.', 1, true)
		if not dot then
			return
		end
		return searcher_C(string_sub(name, 1, dot - 1))
	end,
}
package.searchers = searchers
local function _require(modname)
	modname = checkstr(modname, 1, 'require', 1)
	local lded = loaded[modname]
	if lded then
		return lded
	end
	local srch = pkg.searchers
	if _type(srch) ~= 'table' then
		_error("'package.searchers' must be a table")
	end
	local msg = {}
	local i = 1
	while true do
		local s = _rawget(srch, i)
		if s == nil then
			_error("module '" .. modname .. "' not found:\n\t" .. table_concat(msg, '\n\t'))
		end
		local f, p = s(modname)
		if _type(f) == 'function' then
			local ret = f(modname, p)
			if ret ~= nil then
				loaded[modname] = ret
			end
			if loaded[modname] == nil then
				loaded[modname] = true
			end
			return loaded[modname], p
		elseif _type(f) == 'string' or _type(f) == 'number' then
			msg[#msg + 1] = f
		end
		i = i + 1
	end
end
require = _require

-- A light userdata for an upvalue, the same one for the same variable. Made from upvalid's integer ids
local upvalid <const> = _luwa.upvalid
local lightuds <const> = debug_setmetatable({}, { __mode = 'v' })
function debug.upvalueid(f, n)
	if _type(f) ~= 'function' then
		_error("bad argument #1 to 'upvalueid' (function expected, got " .. _type(f) .. ")")
	end
	local i = tointeger(n)
	if not i then
		_error("bad argument #2 to 'upvalueid' (number expected, got " .. _type(n) .. ")")
	end
	if i < 1 or i > 0x7fffffff then
		return nil
	end
	local id = upvalid(f, i)
	if id == nil then
		return nil
	end
	local u = lightuds[id]
	if not u then
		u = udnew(nil)
		lightuds[id] = u
		islight[u] = true
	end
	return u
end
-- Userdata here have no user values
function debug.getuservalue(u, n)
	if n ~= nil then
		checkint(n, 2, 'getuservalue', 2)
	end
	return nil
end
function debug.setuservalue(...)
	local u, v, n = ...
	local argc = _select('#', ...)
	if _type(u) ~= 'userdata' or islight[u] then
		_error("bad argument #1 to 'setuservalue' (userdata expected, got " .. argtypename(u, argc < 1) .. ')')
	end
	if argc < 2 then
		_error("bad argument #2 to 'setuservalue' (value expected)")
	end
	if n ~= nil then
		checkint(n, 3, 'setuservalue', argc)
	end
	return nil
end

-- Name of f's nth upvalue & whether it has one. Builtins & prelude functions name them ''
local upname <const> = function(fname, f, n)
	if _type(f) ~= 'function' then
		_error("bad argument #1 to '" .. fname .. "' (function expected, got " .. (f == nil and 'no value' or _type(f)) .. ")")
	end
	local i = tointeger(n)
	if not i then
		_error("bad argument #2 to '" .. fname .. "' (number expected, got " .. (n == nil and 'no value' or _type(n)) .. ")")
	end
	if i < 1 or i > 0x7fffffff then
		return nil
	end
	local info = fn_info(f)
	if not upvalid(f, i) then
		return nil
	end
	return info and info.upnames[i] or '', i
end
function debug.getupvalue(f, n)
	local name, i = upname('getupvalue', f, n)
	if name then
		return name, upval(f, i)
	end
end
function debug.setupvalue(f, n, ...)
	if _select('#', ...) == 0 then
		_error("bad argument #3 to 'setupvalue' (value expected)")
	end
	local name, i = upname('setupvalue', f, n)
	if name then
		upval(f, i, 1, (...))
		return name
	end
end
function debug.upvaluejoin(f1, n1, f2, n2)
	local a, i = upname('upvaluejoin', f1, n1)
	_assert(a, "bad argument #2 to 'upvaluejoin' (invalid upvalue index)")
	local b, j = upname('upvaluejoin', f2, n2)
	_assert(b, "bad argument #4 to 'upvaluejoin' (invalid upvalue index)")
	_assert(fn_info(f1), "bad argument #1 to 'upvaluejoin' (Lua function expected)")
	_assert(fn_info(f2), "bad argument #3 to 'upvaluejoin' (Lua function expected)")
	upval(f1, i, 2, f2, j)
end

local registry <const> = {}
function debug.getregistry()
	return registry
end

-- Debug hooks. hooks[co] is coro co's hook function, its mask & count are kept in co, see _luwa.hook.
-- A coro with a mask runs in vm's hookeval, which calls hookrun(events) before an op with events due (vm's hookstep):
-- bits 1 call, 2 return, 4 line, 8 count, & 16 with return when the op returns the varargs
do
	local hookset <const> = _luwa.hook
	local HCALL <const> = 1
	local HRET <const> = 2
	local HLINE <const> = 4
	local HCOUNT <const> = 8
	local HVRET <const> = 16
	local hooks <const> = debug_setmetatable({}, { __mode = 'k' })
	registry._HOOKKEY = hooks
	-- where each coro's last line check was: { frame count, pc, function }
	local hookpos <const> = debug_setmetatable({}, { __mode = 'k' })
	-- Helpers that compiled code & runtime errors call: calls C Lua doesn't make, so no events
	local hidden <const> = { [tbcpush] = true, [tbcclose] = true, [tbcunwind] = true, [rterror] = true,
		[callerror] = true, [argerror] = true, [idxerror] = true, [vargunpack] = true }
	-- Line of the op at pc, -1 if unknown
	local opline <const> = function(info, pc)
		return currentline(info, pc + 1)
	end
	function hookrun(ev)
		local co = co_running()
		if hooks[co] then
			-- frame 0 is _frame's, 1 this one's, 2 the hooked frame. Its stack ends under this function
			local _, _, _, hbase = _frame(nil, 1)
			local fn, pc, ty, base, dd, lo, extra, fs = _frame(nil, 2)
			local info = fn_info(fn)
			-- Builtins & prelude functions stand in for C functions: their calls & returns show when Lua code called them
			local shown = info
			if not info and not hidden[fn] then
				-- the caller is under frames of outer calls in a call chain that haven't started
				local k, above = 3, ty
				while true do
					local cfn, cpc, cty = _frame(nil, k)
					if not cpc then
						-- the coro's first function
						shown = true
						break
					elseif above ~= CALLTY then
						-- the main init frame shows no function
						shown = cfn == nil or fn_info(cfn)
						break
					end
					above, k = cty, k + 1
				end
			end
			local oldx = hookxfer
			local h = hooks[co]
			if ev & HCALL ~= 0 and shown then
				hookxfer = { 1, info and info.nparams or lo, base }
				h(extra & TAILBIT ~= 0 and 'tail call' or 'call')
				hookxfer = oldx
			end
			-- each hook can change the hook, so the next event checks it again
			local m
			h, m = hooks[co], hookset(co)
			if h and ev & HCOUNT ~= 0 and m & HCOUNT ~= 0 then
				h('count')
			end
			h, m = hooks[co], hookset(co)
			if h and info and m & HLINE ~= 0 then
				-- like C Lua: a line event at a new line, or a jump back. The first check in a frame
				-- is at its first op, or after a call returned, the call being the op before pc
				local depth = fdepth()
				local pos = hookpos[co]
				local oldpc
				if pos and pos[1] == depth and pos[3] == fn then
					oldpc = pos[2]
				elseif pc == 0 then
					oldpc = 0
				else
					oldpc = pc - 1
				end
				if not pos then
					pos = {}
					hookpos[co] = pos
				end
				pos[1], pos[2], pos[3] = depth, pc, fn
				local line = opline(info, pc)
				if pc <= oldpc or line ~= opline(info, oldpc) then
					h('line', line >= 0 and line or nil)
				end
			end
			h, m = hooks[co], hookset(co)
			if h and ev & HRET ~= 0 and m & HRET ~= 0 and shown then
				-- after the locals in scope, as getlocal counts them (the frame's pc is made 1 more there too)
				local k = fs
				if info then
					k = 0
					local lv = info.locvars or {}
					for i = 1, #lv do
						if lv[i][4] < pc + 1 and pc + 1 <= lv[i][5] then
							k = k + 1
						end
					end
				end
				if ev & HVRET ~= 0 then
					hookxfer = { k + 1, lo - dd, base + dd }
				else
					hookxfer = { k + 1, hbase - 1 - base - fs, base + fs }
				end
				h('return')
				hookxfer = oldx
			end
		end
		-- the op this ran before goes next, without being checked again
		hookset(nil, -1)
	end

	function debug.sethook(...)
		local co, h, mask, count = ...
		local argn = 1
		if _type(co) == 'thread' then
			argn = 2
		else
			co, h, mask, count = co_running(), co, h, mask
		end
		local m = 0
		if h == nil then
			count = 0
		else
			if _type(mask) == 'number' then
				mask = _tostring(mask)
			elseif _type(mask) ~= 'string' then
				_error("bad argument #" .. (argn + 1) .. " to 'sethook' (string expected, got " ..
					(mask == nil and 'no value' or _type(mask)) .. ')')
			end
			if _type(h) ~= 'function' then
				_error("bad argument #" .. argn .. " to 'sethook' (function expected, got " .. _type(h) .. ')')
			end
			if count == nil then
				count = 0
			else
				count = tointeger(count)
				if not count then
					_error("bad argument #" .. (argn + 2) .. " to 'sethook' (number has no integer representation)")
				end
			end
			if string_find(mask, 'c', 1, true) then
				m = m | HCALL
			end
			if string_find(mask, 'r', 1, true) then
				m = m | HRET
			end
			if string_find(mask, 'l', 1, true) then
				m = m | HLINE
			end
			if count > 0 then
				m = m | HCOUNT
			end
		end
		hooks[co] = m ~= 0 and h or nil
		hookpos[co] = nil
		hookset(co, m, count, hookrun)
	end

	function debug.gethook(co)
		if _type(co) ~= 'thread' then
			co = co_running()
		end
		local h = hooks[co]
		if not h then
			return nil
		end
		local m, count = hookset(co)
		return h, (m & HCALL ~= 0 and 'c' or '') .. (m & HRET ~= 0 and 'r' or '') .. (m & HLINE ~= 0 and 'l' or ''), count
	end
end

function debug.debug()
	while true do
		stdout:write('lua_debug> ')
		local line = stdin:read('l')
		if line == nil or line == 'cont' then
			return
		end
		local f, err = _load(line, nil, nil, _ENV)
		if f then
			local ok, msg = _pcall(f)
			if not ok then
				stdout:write(_tostring(msg), '\n')
			end
		else
			stdout:write(_tostring(err), '\n')
		end
	end
end

preludeid = _luwa.objid({})

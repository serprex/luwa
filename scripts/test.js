#!/usr/bin/env node
import assert from "node:assert";
import mkrt from "../rt.js";

// rt.js echoes every op through console.log, so mute it while lua runs
const log = console.log;
function quiet(fn) {
  console.log = () => {};
  return fn().finally(() => {
    console.log = log;
  });
}

// [source, expected result]. Only the last returned value comes back.
// nil is null, strings are compared as text, big ints come back as BigInt
const cases = [
  // arithmetic
  ["return 1+2", 3],
  ["return 7 - 10", -3],
  ["return 2.5 * 2", 5],
  ["return 7 / 2", 3.5],
  ["return 7 // 2", 3],
  ["return -7 // 2", -4],
  ["return 7 % 3", 1],
  ["return -7 % 3", 2],
  ["return 3 % -2", -1],
  ["return 5.5 % 2", 1.5],
  ["return 2 ^ 10", 1024],
  ["return 1 + 0.5", 1.5],
  ["return 10 // 0.0", Infinity],
  ["return -5", -5],
  ["return -2.5", -2.5],
  // bit ops
  ["return 6 & 3", 2],
  ["return 6 | 3", 7],
  ["return 6 ~ 3", 5],
  ["return ~0", -1],
  ["return ~5.0", -6],
  ["return 1 << 4", 16],
  ["return 256 >> 4", 16],
  ["return 1 << 64", 0],
  ["return -1 >> 1", 0x7fffffffffffffffn],
  // types the JIT guesses, & now & then a value of another type
  [
    `local N = 60000
	local function f(a, b, c) local d = a * b if c then d = d + c end return d end
	local function v(a, ...) local b, c = ... return a * 2 + b * c end
	local s = 0
	for i = 1, N do s = s + f(i % 7000 == 0 and 2.5 or i % 7, i % 9000 == 0 and '4' or 3, i % 3) + v(i % 3, 2, 3) end
	return table.concat({ s, f(2, 3), f(1 << 40, 1 << 30), v(1.5, 2, 3), v(2, 2.5, 3), tostring(pcall(f, nil, 1)) }, ' ')`,
    "1080072.0 6 0 9.0 11.5 false",
  ],
  [
    `local N = 60000
	local t = { 1, 2, 3, nil, 5 }
	local x
	local c, d = 0, 0
	for i = 1, N do
		if i % 100 == 0 then x = t[4] elseif i % 10 == 0 then x = t[i % 3 + 1] end
		if i == N - 50 then t[2] = 0.5 elseif i == N - 20 then t[3] = '7' end
		if x then c = c + x * 2 else d = d + 1 end
	end
	return c .. ' ' .. d`,
    "216050.0 6000",
  ],
  [
    `local N = 60000
	local function mk(k) return function(x) return x * k + k end end
	local a, b, c = mk(2), mk(2.5), mk('3')
	local n, s = 0, 0
	local function inc(d) n = n + d return n end
	for i = 1, N do s = s + a(i % 5) inc(1) end
	for i = 1, N // 2 do s = s + b(i % 5) + c(1) inc(0.5) end
	n = '5'
	return s .. ' ' .. inc(1)`,
    "765000.0 6",
  ],
  [
    `local N = 60000
	local p = setmetatable({}, { __index = function(t, k) return k * 1.5 end })
	local q = { 1.5, 2.5 }
	local k = 0
	local function g(x) k = k + 1 for i = 1, 2 do x = x + 1 end if k == N - 9 then return 'a' end return k % 10000 == 0 and 0.5 or x end
	local function f(t, k) return t[k] * 2.0 - t[k + 1] end
	local s, e = 0, 0
	for i = 1, N do
		s = s + f(i % 1000 == 0 and p or q, 1)
		local v = g(i % 3)
		if v == 'a' then e = e + 1 else s = s + v * 2 end
	end
	return s .. ' ' .. e`,
    "389936.0 1",
  ],
  // tests of ints & floats, which are never nil or false
  [
    `local N = 60000
	local s, n = 0, 0
	for i = 1, N do
		local c = i % 3 == 0
		local a = c and 1 or 2
		local b = c and 1.5 or 2
		local d = c and 1 or nil
		s = s + a * 2 + b
		if d then n = n + d end
	end
	return s .. ' ' .. n`,
    "310000.0 20000",
  ],
  [
    `local N = 60000
	local t = { 5, 6, 7 }
	local function g(n) n = n or 0 return n + 1 end
	local s, m, z = 0, 0, 0
	for i = 1, N do
		local k = i % 3 + 1
		if i == N - 5 then k = 9 end
		s = s + (t[k] or 0) + 1
		m = m + g(i < N - 10 and i % 4 or nil)
		local x, y = i % 5, i * 0.5
		if not x then z = z + 1 end
		if x == nil then z = z + 10 end
		if not y or y == nil then z = z + 100 end
		if x then z = z + 1000 end
	end
	return s .. ' ' .. m .. ' ' .. z`,
    "419994 149983 60000000",
  ],
  // tests of values known to be truthy, falsy or nil without being numbers
  [
    `local N = 60000
	local s, z = 0, 0
	local t = {}
	local function g(n) if n == nil then return 1 end return n end
	for i = 1, N do
		local c = i % 3 == 0
		local a = c and 'x' or t
		local b = c and nil or false
		if a then s = s + 1 end
		if not a then z = z + 1 end
		if b then z = z + 10 end
		if not b then s = s + 2 end
		if a == nil then z = z + 100 end
		local e = a or 7
		local f = b or 'y'
		if e ~= t and e ~= 'x' then z = z + 1000 end
		if f ~= 'y' then z = z + 10000 end
		s = s + g() + g(i < 5 and 3 or nil)
	end
	return s .. ' ' .. z`,
    "300008 0",
  ],
  // a function inlined into one that's inlined, whose result comes back from eval after leaving the inlined code
  [
    `local P = {}
	P.__index = P
	function P:bump() self.n = self.n + 1 end
	function P:rc(ch)
		if self.current ~= ch then
			return false
		end
		self:bump()
		return true
	end
	local n = 0
	local p = setmetatable({ current = 'a', n = 0 }, P)
	for k = 1, 3000 do
		p.current = k % 2 == 0 and 'a' or 'b'
		if not p:rc('a') then n = n + 1 end
	end
	return n .. ' ' .. p.n`,
    "1500 1500",
  ],
  // functions the JIT inlines, & now & then something that makes it leave the inlined code
  [
    `local N = 60000
	local function odd(i) return i > N - 300 and i % 7 == 0 end
	local function one(x) return 1 end
	local function str(x) return 'a' .. x end
	local function none() end
	local function two(x) return x, x * 2 end
	local f, s, strs, nils = one, 0, 0, 0
	for i = 1, N do
		f = one
		if odd(i) then f = (i % 3 == 0) and str or (i % 3 == 1) and none or two end
		local a, b = f(i)
		if type(a) == 'string' then strs = strs + #a elseif a == nil then nils = nils + 1 else s = s + a end
		if b then s = s + b end
	end
	return table.concat({ s, strs, nils }, ' ')`,
    "2573804 90 14",
  ],
  [
    `local N = 60000
	local function odd(i) return i > N - 300 and i % 7 == 0 end
	local mt = { __add = function(a, b) return 5 end,
		__index = function(t, k) return k == 'x' and 7 or nil end,
		__newindex = function(t, k, v) rawset(t, k, v * 2) end }
	local cnt = 0
	local function upd(o, p)
		cnt = cnt + 1
		o.n = (o.n or 0) + 1
		local v = p.x + o.y
		o.z = v
		return v, o.n
	end
	local s = 0
	local o, w = { y = 1 }, setmetatable({ y = 2 }, mt)
	local p, q = { x = 3 }, setmetatable({}, mt)
	for i = 1, N do
		local a, b = upd(o, p)
		s = s + a + b
		if odd(i) then
			local a, b = upd(w, q)
			s = s + a + b
			w.z = nil
			o.y = setmetatable({}, mt)
			s = s + upd(o, p)
			o.y = 1
		end
	end
	return table.concat({ s, cnt, o.n, w.n }, ' ')`,
    "1800278041 60086 60043 44",
  ],
  [
    `local N = 60000
	local function odd(i) return i > N - 300 and i % 7 == 0 end
	local function pick(a, b, c) return a and b or c end
	local s = 0
	for i = 1, N do
		s = s + pick(i % 2 == 0, i, 0.5) * pick(i % 3 == 0 and i > 5, i % 5 == 0 and 2 or 3, pick(nil, 1, 4))
		if odd(i) then s = s + #tostring(pick(false, 1, 'abc')) end
	end
	return table.concat({ s }, ' ')`,
    "3240114129.5",
  ],
  [
    `local N = 60000
	local function odd(i) return i > N - 300 and i % 7 == 0 end
	local function add(a, b) return a + b end
	local function viatail(a, b) return add(a, b) end
	local function viatail2(a) return viatail(a, 1) end
	local function fl(x) return math.floor(x) end
	local function top(i) return viatail2(i) end
	local s = 0
	local mt = setmetatable({}, { __add = function() return 100 end })
	for i = 1, N do
		s = s + viatail2(i) + top(i) + fl(i / 2)
		if odd(i) then s = s + viatail2(mt) + top(mt) + top('3') end
	end
	return table.concat({ s }, ' ')`,
    "4500188772",
  ],
  [
    `local N = 60000
	local function odd(i) return i > N - 300 and i % 7 == 0 end
	local mt = setmetatable({}, { __mul = function(a, b) return 11 end, __index = function(t, k) return 3 end })
	local function m(a, b) return a * b end
	local function q(a, b, c) local t = a + m(b, c) return 1 + (2 + m(t, c)) end
	local s = 0
	for i = 1, N do
		s = s + (i + q(i % 10, 2, 3))
		if odd(i) then s = s + (i + q(1, mt, 2)) end
	end
	return table.concat({ s }, ' ')`,
    "1804674711",
  ],
  [
    `local N = 60000
	local function odd(i) return i > N - 300 and i % 7 == 0 end
	local mt = { __index = function(t, k) return coroutine.yield(k) end }
	local function get(o) local a = 1 + o.v return a + 1 end
	local co = coroutine.wrap(function()
		local plain, w, s = { v = 1 }, setmetatable({}, mt), 0
		for i = 1, N do
			s = s + get(plain)
			if odd(i) then s = s + get(w) end
		end
		return 'done', s
	end)
	local n, a, b = 0, co()
	while a ~= 'done' do n = n + 1; a, b = co(n) end
	return table.concat({ n, a, b }, ' ')`,
    "43 done 181032",
  ],
  [
    `local N = 60000
	local function odd(i) return i > N - 300 and i % 7 == 0 end
	local function f(x) return x + 1 end
	local function nilf() end
	local s, n, v = 0, 0
	for k = 1, 40 do
		for i = 1, 3000 do
			local g = (k > 20 and i % 1000 == 0) and nilf or f
			v = g(i)
			if v then s = s + v else n = n + 1 end
			if v == nil then for j = 1, 3 do if v == nil then n = n + 1 end end end
		end
	end
	return table.concat({ s, n }, ' ')`,
    "180059940 240",
  ],
  // folded constants give what the ops do at run time: how many differ
  [
    `local vals = { '1', '-1', '0', '-7', '0.0', '-0.0', '2^53', 'math.mininteger', '1e308', '0/0', '1.5', '64', '-65', 'nil' }
	local function run(src)
		local ok, v = pcall(load(src, '=c'))
		if not ok then return (v:gsub(" %(local '.'%)", '')) end
		return math.type(v) == 'float' and string.format('%a', v) or tostring(v)
	end
	local bad = 0
	for _, a in ipairs(vals) do
		for _, u in ipairs{ '-', '~', 'not ' } do
			if run('return ' .. u .. '(' .. a .. ')') ~= run('local a = ' .. a .. ' return ' .. u .. 'a') then bad = bad + 1 end
		end
		for _, b in ipairs(vals) do
			for op in ('+ - * / // % ^ & | ~ << >> and or'):gmatch'%S+' do
				local e = ' return (a ' .. op .. ' b)'
				if run('local a <const> = ' .. a .. ' local b <const> = ' .. b .. e)
					~= run('local a, b = ' .. a .. ', ' .. b .. e) then bad = bad + 1 end
			end
		end
	end
	return bad`,
    0,
  ],
  // jumps to jumps
  [
    `local r = ''
	for i = 0, 7 do
		local a, b, c = i & 1 > 0, i & 2 > 0 and 1 or 3, i & 4 > 0 or nil
		if a and b < 2 and c then r = r .. 'x' elseif not (a and b < 2) and c then r = r .. 'y' elseif (a or c) and b > 2 then r = r .. 'z'
		else r = r .. '-' end
	end
	return r`,
    "-z--yyyx",
  ],
  ["local function f() return 1, 2 end return select('#', true and f())", 1],
  [
    "local n = 0 while true do n = n + 1 if n > 5 then break end end repeat n = n + 1 until true if nil then n = 0 end return n",
    7,
  ],
  [
    "local t = { n = 1 } function t:add(n) self.n = self.n + n return self end return t:add(t:add(1).n):add(1).n",
    5,
  ],
  // generic for: steps without a call, & its 4th value closed on each way out
  [
    "local s = 0 for n = 1, 600 do s = 0 for k, v in pairs{ 1, 2, x = 3 } do s = s + v end for i, v in ipairs{ 4, 5, nil, 7 } do s = s + i * v end end return s",
    20,
  ],
  [
    "local t = setmetatable({ 1 }, { __index = function(_, k) if k < 4 then return k end end }) local s = 0 for n = 1, 600 do s = 0 for _, v in ipairs(t) do s = s + v end end return s",
    6,
  ],
  ["return (pcall(function() for k in next, {}, 'x' do end end))", false],
  [
    "local fs = {} for i, v in ipairs{ 1, 2 } do fs[i] = function() v = v + i return v end end fs[1]() return fs[1]() * 10 + fs[2]()",
    34,
  ],
  [
    `local log = ''
	local function cl(n) return setmetatable({}, { __close = function(_, e) log = log .. n .. (e and '!' or '') end }) end
	local function it(c) return function(_, i) if i < 2 then return i + 1 end end, nil, 0, c end
	local function f(m)
		for i in it(cl'a') do
			for j in it() do
				local b <close> = j == 1 and cl'b' or nil
				for k in pairs{ 1 } do
					if m == 1 then return i elseif m == 2 then goto out elseif m == 3 then error() end
				end
			end
		end
		::out::
	end
	for m = 0, 3 do pcall(f, m) log = log .. ' ' end
	return log`,
    "bba ba ba b!a! ",
  ],
  // nil compares
  [
    "local function f(a) return (a == nil and 1 or 2) + (a ~= nil and 10 or 20) + (not (a == nil) and 100 or 200) end return f(nil) * 1000 + f(false)",
    221112,
  ],
  [
    "local x, y = 5, 1.5 if x == nil or y == nil then return 1 end return x ~= nil",
    true,
  ],
  ["local x = 0/0 return x == x", false],
  // appends
  [
    "local t = {} for i = 1, 10 do t[#t + 1] = i end t[12] = 12 t[11] = 11 t[13] = nil return #t",
    12,
  ],
  [
    "local t = setmetatable({}, { __newindex = function(t, k, v) rawset(t, k, v * 2) end }) for i = 1, 3 do t[i] = i end return t[3]",
    6,
  ],
  ["return select('#', assert(1, nil, 3))", 3],
  ["return (pcall(assert))", false],
  [
    "local t = setmetatable({}, { __metatable = 1 }) return select(2, pcall(setmetatable, t, {}))",
    "cannot change a protected metatable",
  ],
  ["return math.sqrt(9) + math.sqrt(2.25)", 4.5],
  // compares & logic
  ["return 1 < 2", true],
  ["return 2 <= 1", false],
  ["return 3 > 2.5", true],
  ["return 1 == 1.0", true],
  ["return 1 ~= 2", true],
  ["return nil == false", false],
  ["return 'a' < 'b'", true],
  ["return 'b' < 'a'", false],
  ["return 'a' < 'ab'", true],
  ["return 'ab' < 'a'", false],
  ["return 'a' <= 'a'", true],
  ["return 'b' > 'a'", true],
  ["return 'ab' == 'a' .. 'b'", true],
  ["return {} == {}", false],
  ["local t = {} return t == t", true],
  ["if true == false then return 1 end return 0", 0],
  ["return not nil", true],
  ["return not 0", false],
  ["return nil or 5", 5],
  ["return false and 1", false],
  ["return 1 and 2", 2],
  // strings & length
  ["return #'hello'", 5],
  ["return #'' == 0", true],
  ["return #{1, 2, 3}", 3],
  ["return 'ab' .. 'cd'", "abcd"],
  ["local s = '' for i = 1, 3 do s = s .. 'a' end return s", "aaa"],
  // tables
  ["local t = {a = 1} t.b = 2 return t.a + t.b", 3],
  ["local t = {} t[1] = 5 return t[1]", 5],
  ["local t = {x = {y = 3}} return t.x.y", 3],
  ["local t = {10, 20, 30, n = 3} return t[2] + t.n", 23],
  ["return ({1, 2, 3})[2]", 2],
  ["x = 3 * 5 + 2 return x", 17],
  // metamethods
  [
    "local t = setmetatable({}, {__index = function(t, k) return k * 2 end}) return t[21]",
    42,
  ],
  ["local t = setmetatable({}, {__index = {z = 9}}) return t.z", 9],
  [
    "local m = {__add = function(a, b) return 42 end} return setmetatable({}, m) + 1",
    42,
  ],
  [
    "local m = {__len = function() return 99 end} return #setmetatable({}, m)",
    99,
  ],
  [
    "local m = {__eq = function() return true end} return setmetatable({}, m) == setmetatable({}, m)",
    true,
  ],
  [
    "local m = {__lt = function() return true end} return setmetatable({}, m) < setmetatable({}, m)",
    true,
  ],
  [
    "local m = {__le = function() return false end} return setmetatable({}, m) >= setmetatable({}, m)",
    false,
  ],
  [
    "local m = {__unm = function() return 4 end} return -setmetatable({}, m)",
    4,
  ],
  [
    "local m = {__concat = function() return 'c' end} return setmetatable({}, m) .. 'x'",
    "c",
  ],
  // control flow
  ["local y = 0 while y < 17 do y = y + 1 end return y", 17],
  ["local n = 0 repeat n = n + 1 until n >= 5 return n", 5],
  [
    "local x = 0 if x > 0 then x = 1 elseif x == 0 then x = 2 else x = 3 end return x",
    2,
  ],
  ["local s = 0 for i = 1, 10 do s = s + i end return s", 55],
  ["local s = 0 for i = 10, 1, -2 do s = s + i end return s", 30],
  [
    "local s = 0 for k, v in pairs({a=1, b=2, c=3}) do s = s + v end return s",
    6,
  ],
  [
    "local s = 0 for i, v in ipairs({4, 5, 6}) do s = s + i * v end return s",
    32,
  ],
  ["goto done do return 1 end ::done:: return 2", 2],
  // functions
  ["local function f(a, b) return a * b end return f(6, 7)", 42],
  [
    "local function fib(n) if n < 2 then return n end return fib(n-1) + fib(n-2) end return fib(15)",
    610,
  ],
  [
    "local function mk() local c = 0 return function() c = c + 1 return c end end local f = mk() f() f() return f()",
    3,
  ],
  [
    "local function f() return f2() end function f2() return 7 end return f()",
    7,
  ],
  ["local t = {} t.f = function(self, x) return x + 1 end return t:f(1)", 2],
  ["local a = {} function a.f() return 1 end return a.f()", 1],
  ["local a, b = 1, 2 a, b = b, a return a - b", 1],
  // varargs
  ["local function f(...) return select('#', ...) end return f(1, 2, 3)", 3],
  ["local function f(...) local a, b = ... return b end return f(1, 2)", 2],
  ["local function f(...) return {...} end return #f(1, 2, 3, 4)", 4],
  ["local function f() return 1, 2, 3 end local t = {f()} return #t", 3],
  // builtins
  ["return type(1)", "number"],
  ["return type('a')", "string"],
  ["return type({})", "table"],
  ["return type(true)", "boolean"],
  ["return type(nil)", "nil"],
  ["return math.floor(3.7)", 3],
  ["return math.abs(-3)", 3],
  ["return math.abs(-3.5)", 3.5],
  ["return math.type(1)", "integer"],
  ["return math.type(1.0)", "float"],
  ["return select(2, 'a', 'b', 'c')", "c"],
  ["return rawget({5}, 1)", 5],
  // numbers as strings, compared with Lua 5.5
  ["return tostring(1)", "1"],
  ["return tostring(nil)", "nil"],
  ["return 1 .. ''", "1"],
  ["return -12 .. 'x'", "-12x"],
  ["return math.mininteger .. ''", "-9223372036854775808"],
  ["return tostring(true)", "true"],
  ["return 1.5 .. ''", "1.5"],
  ["return 2.0 .. ''", "2.0"],
  ["return -0.0 .. ''", "-0.0"],
  ["return 0.1 + 0.2 .. ''", "0.30000000000000004"],
  ["return 1e100 .. ''", "1e+100"],
  ["return 1e-5 .. ''", "1e-05"],
  ["return 0.0001 .. ''", "0.0001"],
  ["return 1e14 .. ''", "100000000000000.0"],
  ["return 1e15 .. ''", "1e+15"],
  ["return 1e13 .. ''", "10000000000000.0"],
  ["return 1/0 .. ''", "inf"],
  ["return -1/0 .. ''", "-inf"],
  ["return 5e-324 .. ''", "4.94065645841247e-324"],
  ["return 1/3 .. ''", "0.33333333333333331"],
  ["return 9223372036854775808 .. ''", "9.2233720368547758e+18"],
  ["return 0.3 == 3/10", true],
  ["return 2.2250738585072011e-308 .. ''", "2.2250738585072009e-308"],
  ["return 1.7976931348623158e308 .. ''", "1.7976931348623157e+308"],
  ["local a = {b = {}} function a.b.f() return 1 end return a.b.f()", 1],
  // string coercion, tonumber & tostring
  ["return '10' + 1", 11],
  ["return '0x10' * 2", 32],
  ["return ' 1.5 ' + 0", 1.5],
  ["return -'2'", -2],
  ["return tonumber('  -7  ')", -7],
  ["return tonumber('1e')", null],
  ["return tonumber('0x')", null],
  ["return tonumber('1 2')", null],
  ["return tonumber('.5')", 0.5],
  ["return tonumber('-9223372036854775808') == math.mininteger", true],
  ["return tonumber('z', 36)", 35],
  ["return tonumber('-ff', 16)", -255],
  ["local t = {} return tostring(t) == tostring(t)", true],
  ["return tostring({}) ~= tostring({})", true],
  // pcall & error
  ["return select(2, pcall(function() error('x', 0) end))", "x"],
  // positions: chunk:line: from error & runtime errors, with the operand's name
  [
    "return select(2, pcall(function() error('x') end))",
    "[string \"return select(2, pcall(function() error('x') ...\"]:1: x",
  ],
  ["return select(2, pcall(load('\\n\\nerror(\"x\")', '=c')))", "c:3: x"],
  [
    "return select(2, pcall(load('local t\\n\\nreturn t.x', '=c')))",
    "c:3: attempt to index a nil value (local 't')",
  ],
  [
    "return select(2, pcall(load('return a.b.c', '=c')))",
    "c:1: attempt to index a nil value (global 'a')",
  ],
  [
    "return select(2, pcall(load('local t = {} return t.x.y', '=c')))",
    "c:1: attempt to index a nil value (field 'x')",
  ],
  [
    "return select(2, pcall(load('nofn()', '=c')))",
    "c:1: attempt to call a nil value (global 'nofn')",
  ],
  [
    "return select(2, pcall(load('local t = {} t:m()', '=c')))",
    "c:1: attempt to call a nil value (method 'm')",
  ],
  [
    "return select(2, pcall(load('return 1 < {}', '=c')))",
    "c:1: attempt to compare number with table",
  ],
  [
    "return select(2, pcall(load('return {} .. 1', '=c')))",
    "c:1: attempt to concatenate a table value",
  ],
  [
    "return select(2, pcall(load('local s return 1 + s', '=c')))",
    "c:1: attempt to perform arithmetic on a nil value (local 's')",
  ],
  [
    "return select(2, pcall(load('local s return #s', '=c')))",
    "c:1: attempt to get length of a nil value (local 's')",
  ],
  ["return select(2, pcall(require, 'no.such.mod')):sub(1, 6)", "module"],
  [
    "return select(2, load('x = = 1', '=c'))",
    "c:1: unexpected symbol near '='",
  ],
  [
    "return select(2, load('local x <const> = 1\\nx = 2', '=c'))",
    "c:2: attempt to assign to const variable 'x'",
  ],
  // debug info
  ["return debug.getinfo(1, 'l').currentline", 1],
  [
    "return load('\\nlocal function f()\\nreturn debug.getinfo(1, \"Sln\")\\nend\\nlocal i = f() return i.short_src .. i.currentline .. i.linedefined .. i.lastlinedefined .. i.name .. i.namewhat', '=c')()",
    "c324flocal",
  ],
  ["return debug.getinfo(print).what", "C"],
  // xpcall's handler runs before unwinding, so it sees the frames that raised
  [
    "local function f() error('e') end return select(2, xpcall(f, function(m) return debug.getinfo(3, 'S').linedefined end))",
    1,
  ],
  [
    "return select(2, xpcall(error, function(m) return m .. '!' end, 'e', 0))",
    "e!",
  ],
  [
    "return select(2, load('local function f() error(\"e\") end\\nreturn xpcall(f, debug.traceback)', '=c')()):match('c:1: in function <c:1>') ~= nil",
    true,
  ],
  [
    "return select(2, load('local function g() local x return x.y end\\nlocal function h() return g() + 1 end\\nreturn xpcall(h, debug.traceback)', '=c')()):match('c:1: in upvalue .g.') ~= nil",
    true,
  ],
  ["return select('#', pcall(function() return 1, 2, 3 end))", 4],
  ["local ok = pcall(error, 'x') return ok", false],
  [
    "return select(2, pcall(function() local t = nil return t + 1 end)):match(':1: (.*)')",
    "attempt to perform arithmetic on a nil value (local 't')",
  ],
  ["local ok, e = pcall(function() error({code = 7}) end) return e.code", 7],
  ["local ok, e = pcall(function() pcall(error, 1) error(2) end) return e", 2],
  [
    "local function f(n) if n == 0 then error('deep', 0) end return f(n-1) end return select(2, pcall(f, 50))",
    "deep",
  ],
  ["local f, e = load('return 1 +') return type(e)", "string"],
  // coroutines
  [
    "local co = coroutine.create(function() coroutine.yield(1) end) local ok, v = coroutine.resume(co) return v",
    1,
  ],
  [
    "local co = coroutine.create(function(a, b) local c = coroutine.yield(a + b) local d, e = coroutine.yield(c * 2) return d + e end) local _, x = coroutine.resume(co, 1, 2) local _, y = coroutine.resume(co, 10) local _, z = coroutine.resume(co, 3, 4) return x * 10000 + y * 100 + z",
    32007,
  ],
  [
    "local co = coroutine.create(function() return 1 end) coroutine.resume(co) return coroutine.status(co)",
    "dead",
  ],
  [
    "local co = coroutine.create(function() coroutine.yield() end) coroutine.resume(co) return coroutine.status(co)",
    "suspended",
  ],
  [
    "local co co = coroutine.create(function() return coroutine.status(co) end) local _, s = coroutine.resume(co) return s",
    "running",
  ],
  [
    "local co = coroutine.create(function() end) coroutine.resume(co) return select(2, coroutine.resume(co))",
    "cannot resume dead coroutine",
  ],
  [
    "local co = coroutine.create(function() error('boom', 0) end) local ok, e = coroutine.resume(co) return tostring(ok) .. e .. coroutine.status(co)",
    "falseboomdead",
  ],
  [
    "local s = 0 for v in coroutine.wrap(function() for i = 1, 5 do coroutine.yield(i) end end) do s = s + v end return s",
    15,
  ],
  [
    "local co = coroutine.wrap(function() return coroutine.isyieldable() end) return co()",
    true,
  ],
  ["return coroutine.isyieldable()", false],
  [
    "local inner = coroutine.wrap(function() coroutine.yield(1) coroutine.yield(2) end) local outer = coroutine.wrap(function() coroutine.yield(inner() + 10) coroutine.yield(inner() + 20) end) return outer() + outer()",
    33,
  ],
  [
    "local co = coroutine.create(function() local ok, e = pcall(function() coroutine.yield(1) error('in', 0) end) coroutine.yield(e) return 'end' end) local _, a = coroutine.resume(co) local _, b = coroutine.resume(co) local _, c = coroutine.resume(co) return a .. b .. c",
    "1inend",
  ],
  [
    "return select(2, pcall(coroutine.yield, 1))",
    "attempt to yield from outside a coroutine",
  ],
  // string library
  ["return ('hello'):sub(2, -2)", "ell"],
  ["return ('hello'):sub(9)", ""],
  ["return select(2, ('hello world'):find('o w'))", 7],
  ["return ('a.b'):find('.', 1, true)", 2],
  ["return ('key = val'):match('(%w+)%s*=%s*(%w+)')", "val"],
  ["return ('x(a(b)c)y'):match('%b()')", "(a(b)c)"],
  ["return (('THE (quick) fox'):find('%f[%a]%a+', 5))", 6],
  ["return (string.gsub('hello world', 'o', '0'))", "hell0 w0rld"],
  ["return select(2, string.gsub('abc', '%w', '%0%0'))", 3],
  ["return (string.gsub('abc', '%w', {a = 1, b = false}))", "1bc"],
  ["return (string.gsub('hello', '', '-'))", "-h-e-l-l-o-"],
  [
    "return (string.gsub('abc', '(%w)', function(c) return c:upper() .. '.' end))",
    "A.B.C.",
  ],
  [
    "local s = '' for k, v in string.gmatch('a=1, b=2', '(%w+)=(%w+)') do s = s .. k .. v end return s",
    "a1b2",
  ],
  ["return string.rep('ab', 3, '-')", "ab-ab-ab"],
  ["return ('MiXeD'):lower() .. ('MiXeD'):upper()", "mixedMIXED"],
  ["return ('abc'):reverse()", "cba"],
  [
    "return string.format('%5d|%-5s|%05.1f|%x|%X', 42, 'ab', 3.14159, 255, 255)",
    "   42|ab   |003.1|ff|FF",
  ],
  ["return string.format('%g %g %g', 1e20, 0.0001, 100)", "1e+20 0.0001 100"],
  ["return string.format('%q', 'a\\nb\\\"\\0')", '"a\\\nb\\"\\0"'],
  ["return string.format('%s %s %%', nil, 1.5)", "nil 1.5 %"],
  ["return string.format('%.3s', 'abcdef')", "abc"],
  [
    "return string.format('%d', -9223372036854775807 - 1)",
    "-9223372036854775808",
  ],
  ["return string.unpack('<i8', string.pack('<i8', -5))", 9],
  ["return (string.unpack('<i8', string.pack('<i8', -5)))", -5],
  ["return (string.unpack('>I2', '\\1\\2'))", 258],
  ["return (string.unpack('<d', string.pack('<d', 1.5)))", 1.5],
  ["return (string.unpack('<s4', string.pack('<s4', 'abc')))", "abc"],
  ["return (string.unpack('z', 'ab\\0c'))", "ab"],
  ["return #string.pack('<i2i3', 1, 2)", 5],
  ["return utf8.len('h\\u{e9}llo')", 5],
  ["return select(2, utf8.len('a\\xff'))", 2],
  ["return utf8.char(72, 233, 0x20ac)", "H\u00e9\u20ac"],
  // table library
  ["return table.concat({1, 2, 'x'}, ', ')", "1, 2, x"],
  ["return table.concat({}, ',')", ""],
  ["return select('#', table.unpack({1, 2, 3}))", 3],
  ["return select(2, table.unpack({1, 2, 3}, 2))", 3],
  [
    "local t = table.move({1, 2, 3}, 1, 3, 2) return t[1] + t[2] * 10 + t[3] * 100 + t[4] * 1000",
    3211,
  ],
  [
    "local t = {3, 1, 2} table.sort(t) return t[1] * 100 + t[2] * 10 + t[3]",
    123,
  ],
  [
    "local t = {'b', 'a', 'c', 'ab'} table.sort(t) return table.concat(t, ' ')",
    "a ab b c",
  ],
  [
    "local t = {2.5, -1.5, 0.5} table.sort(t) return table.concat(t, ' ')",
    "-1.5 0.5 2.5",
  ],
  [
    "local t = {2, 1.5, 1} table.sort(t) return table.concat(t, ' ')",
    "1 1.5 2",
  ],
  // the floats stay unboxed in the table, they have to move with their slots
  [
    "local t = {} for i = 1, 6 do t[i] = i * 0.5 end table.remove(t, 2) table.insert(t, 1, 9.5) table.insert(t, 3, 'x') return table.concat(t, ' ')",
    "9.5 0.5 x 1.5 2.0 2.5 3.0",
  ],
  [
    "local t = {1, 2, 3, 4} local v = table.remove(t, 1) return v * 1000 + t[1] * 100 + t[3] * 10 + #t",
    1243,
  ],
  ["local t = {} table.insert(t, 1, 5) return t[1] + #t", 6],
  ["return table.remove({}) == nil", true],
  [
    "return (select(2, pcall(table.insert, {1}, 5, 1)))",
    "bad argument #2 to 'table.insert' (position out of bounds)",
  ],
  [
    "return (select(2, pcall(string.rep)))",
    "bad argument #1 to 'string.rep' (string expected, got no value)",
  ],
  ["return ('%s %s %s %s'):format(nil, true, false, 1.5)", "nil true false 1.5"],
  [
    "return ('%s'):format(setmetatable({}, {__tostring = function() return 'obj' end}))",
    "obj",
  ],
  // the set is matched with what's remembered of it, then as another set at the same place
  [
    "local r = '' for _, p in ipairs{'[ab]+', '[^a]+', '[ab]+'} do r = r .. ('xabc'):match(p) .. ',' end return r",
    "ab,x,ab,",
  ],
  [
    "local f = load(string.dump(function(a) local t = {'k', 'k', -3, 2.5, [9] = true} return t[1] .. t[2] .. t[3] .. t[4] .. a end)) return f(7)",
    "kk-32.57",
  ],
  // io, os, require
  ["return io.type(io.stdout)", "file"],
  ["return io.type(42) == nil", true],
  ["return #io.open('package.json'):read('a') > 0", true],
  ["return select(2, io.open('no/such/file')) ~= nil", true],
  [
    "local f = io.open('package.json') local l = f:read('l') f:close() return l",
    "{",
  ],
  [
    "local f = io.open('package.json') f:close() return io.type(f)",
    "closed file",
  ],
  [
    "local n = 0 for l in io.lines('package.json') do n = n + 1 end return n > 1",
    true,
  ],
  ["return type(os.getenv('PATH'))", "string"],
  ["return os.getenv('no such var surely')", null],
  ["return require('string') == string", true],
  ["return (package.searchpath('rt.sys', './?.lua'))", "./rt/sys.lua"],
  ["return #require('rt.sys') > 0", true],
  [
    "return select(2, pcall(require, 'no.such.mod')):sub(1, 25)",
    "module 'no.such.mod' not ",
  ],
  [
    "local i = 0 local f = load(function() i = i + 1 return ({'return ', '4'})[i] end) return f()",
    4,
  ],
  [
    "local t = setmetatable({}, {__newindex = function(t, k, v) rawset(t, k, v * 2) end}) t.a = 2 return t.a",
    4,
  ],
  [
    "local t = setmetatable({}, {__call = function(self, x) return x end}) return t(5)",
    5,
  ],
  ["return math.tointeger(3.0)", 3],
  ["return math.tointeger(3.5) == nil", true],
];

// Source that should raise an error
const errors = [
  "return (string.gsub('abc', '%w', {a = true}))",
  "return ('x'):rep(2, {})",
  "return #5",
  "return -{}",
  "return {} + 1",
  "return {} < {}",
  "local t = nil t.x = 1",
  "local t = {} t.x.y = 1",
  "return 7 // 0",
  "return 'a' + 1",
];

// Known gaps. Reported, but don't fail the run
const todo = [];

// A fresh runtime for each run, an error leaves the vm in a bad state
async function run(src) {
  const rt = await mkrt();
  return quiet(async () => {
    rt.mod.genesis();
    const env = rt.mod.initPrelude();
    await rt.evalWait();
    const line = rt.newstr(src);
    const v = await rt.eval(env, line);
    return v instanceof Uint8Array ? Buffer.from(v).toString() : v;
  });
}
function same(got, want) {
  return Object.is(got, want) || (typeof want === "number" && got === want);
}
const show = (v) =>
  typeof v === "bigint" ? v + "n" : (JSON.stringify(v) ?? String(v));

(async () => {
  // tables, straight through exports
  const rt = await mkrt();
  await quiet(async () => {
    rt.mod.genesis();
    rt.mod.initPrelude();
    await rt.evalWait();
  });
  const newt = rt.newtbl();
  const news = rt.newstr("asdf");
  const newf = rt.newf64(4.2);
  assert.equal(rt.mod.tblget(newt, news), null);
  rt.mod.tblset(newt, news, newf);
  assert.equal(rt.mod.tblget(newt, news), newf);

  const fails = [];
  for (const [src, want] of cases) {
    let got;
    try {
      got = await run(src);
    } catch (e) {
      fails.push(`${src}\n  error: ${e.message}`);
      continue;
    }
    if (!same(got, want)) {
      fails.push(`${src}\n  got ${show(got)}, want ${show(want)}`);
    }
  }
  for (const src of errors) {
    let got;
    try {
      got = await run(src);
    } catch (e) {
      continue;
    }
    fails.push(`${src}\n  got ${show(got)}, want an error`);
  }
  for (const [src, want] of todo) {
    let ok = false;
    try {
      ok = same(await run(src), want);
    } catch (e) {}
    if (ok) {
      log(`todo now passes, move it to cases: ${src}`);
    }
  }

  const total = cases.length + errors.length;
  if (fails.length) {
    log(fails.join("\n"));
    log(`${fails.length} of ${total} failed`);
    process.exit(1);
  }
  log(`ok, ${total} passed, ${todo.length} todo`);
})().catch((err) => {
  console.log = log;
  console.log(err);
  process.exit(1);
});

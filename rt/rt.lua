-- Globals, imports, and the static objects: strings, numbers & functions the runtime and prelude need.
-- Statics are made by initstatics (run by genesis) from passive data into the ostatics array.
-- GS[s] / GN.integer[pack] / GN.float[pack] / GF[name] are globals for them, which initstatics sets
-- for the ones wasm code uses
local M = require 'make'
local func, global = M.func, M.global
local importfunc = M.importfunc

local alloc = require 'alloc'
local types, R, str, bytes, vals, int, float, functy =
	alloc.types, alloc.R, alloc.str, alloc.bytes, alloc.vals, alloc.int, alloc.float, alloc.functy

-- microbc's Obj atoms
NIL = 'nil'
FALSE = 'false'
TRUE = 'true'

oluastack = M.global(R.coro, true)
ostrmt = M.global(R.tbl, true)
onummt = M.global(R.tbl, true)
oboolmt = M.global(R.tbl, true)
onilmt = M.global(R.tbl, true)
ofnmt = M.global(R.tbl, true)
ocoromt = M.global(R.tbl, true)

GN = {
	integer = {},
	float = {},
}
GS = {}
GF = {}

local function doboot()
	return table.unpack(require('bootrt')('./rt/prelude.lua'))
end

-- Static object list, in creation order: { kind, global, data... }. Static i's index in ostatics is i-1
local statics = {}
-- All string & bytecode bytes in static order, a passive data segment
local blob = {}
local function addbytes(s)
	for j = 1, #s do
		blob[#blob+1] = s:byte(j)
	end
end
local function addString(s)
	if not GS[s] then
		local g = global(R.str, true)
		GS[s] = g
		addbytes(s)
		statics[#statics+1] = { 'str', g, s }
	end
	return GS[s]
end
local function addNumber(n)
	local ty = math.type(n)
	assert(ty, 'Non numeric addNumber')
	local bin = ty == 'integer' and string.pack('<i8', n) or string.pack('<d', n)
	if not GN[ty][bin] then
		local g = global(ty == 'integer' and V or R.float, true)
		GN[ty][bin] = g
		statics[#statics+1] = { ty, g, n }
	end
	return GN[ty][bin]
end
local function addStatics(...)
	for i = 1,select('#', ...) do
		local s = select(i, ...)
		local st = type(s)
		while st == 'function' do
			s = s()
			st = type(s)
		end
		if st == 'string' then
			addString(s)
		elseif st == 'number' then
			addNumber(s)
		else -- { funcname, paramc, isdotdotdot, bc, consts?, localc? }
			local g = global(R.functy, true)
			GF[s[1]] = g
			local consts
			if s[5] then
				consts = {}
				for j = 1, #s[5] do
					consts[j] = assert(s[5][j](), 'Got falsy value from consts')
				end
			end
			addbytes(s[4])
			statics[#statics+1] = { 'fn', g, s[2], s[3], #s[4], consts, s[6] or 0 }
		end
	end
end

-- Builtins below are tiny hand written bytecode, built from bc.lua so opcode numbers stay in sync
local bc = require 'bc'
local sysnum = {}
for i, name in ipairs(require 'sys') do
	sysnum[name] = i-1
end
local function SYS(name) return string.char(bc.Syscall, (assert(sysnum[name], name))) end
local LOADPARAM0 = string.char(bc.LoadParam, 0, 0, 0, 0)
local RET = string.char(bc.Return)
-- A builtin written in microcode (microbc's builtins): its op, with 0 for where its params start
local function MC(op) return string.char(op, 0, 0, 0, 0) end

-- Every one byte string, for string.sub (see _string's onebyte)
for b = 0, 255 do
	addString(string.char(b))
end

local Version = 'Luwa ' .. io.open('package.json'):read('a'):gmatch('"version": "([%d.]*)"')()

addStatics('', 'float', 'integer', 'normal', 'suspended', 'running', 'dead', 'file', 'closed file',
	'nil', 'number', 'string', 'boolean', 'table', 'function', 'thread', 'userdata',
	'b', 't', 'bt', 'n', 'a', 'l', 'L', 'r', 'w', 'r+', 'w+', 'a+',
	'set', 'cur', 'end', 'no', 'full', 'line', 'exit', 'signal',
	'collect', 'stop', 'restart', 'count', 'step', 'setpause', 'setstepmul', 'isrunning',
	'__eq', '__lt', '__le', '__gt', '__ge', '__len',
	'__index', '__newindex', '__mode', '__call', '__unm', '__concat',
	'__add', '__sub', '__mul', '__div', '__idiv', '__mod', '__pow',
	'__bnot', '__band', '__bor', '__bxor', '__shl', '__shr',
	'coroutine', 'debug', 'io', 'math', 'os', 'package', 'utf8',
	'select', 'pcall', 'error', 'getmetatable', 'setmetatable', 'type',
	'rawget', 'rawset', 'rawlen', 'rawequal', 'next', 'assert', 'sqrt', '__metatable',
	'create', 'resume', 'yield', 'running', 'status',
	'abs', 'ceil', 'floor', 'sin', 'cos', 'tan', 'asin', 'acos', 'exp', 'log', 'atan', 'max', 'min', 'insert',
	'byte', 'char', 'load',
	'_VERSION', Version,
	-- error messages
	'invalid operation', 'cannot resume dead coroutine', 'cannot resume non-suspended coroutine',
	'attempt to yield from outside a coroutine', 'C stack overflow', 'bad argument #1 to resume (coroutine expected)',
	'<no error object>',
	"bad argument #1 to 'select' (index out of range)",
	-- runtime error kinds, given to the prelude's error function
	'index', 'arith', 'bitwise', 'concat', 'compare', 'len', 'xpcall', 'defined', 'overflow', 'for', 'idivzero', 'modzero', 'toint', 'badkey',
	'error in error handling',
	-- begin _luwa fields
	'lexgen', 'tonum', 'fmod', 'compile',
	'vec_new', 'random', 'objid', 'sub', 'reinterp', 'host', 'unpack',
	'fn_new', 'fn_set_localc', 'fn_set_paramc', 'fn_set_isdotdotdot',
	'fn_set_bc', 'fn_set_frees', 'fn_set_consts', 'fn_set_info', 'fn_info', 'frame', 'seterrfns', 'upvalid', 'upval', 'fdepth', 'slot',
	'strmap', 'strrep', 'concat', 'match', 'capture', 'captures', 'fltdigits', 'fmtint', 'findplain', 'tbclist', 'gsub', 'find', 'corodetach', 'coroexit', 'cororeset', 'clua', 'fn_get', 'gcsync', 'gc', 'gcfn', 'gccount', 'tblnew', 'udnew', 'hook', 'smatch', 'sfind', 'gmstep', 'format', 'gsput', 'tostr', 'sort', 'tremove', 'dump', '__gc', 'true', 'false')
-- builtins, then the prelude's functions. A 2nd call, as Lua's limit of 255 registers counts each arg
addStatics({'error', 2, false, SYS'error'},
	{'next', 2, false, SYS'next' .. RET},
	{'pcall', 0, true, SYS'pcall' .. RET},
	{'xpcall', 2, true, SYS'xpcall' .. RET},
	{'_fn_set_info', 2, false, SYS'_fn_set_info' .. RET},
	{'_fn_info', 1, false, SYS'_fn_info' .. RET},
	{'_frame', 2, false, SYS'_frame' .. RET},
	{'_seterrfns', 6, false, SYS'_seterrfns' .. RET},
	{'rawget', 2, false, MC(bc.BRawget) .. RET},
	{'rawset', 3, false, SYS'rawset' .. LOADPARAM0 .. RET},
	{'rawequal', 2, false, MC(bc.BRawequal) .. RET},
	{'rawlen', 1, false, MC(bc.BRawlen) .. RET},
	{'select', 1, true, SYS'select' .. RET},
	{'type', 0, true, string.char(bc.BType) .. RET},
	{'coro_create', 0, true, SYS'coro_create' .. RET},
	{'coro_resume', 1, true, SYS'coro_resume' .. RET},
	{'coro_yield', 0, true, SYS'coro_yield' .. RET},
	{'coro_running', 0, false, SYS'coro_running' .. RET},
	{'coro_status', 1, false, SYS'coro_status' .. RET},
	{'debug_getmetatable', 1, false, SYS'debug_getmetatable' .. RET},
	{'debug_setmetatable', 2, false, SYS'debug_setmetatable' .. LOADPARAM0 .. RET},
	{'math_type', 1, false, MC(bc.BMathType) .. RET},
	{'math_abs', 1, false, MC(bc.BMathAbs) .. RET},
	{'math_ceil', 1, false, MC(bc.BMathCeil) .. RET},
	{'math_floor', 1, false, MC(bc.BMathFloor) .. RET},
	{'math_sqrt', 1, false, MC(bc.BMathSqrt) .. RET},
	{'setmetatable', 2, false, MC(bc.BSetmetatable) .. RET},
	{'assert', 0, true, SYS'assert' .. RET},
	{'math_sin', 1, false, SYS'math_sin' .. RET},
	{'math_cos', 1, false, SYS'math_cos' .. RET},
	{'math_tan', 1, false, SYS'math_tan' .. RET},
	{'math_asin', 1, false, SYS'math_asin' .. RET},
	{'math_acos', 1, false, SYS'math_acos' .. RET},
	{'math_exp', 1, false, SYS'math_exp' .. RET},
	{'math_log', 2, false, SYS'math_log' .. RET},
	{'math_atan', 2, false, SYS'math_atan' .. RET},
	{'math_max', 0, true, SYS'math_max' .. RET},
	{'math_min', 0, true, SYS'math_min' .. RET},
	{'_fn_set_localc', 2, false, SYS'_fn_set_localc' .. RET},
	{'_fn_set_paramc', 2, false, SYS'_fn_set_paramc' .. RET},
	{'_fn_set_isdotdotdot', 2, false, SYS'_fn_set_isdotdotdot' .. RET},
	{'_fn_set_bc', 2, false, SYS'_fn_set_bc' .. RET},
	{'_fn_set_frees', 2, false, SYS'_fn_set_frees' .. RET},
	{'_fn_set_consts', 2, false, SYS'_fn_set_consts' .. RET},
	{'_vec_new', 0, true, SYS'_vec_new' .. RET},
	{'_fn_new', 0, false, SYS'_fn_new' .. RET},
	{'_lex', 1, false, SYS'_lex' .. RET},
	{'_tonum', 1, false, SYS'_tonum' .. RET},
	{'_fmod', 2, false, SYS'_fmod' .. RET},
	{'_compile', 6, false, SYS'_compile' .. RET},
	{'_random', 0, false, SYS'_random' .. RET},
	{'_objid', 1, false, SYS'_objid' .. RET},
	{'_upvalid', 2, false, SYS'_upvalid' .. RET},
	{'_upval', 5, false, SYS'_upval' .. RET},
	{'_fdepth', 0, false, SYS'_fdepth' .. RET},
	{'_slot', 4, false, SYS'_slot' .. RET},
	{'string_byte', 3, false, SYS'string_byte' .. RET},
	{'string_char', 0, true, SYS'string_char' .. RET},
	{'string_sub', 3, false, SYS'string_sub' .. RET},
	{'_reinterp', 2, false, SYS'_reinterp' .. RET},
	{'_host', 3, false, SYS'_host' .. RET},
	{'table_unpack', 3, false, SYS'table_unpack' .. RET},
	{'table_insert', 0, true, SYS'table_insert' .. RET},
	{'_strmap', 2, false, SYS'_strmap' .. RET},
	{'_strrep', 3, false, SYS'_strrep' .. RET},
	{'_concat', 4, false, SYS'_concat' .. RET},
	{'_match', 6, false, SYS'_match' .. RET},
	{'_capture', 3, false, SYS'_capture' .. RET},
	{'_captures', 0, false, SYS'_captures' .. RET},
	{'_fltdigits', 2, false, SYS'_fltdigits' .. RET},
	{'_fmtint', 3, false, SYS'_fmtint' .. RET},
	{'_findplain', 3, false, SYS'_findplain' .. RET},
	{'_tbclist', 1, false, SYS'_tbclist' .. RET},
	{'_gsub', 4, false, SYS'_gsub' .. RET},
	{'_find', 4, false, SYS'_find' .. RET},
	{'_corodetach', 1, false, SYS'_corodetach' .. RET},
	{'_coroexit', 3, false, SYS'_coroexit' .. RET},
	{'_cororeset', 2, false, SYS'_cororeset' .. RET},
	{'_clua', 0, false, SYS'_clua' .. RET},
	{'_fn_get', 2, false, SYS'_fn_get' .. RET},
	{'_gcsync', 0, false, SYS'_gcsync' .. RET},
	{'_gc', 0, false, SYS'_gc' .. RET},
	{'_gcfn', 1, false, SYS'_gcfn' .. RET},
	{'_gccount', 0, false, SYS'_gccount' .. RET},
	{'_tblnew', 2, false, SYS'_tblnew' .. RET},
	{'_udnew', 1, false, SYS'_udnew' .. RET},
	{'_hook', 4, false, SYS'_hook' .. RET},
	{'_smatch', 3, false, SYS'_smatch' .. RET},
	{'_sfind', 4, false, SYS'_sfind' .. RET},
	{'_gmstep', 4, false, SYS'_gmstep' .. RET},
	{'string_format', 0, true, SYS'string_format' .. RET},
	{'_gsput', 6, false, SYS'_gsput' .. RET},
	{'_tostr', 1, false, SYS'_tostr' .. RET},
	{'_sort', 2, false, SYS'_sort' .. RET},
	{'_tremove', 2, false, SYS'_tremove' .. RET},
	{'_dump', 4, false, SYS'_dump' .. RET},
	(BOOTRT or doboot)())

local blobdata = M.passivedata(blob)

-- statics[1..256] are the one byte strings, so ostatics can be _string's onebyte
for b = 0, 255 do
	assert(statics[b+1][3] == string.char(b))
end

-- Every static object, static i at index i-1. Made by initstatics
local ostatics = global(R.vals, true)

-- The static table: words describing each static, in creation order, each a LEB128 u32.
-- The first word's low 3 bits are the kind, see stag. Strings & bytecode take their bytes from blob in
-- order, so a blob offset is the sum of the lengths before it.
--   str: tag | len << 3
--   i31: tag, value
--   int, float: tag, low 32 bits, high 32 bits
--   fn: tag | const count << 3, isdotdotdot, bytecode length, each const's index in ostatics, localc, paramc
local stag = { str = 0, i31 = 1, int = 2, float = 3, fn = 4 }
local staticidx = {}
local words = {}
local function word(x)
	words[#words+1] = x
end
for idx, s in ipairs(statics) do
	local kind = s[1]
	staticidx[s[2]] = idx - 1
	if kind == 'str' then
		word(stag.str | #s[3] << 3)
	elseif kind == 'integer' and s[3] >= -0x40000000 and s[3] < 0x40000000 then
		word(stag.i31)
		word(s[3])
	elseif kind == 'integer' or kind == 'float' then
		local bin = kind == 'integer' and string.pack('<i8', s[3]) or string.pack('<d', s[3])
		word(kind == 'integer' and stag.int or stag.float)
		word(string.unpack('<i4', bin))
		word(string.unpack('<i4', bin, 5))
	else
		local paramc, isdotdotdot, len, consts, localc = s[3], s[4], s[5], s[6], s[7]
		word(stag.fn | (consts and #consts or 0) << 3)
		word(isdotdotdot and 1 or 0)
		word(len)
		for j = 1, consts and #consts or 0 do
			word(assert(staticidx[consts[j]], 'const made after its function'))
		end
		word(localc)
		word(paramc)
	end
end
local wordbytes = {}
for _, w in ipairs(words) do
	w = w & 0xffffffff
	while w >= 0x80 do
		wordbytes[#wordbytes+1] = w & 0x7f | 0x80
		w = w >> 7
	end
	wordbytes[#wordbytes+1] = w
end
local tabledata = M.passivedata(wordbytes)

-- Read the LEB128 word at pos in tab, gives it & the pos after it
local readword = func(R.bytes, i32, { i32, i32 }, function(f, tab, pos)
	local r, sh, b = f:locals(i32, 3)
	f:loop(function(loop)
		f:load(tab)
		f:load(pos)
		f:arrayget(bytes, false)
		f:tee(b)
		f:i32(0x7f)
		f:band()
		f:load(sh)
		f:shl()
		f:load(r)
		f:bor()
		f:store(r)
		f:load(pos)
		f:i32(1)
		f:add()
		f:store(pos)
		f:load(sh)
		f:i32(7)
		f:add()
		f:store(sh)
		f:load(b)
		f:i32(0x80)
		f:band()
		f:brif(loop)
	end)
	f:load(r)
	f:load(pos)
end)

-- Make every static object into ostatics, then copy the ones wasm code names into their globals.
-- Late, so only globals some other func uses get set (see make.lua's latefunc)
local initstatics = M.latefunc(function(f)
	local tab = f:locals(R.bytes)
	local i, n, boff, w, cnt, j = f:locals(i32, 6)
	local arr = f:locals(R.vals)
	-- the next word of the table
	local function nextword()
		f:load(tab)
		f:load(i)
		f:call(readword)
		f:store(i)
	end
	-- the next 2 words as an i64, low half first
	local function nexti64()
		nextword()
		f:i64extendu()
		nextword()
		f:i64extendu()
		f:i64(32)
		f:shl()
		f:bor()
	end
	f:i32(#statics)
	f:arraynewdefault(vals)
	f:storeg(ostatics)
	f:i32(0)
	f:i32(#wordbytes)
	f:arraynewdata(bytes, tabledata)
	f:store(tab)
	f:loop(function(loop)
		f:loadg(ostatics)
		f:load(n)
		f:block(V, function(res)
			nextword()
			f:tee(w)
			f:i32(3)
			f:shru()
			f:store(cnt)
			f:switch(function()
				f:load(w)
				f:i32(7)
				f:band()
			end, stag.str, function()
				f:i32(types.str)
				f:i32(0)
				f:load(boff)
				f:load(cnt)
				f:arraynewdata(bytes, blobdata)
				f:i32(0)
				f:structnew(str)
				f:load(boff)
				f:load(cnt)
				f:add()
				f:store(boff)
				f:br(res)
			end, stag.i31, function()
				nextword()
				f:refi31()
				f:br(res)
			end, stag.int, function()
				f:i32(types.int)
				nexti64()
				f:structnew(int)
				f:br(res)
			end, stag.float, function()
				f:i32(types.float)
				nexti64()
				f:f64reinterpret()
				f:structnew(float)
				f:br(res)
			end, stag.fn)
			f:i32(types.functy)
			-- static functions get ids below 0, so they never clash with nextid's
			f:load(n)
			f:i32(#statics)
			f:sub()
			f:i32(0)
			nextword()
			f:load(boff)
			nextword()
			f:tee(j)
			f:arraynewdata(bytes, blobdata)
			f:load(boff)
			f:load(j)
			f:add()
			f:store(boff)
			f:load(cnt)
			f:iff(R.vals, function()
				f:load(cnt)
				f:arraynewdefault(vals)
				f:store(arr)
				f:i32(0)
				f:store(j)
				f:loop(function(cloop)
					f:load(arr)
					f:load(j)
					f:loadg(ostatics)
					nextword()
					f:arrayget(vals)
					f:arrayset(vals)
					f:load(j)
					f:i32(1)
					f:add()
					f:tee(j)
					f:load(cnt)
					f:ltu()
					f:brif(cloop)
				end)
				f:load(arr)
			end, function()
				f:refnull(vals)
			end)
			f:refnull(vals)
			nextword()
			nextword()
			f:refnull(M.heap.eq)
			alloc.newjitcell(f)
			f:structnew(functy)
		end)
		f:arrayset(vals)
		f:load(n)
		f:i32(1)
		f:add()
		f:tee(n)
		f:i32(#statics)
		f:ltu()
		f:brif(loop)
	end)
	for idx, s in ipairs(statics) do
		local g = s[2]
		if f.mod._global[g] then
			f:loadg(ostatics)
			f:i32(idx - 1)
			f:arrayget(vals)
			if g.type ~= V then
				f:refcast(g.type)
			end
			f:storeg(g)
		end
	end
end)

-- Print any value, for debugging & error messages
local echoobj = importfunc('', 'echoobj', V, void)
local sin = importfunc('', 'sin', f64, f64)
local cos = importfunc('', 'cos', f64, f64)
local tan = importfunc('', 'tan', f64, f64)
local asin = importfunc('', 'asin', f64, f64)
local acos = importfunc('', 'acos', f64, f64)
local atan = importfunc('', 'atan', f64, f64)
local atan2 = importfunc('', 'atan2', f64, f64, f64)
local random = importfunc('', 'random', f64)
local exp = importfunc('', 'exp', f64, f64)
local log = importfunc('', 'log', f64, f64)
local pow = importfunc('', 'pow', f64, f64, f64)
-- op, a, b -> result. rt.js has the ops
local host = importfunc('', 'host', V, V, V, V)
-- fn got hot: rt.js has it joined (jit.lua) & compiled, now or soon, & gives it code with jitset
local jitreq = importfunc('', 'jitreq', R.functy, void)

return {
	initstatics = initstatics,
	ostatics = ostatics,
	nstatics = #statics,
	staticidx = staticidx,
	echoobj = echoobj,
	sin = sin,
	cos = cos,
	tan = tan,
	asin = asin,
	acos = acos,
	atan = atan,
	atan2 = atan2,
	random = random,
	exp = exp,
	log = log,
	pow = pow,
	host = host,
	jitreq = jitreq,
	Version = Version,
}

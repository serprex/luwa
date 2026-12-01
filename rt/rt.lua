-- Globals, imports, and the static objects: strings, numbers & functions the runtime and prelude need.
-- Statics are made by initstatics (run by genesis) from passive data, each one goes in its own global.
-- GS[s] / GN.integer[pack] / GN.float[pack] / GF[name] are those globals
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

-- Static object list, in creation order: { kind, global, data... }
local statics = {}
-- All string & bytecode bytes, a passive data segment
local blob = {}
local function addbytes(s)
	local off = #blob
	for j = 1, #s do
		blob[#blob+1] = s:byte(j)
	end
	return off
end
local function addString(s)
	if not GS[s] then
		local g = global(R.str, true)
		GS[s] = g
		statics[#statics+1] = { 'str', g, addbytes(s), #s }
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
			statics[#statics+1] = { 'fn', g, s[2], s[3], addbytes(s[4]), #s[4], consts, s[6] or 0 }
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
	'rawget', 'rawset', 'rawlen', 'rawequal', 'next',
	'create', 'resume', 'yield', 'running', 'status',
	'abs', 'ceil', 'floor', 'sin', 'cos', 'tan', 'asin', 'acos', 'exp', 'log', 'atan',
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
	'lexgen', 'compile',
	'vec_new', 'random', 'objid', 'sub', 'reinterp', 'host', 'unpack',
	'fn_new', 'fn_set_localc', 'fn_set_paramc', 'fn_set_isdotdotdot',
	'fn_set_bc', 'fn_set_frees', 'fn_set_consts', 'fn_set_info', 'fn_info', 'frame', 'seterrfns', 'upvalid', 'upval', 'fdepth', 'slot',
	'strmap', 'strrep', 'concat', 'match', 'capture', 'captures', 'fltdigits', 'fmtint', 'findplain', 'tbclist', 'gsub', 'find', 'corokill', 'coroexit', 'fn_get', 'gcsync', 'gc', 'gcfn', 'gccount', 'tblnew', 'udnew', 'hook', '__gc')
-- builtins, then the prelude's functions. A 2nd call, as Lua's limit of 255 registers counts each arg
addStatics({'error', 2, false, SYS'error'},
	{'next', 2, false, SYS'next' .. RET},
	{'pcall', 1, true, SYS'pcall' .. RET},
	{'xpcall', 2, true, SYS'xpcall' .. RET},
	{'_fn_set_info', 2, false, SYS'_fn_set_info' .. RET},
	{'_fn_info', 1, false, SYS'_fn_info' .. RET},
	{'_frame', 2, false, SYS'_frame' .. RET},
	{'_seterrfns', 5, false, SYS'_seterrfns' .. RET},
	{'rawget', 2, false, MC(bc.BRawget) .. RET},
	{'rawset', 3, false, SYS'rawset' .. LOADPARAM0 .. RET},
	{'rawequal', 2, false, MC(bc.BRawequal) .. RET},
	{'rawlen', 1, false, MC(bc.BRawlen) .. RET},
	{'select', 1, true, SYS'select' .. RET},
	{'type', 0, true, string.char(bc.BType) .. RET},
	{'coro_create', 1, false, SYS'coro_create' .. RET},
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
	{'math_sin', 1, false, SYS'math_sin' .. RET},
	{'math_cos', 1, false, SYS'math_cos' .. RET},
	{'math_tan', 1, false, SYS'math_tan' .. RET},
	{'math_asin', 1, false, SYS'math_asin' .. RET},
	{'math_acos', 1, false, SYS'math_acos' .. RET},
	{'math_exp', 1, false, SYS'math_exp' .. RET},
	{'math_log', 2, false, SYS'math_log' .. RET},
	{'math_atan', 2, false, SYS'math_atan' .. RET},
	{'_fn_set_localc', 2, false, SYS'_fn_set_localc' .. RET},
	{'_fn_set_paramc', 2, false, SYS'_fn_set_paramc' .. RET},
	{'_fn_set_isdotdotdot', 2, false, SYS'_fn_set_isdotdotdot' .. RET},
	{'_fn_set_bc', 2, false, SYS'_fn_set_bc' .. RET},
	{'_fn_set_frees', 2, false, SYS'_fn_set_frees' .. RET},
	{'_fn_set_consts', 2, false, SYS'_fn_set_consts' .. RET},
	{'_vec_new', 0, true, SYS'_vec_new' .. RET},
	{'_fn_new', 0, false, SYS'_fn_new' .. RET},
	{'_lex', 1, false, SYS'_lex' .. RET},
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
	{'_corokill', 1, false, SYS'_corokill' .. RET},
	{'_coroexit', 3, false, SYS'_coroexit' .. RET},
	{'_fn_get', 2, false, SYS'_fn_get' .. RET},
	{'_gcsync', 0, false, SYS'_gcsync' .. RET},
	{'_gc', 0, false, SYS'_gc' .. RET},
	{'_gcfn', 1, false, SYS'_gcfn' .. RET},
	{'_gccount', 0, false, SYS'_gccount' .. RET},
	{'_tblnew', 2, false, SYS'_tblnew' .. RET},
	{'_udnew', 1, false, SYS'_udnew' .. RET},
	{'_hook', 4, false, SYS'_hook' .. RET},
	(BOOTRT or doboot)())

local blobdata = M.passivedata(blob)

-- Make every static object & put it in its global
local initstatics = func(function(f)
	for idx, s in ipairs(statics) do
		local kind, g = s[1], s[2]
		if kind == 'str' then
			f:i32(types.str)
			f:i32(0)
			f:i32(s[3])
			f:i32(s[4])
			f:arraynewdata(bytes, blobdata)
			f:i32(0)
			f:structnew(str)
		elseif kind == 'integer' then
			if s[3] >= -0x40000000 and s[3] < 0x40000000 then
				f:i32(s[3])
				f:refi31()
			else
				f:i32(types.int)
				f:i64(s[3])
				f:structnew(int)
			end
		elseif kind == 'float' then
			f:i32(types.float)
			f:f64(s[3])
			f:structnew(float)
		else
			local paramc, isdotdotdot, off, len, consts, localc = s[3], s[4], s[5], s[6], s[7], s[8]
			f:i32(types.functy)
			-- static functions get ids below 0, so they never clash with nextid's
			f:i32(idx - #statics - 1)
			f:i32(0)
			f:i32(isdotdotdot and 1 or 0)
			f:i32(off)
			f:i32(len)
			f:arraynewdata(bytes, blobdata)
			if consts then
				for j = 1, #consts do
					f:loadg(consts[j])
				end
				f:arraynewfixed(vals, #consts)
			else
				f:refnull(vals)
			end
			f:refnull(vals)
			f:i32(localc)
			f:i32(paramc)
			f:refnull(M.heap.eq)
			alloc.newjitcell(f)
			f:structnew(functy)
		end
		f:storeg(g)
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

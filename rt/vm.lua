local M = require 'make' local func = M.func

local alloc = require 'alloc'
local types, R, typeof, tbl, str, int, float, vals, bytes, functy, box, coro, stack, frames =
	alloc.types, alloc.R, alloc.typeof, alloc.tbl, alloc.str, alloc.int, alloc.float, alloc.vals, alloc.bytes,
	alloc.functy, alloc.box, alloc.coro, alloc.stack, alloc.frames
local lnil, lfalse, ltrue = alloc.lnil, alloc.lfalse, alloc.ltrue

local _table = require '_table'
local tblget, tblset, tbllen = _table.tblget, _table.tblset, _table.tbllen

local _stack = require 'stack'
local tmppush, tmppop, nthtmp, extendtmp, stacklen, sget, sset, df, fget, fset =
	_stack.tmppush, _stack.tmppop, _stack.nthtmp, _stack.extendtmp, _stack.stacklen, _stack.sget, _stack.sset,
	_stack.df, _stack.fget, _stack.fset

local _string = require '_string'
local _obj = require 'obj'

local ops = require 'bc'

local rt = require 'rt'
local microbc = require 'microbc'

local frame = require 'frame'
local calltypes, getf, setf = frame.calltypes, frame.getf, frame.setf

-- Rare ops' funcs, see evalops below. eval calls them through gevalops, indexed by opcode
local evalops = {}
local evalfty = M.functype({ i32, i32, i32, R.bytes, R.vals, R.vals, R.functy }, { i32 })
local evalopsarr = M.array(M.refnull(evalfty), { name = 'evalops' })
local gevalops = M.global(M.refnull(evalopsarr), true)

-- Start running fn on the running coro, its args are what's on the stack.
-- The frame is type init, so returning from fn ends eval.
-- fn goes under the args at slot 0 like any frame's function, retb 0 marks it as main
local init = func(V, void, function(f, fnv)
	local n = f:locals(i32)
	f:i32(df.sizeof * 8)
	f:call(alloc.newframes)
	f:storeg(gframes)
	f:loadg(oluastack)
	f:loadg(gframes)
	f:structset(coro, 'data')
	f:call(stacklen)
	f:store(n)
	f:i32(1)
	f:call(extendtmp)
	f:i32(1)
	f:i32(0)
	f:load(n)
	f:call(_stack.scopy)
	f:i32(0)
	f:load(fnv)
	f:call(sset)
	f:i32(calltypes.init)
	f:i32(1)
	f:i32(frame.RETALL)
	f:call(frame.pushframe)
	setf(f, 'retb', function() f:i32(0) end)
	f:load(fnv)
	f:refcast(R.functy)
	f:call(frame.framefor)
	-- fill gevalops the first time
	f:loadg(gevalops)
	f:refisnull()
	f:iff(function()
		local n = 0
		for _, op in pairs(ops) do
			n = math.max(n, op + 1)
		end
		for op = 0, n - 1 do
			if evalops[op] then
				f:reffunc(evalops[op])
			else
				f:refnull(evalfty)
			end
		end
		f:arraynewfixed(evalopsarr, n)
		f:storeg(gevalops)
	end)
end)

-- Small pieces of code that ops & helpers share
-- Return k when the i32 on the stack isn't 0
local function retif(f, k)
	f:iff(function()
		f:i32(k)
		f:ret()
	end)
end
-- Add k to the i32 on the stack
local function addk(f, k)
	if k ~= 0 then
		f:i32(k)
		f:add()
	end
end
-- The int or float in object v
local function intval(f, v)
	f:load(v)
	alloc.intvalst(f)
end
local function fltval(f, v)
	f:load(v)
	f:refcast(R.float)
	f:structget(float, 'val')
end
-- A field of the Lua stack
local function stackfield(f, name)
	f:loadg(gstack)
	f:structget(stack, name)
end
-- typeof(v) without the call
local function typeofv(f, v)
	f:load(v)
	alloc.typeofst(f)
end

-- Calls & jumps back to a function count towards compiling it. Past JITHOT the host is asked to.
-- Gives the function's JIT'd code, or null while it has none. pc is where its frame carries on, 0 at a jump back
local JITHOT = 255
-- How deep JIT'd code calls JIT'd code on the wasm stack, see jitpieces' runframes. Deeper goes through eval
local JITDEPTH = frame.JITDEPTH
-- the JIT'd code's last params when it isn't a direct call: dargs -1 & no args
local function pushnoargs(f)
	f:i32(-1)
	for _ = 1, alloc.JITNARG do
		f:refnull(M.heap.eq)
	end
end
local hotcode = func(R.functy, i32, R.jitfty, function(f, fn, pc)
	local cell = f:locals(R.jitcell)
	local code = f:locals(R.jitfty)
	local n, i = f:locals(i32, 2)
	f:load(fn)
	f:structget(functy, 'jit')
	f:tee(cell)
	f:refisnull()
	f:iff(function()
		f:refnull(alloc.jitfty)
		f:ret()
	end)
	f:load(cell)
	f:structget(alloc.jitcell, 'code')
	f:tee(code)
	f:refisnull()
	f:eqz()
	f:iff(function()
		f:load(code)
		f:ret()
	end)
	f:load(cell)
	f:load(cell)
	f:structget(alloc.jitcell, 'hot')
	f:i32(1)
	f:add()
	f:tee(n)
	f:structset(alloc.jitcell, 'hot')
	-- half way there eval starts noting what it calls & types it sees, for the JIT to inline & guess
	f:load(n)
	f:i32(JITHOT // 2)
	f:eq()
	f:load(cell)
	f:structget(alloc.jitcell, 'calls')
	f:refisnull()
	f:band()
	f:iff(function()
		f:load(cell)
		f:load(fn)
		f:structget(functy, 'bc')
		f:arraylen()
		f:i32(1)
		f:add()
		f:load(fn)
		f:structget(functy, 'paramc')
		f:add()
		f:load(fn)
		f:structget(functy, 'localc')
		f:add()
		f:arraynewdefault(vals)
		f:structset(alloc.jitcell, 'calls')
	end)
	-- the top frame is fn's, note its params' types
	f:load(n)
	f:i32(JITHOT // 2)
	f:ges()
	f:iff(function()
		-- & after a call the type of its result, by the pc after the call
		f:load(pc)
		f:iff(function()
			f:load(fn)
			f:load(pc)
			f:i32(1)
			f:call(nthtmp)
			f:call(frame.sawtype)
		end)
		f:block(function(done)
			f:loop(function(again)
				f:load(i)
				f:load(fn)
				f:structget(functy, 'paramc')
				f:ges()
				f:brif(done)
				f:load(fn)
				f:load(fn)
				f:structget(functy, 'bc')
				f:arraylen()
				f:i32(1)
				f:add()
				f:load(i)
				f:add()
				getf(f, 'base')
				f:load(i)
				f:add()
				f:call(sget)
				f:call(frame.sawtype)
				f:load(i)
				f:i32(1)
				f:add()
				f:store(i)
				f:br(again)
			end)
		end)
	end)
	f:load(n)
	f:i32(JITHOT)
	f:eq()
	f:iff(function()
		f:load(fn)
		f:call(rt.jitreq)
	end)
	f:refnull(alloc.jitfty)
end)

-- Go on to the next op. In the interpreter that's the end of eval's switch.
-- In JIT code it's a gap the JIT fills with a branch to the next op's code
-- Go to the end of the op: in eval the end of its case, in JIT code a block the op is wrapped in, see Syscall
local function brnop(f, ctx, nop)
	f:br(nop)
	if ctx.jit then
		f:unreach()
		ctx.js.dead = true
	end
end

local mopcomp = {}
local function isfloat(mty)
	return mty == 'f32' or mty == 'f64'
end
local function defMop(opName, func)
	mopcomp[assert(microbc.mops[opName], 'defMop: unknown mop ' .. opName)] = func
end
local microTypeToWasmTypeTable = {
	i32 = i32,
	i64 = i64,
	f32 = f32,
	f64 = f64,
	obj = V,
	-- an i31 or an int struct
	int = V,
	float = R.float,
	str = R.str,
	tbl = R.tbl,
	-- only for registers, microbc has no such type
	vals = R.vals,
	bytes = R.bytes,
}
local function microTypeToWasmType(mty)
	if mty then
		return assert(microTypeToWasmTypeTable[mty], "Cannot resolve wasm type for microbc type")
	else
		return void
	end
end
local function emitOp(ctx, scopes, f)
	for i=1,#ctx.code do
		ctx.code[i](f, scopes)
	end
end
-- Queue code to emit. Analysis runs first, so wasm locals exist by the time code is emitted
local function cg(ctx, fn)
	ctx.code[#ctx.code+1] = fn
end
-- A register is a table whose .r gets filled in with a wasm local by genLocals.
-- Ops never run at the same time, so each op numbers its registers from 1 & they're shared between ops
local function newreg(ctx, mty)
	local wty = microTypeToWasmType(mty)
	local rtbl = ctx.regdef[wty]
	if not rtbl then
		rtbl = {}
		ctx.regdef[wty] = rtbl
		ctx.regtys[#ctx.regtys+1] = wty
	end
	local n = (ctx.regn[wty] or 0) + 1
	ctx.regn[wty] = n
	local r = rtbl[n]
	if not r then
		r = {}
		rtbl[n] = r
	end
	return r
end
-- Leave a node's value on the wasm stack.
-- A statement's value was put in a register where the statement ran, unless it's inlined here.
-- Pure nodes are computed again at each use
local function resolve(ctx, node)
	if node.stmt and not ctx.inline[node] then
		local r = assert(ctx.temps[node], 'statement value used before its statement ran')
		cg(ctx, function(f)
			f:load(r.r)
		end)
	else
		mopcomp[node.op](node, ctx)
	end
end
local function genstmt(ctx, node)
	if ctx.inline[node] then
		return
	end
	mopcomp[node.op](node, ctx)
	if microTypeToWasmType(node.out) ~= void then
		if (ctx.uses[node] or 0) == 0 then
			cg(ctx, function(f)
				f:drop()
			end)
		else
			local r = newreg(ctx, node.out)
			ctx.temps[node] = r
			cg(ctx, function(f)
				f:store(r.r)
			end)
		end
	end
end
-- Code made by fn(subctx), kept apart so it can go inside an if/loop
local function thunk(ctx, fn)
	local subctx = setmetatable({
		code = {},
	}, { __index = ctx })
	fn(subctx)
	return function(f, scopes)
		emitOp(subctx, scopes, f)
	end
end
-- A block's statements, then its result if wty isn't void
local function genblock(ctx, blk, wty)
	return thunk(ctx, function(subctx)
		for _, s in ipairs(blk.stmts) do
			genstmt(subctx, s)
		end
		if wty ~= void then
			resolve(subctx, blk.result)
		end
	end)
end

-- How many times each node gets evaluated: pure nodes count again at each use,
-- a statement's args only count once, where the statement runs
local function countuses(uses, node)
	if type(node) ~= 'table' then
		return
	end
	uses[node] = (uses[node] or 0) + 1
	if not node.stmt then
		for i=1,#node do
			countuses(uses, node[i])
		end
	end
end
local function countblock(uses, blk)
	for _, s in ipairs(blk.stmts) do
		for i=1,#s do
			countuses(uses, s[i])
		end
		for _, sub in ipairs(s.blocks or {}) do
			countblock(uses, sub)
		end
	end
	countuses(uses, blk.result)
end
-- Is v the first thing with a side effect that evaluating node's args runs?
-- Args are evaluated in order. Values of other statements are register loads, so they don't count.
-- Nested blocks aren't looked at, they may not run
local function early(node, v)
	for i=1,#node do
		local a = node[i]
		if a == v then
			return true
		elseif type(a) == 'table' then
			if not a.stmt then
				local r = early(a, v)
				if r ~= nil then
					return r
				end
			end
			if node.argfx then
				return false
			end
		end
	end
	return nil
end
-- A statement value used once, by the next statement before it does anything else,
-- can be computed right there instead of going through a register
local function findinline(uses, inline, blk)
	local stmts = blk.stmts
	for k, s in ipairs(stmts) do
		if uses[s] == 1 and microTypeToWasmType(s.out) ~= void then
			local nxt = stmts[k+1]
			if nxt then
				inline[s] = early(nxt, s) == true
			elseif blk.result then
				inline[s] = blk.result == s or (not blk.result.stmt and early(blk.result, s) == true)
			end
		end
		for _, sub in ipairs(s.blocks or {}) do
			findinline(uses, inline, sub)
		end
	end
end
-- Bytes of bytecode args read by an op, from its highest Arg index
local function argsize(blk)
	local n = 0
	microbc.walk(blk, function(node)
		if node.op == microbc.mops.Arg then
			n = math.max(n, (node[1] + 1) * 4)
		end
	end)
	return n
end
-- L holds eval's existing wasm locals
local function mkcgctx(f, L)
	return {
		f = f,
		regdef = {},
		regtys = {},
		bc = { r = L.bc },
		pc = { r = L.pc },
		base = { r = L.base },
		locbase = { r = L.locbase },
		consts = { r = L.consts },
		frees = { r = L.frees },
		fn = { r = L.fn },
		budget = { r = L.budget },
		outpc = { r = L.outpc },
		hooked = L.hooked,
	}
end
local function genOp(ctx, op, blk)
	blk = blk or assert(microbc.ops[op], 'genOp: no microcode for op')
	local uses, inline = {}, {}
	countblock(uses, blk)
	findinline(uses, inline, blk)
	local subctx = setmetatable({
		uses = uses,
		inline = inline,
		temps = {},
		code = {},
		regn = {},
	}, { __index = ctx })
	-- Bytes of bytecode args, mops that leave the op early need it to find the next op
	local argoffset = argsize(blk)
	subctx.argoffset = argoffset
	for _, s in ipairs(blk.stmts) do
		genstmt(subctx, s)
	end
	return function(scopes)
		local f = ctx.f
		emitOp(subctx, scopes, f)
		-- JIT code falls through to the next op, which sets pc itself
		if ctx.jit then
			return
		end
		-- SetPc branches out before this, so jumps skip it
		if argoffset > 0 then
			f:load(ctx.pc.r)
			addk(f, argoffset)
			f:store(ctx.pc.r)
		end
		f:br(scopes.nop)
	end
end

-- Most mops: put each arg on the wasm stack in order, then emit(f, mop, ctx, ...) adds the rest.
-- regs lists the microbc types of wasm locals emit needs, they come after ctx.
-- Args that aren't nodes (numbers, names) are left for emit to read from mop
local function defEmit(name, regs, emit)
	if not emit then
		regs, emit = {}, regs
	end
	defMop(name, function(mop, ctx)
		local rs = {}
		for i, ty in ipairs(regs) do
			rs[i] = newreg(ctx, ty)
		end
		for i=1,#mop do
			if type(mop[i]) == 'table' and mop[i].op then
				resolve(ctx, mop[i])
			end
		end
		cg(ctx, function(f)
			local ls = {}
			for i, r in ipairs(rs) do
				ls[i] = r.r
			end
			emit(f, mop, ctx, table.unpack(ls))
		end)
	end)
end
-- Call a wasm helper with the args
local function callmop(name, helper)
	defEmit(name, function(f)
		f:call(helper)
	end)
end
-- One instruction, fltop when the first arg is a float, else intop (or fltop when both are the same)
local function numop(name, fltop, intop)
	defEmit(name, function(f, mop)
		local op = isfloat(mop[1].out) and fltop or intop or fltop
		f[op](f)
	end)
end

-- Narrow an object's type: a cast, which can't fail where microbc uses it
defEmit('As', function(f, mop)
	local t = microTypeToWasmType(mop[2])
	if t ~= V then
		f:refcast(t)
	end
end)
defEmit('Int', function(f, mop) f:i32(mop[1]) end)
defEmit('Int64', function(f, mop) f:i64(mop[1]) end)
defEmit('Flt', function(f, mop) f:f32(mop[1]) end)
defEmit('Flt64', function(f, mop) f:f64(mop[1]) end)
defEmit('Unbox', function(f)
	f:refcast(R.box)
	f:structget(box, 'val')
end)
defMop('SetBox', function(mop, ctx)
	resolve(ctx, mop[1])
	cg(ctx, function(f)
		f:refcast(R.box)
	end)
	resolve(ctx, mop[2])
	cg(ctx, function(f)
		f:structset(box, 'val')
	end)
end)
local objconst = { [NIL] = lnil, [FALSE] = lfalse, [TRUE] = ltrue }
-- The sets of types microbc's tops name, as bits: 1 int, 2 float, 4 nil, 8 false, 16 string, 32 others, 64 table
-- (see jit.lua's TI & co). num is 3, an int or a float kept as an object
local factset = { i64 = 1, f64 = 2, num = 3, ['*'] = 127, tru = 115, fal = 12, ['nil'] = 4, nonnil = 123, str = 16, tbl = 64 }
-- What the JIT's types pass can know of object x pushed: a set of types, 0 when it's anything.
-- Numbers as objects are 3, as 1 & 2 are for unboxed ones
local objfacts = { [NIL] = 4, [FALSE] = 8, [TRUE] = 32 }
local function factsof(x)
	local m = microbc.mops
	local t = 0
	if type(x) ~= 'table' then
		return 0
	elseif x.op == m.Obj then
		t = objfacts[x[1]] or 0
	elseif x.op == m.Known then
		t = factset[x[2]]
	elseif x.op == m.Select then
		local a, b = factsof(x[2]), factsof(x[3])
		t = a ~= 0 and b ~= 0 and a | b or 0
	elseif x.out == 'str' then
		t = 16
	elseif x.out == 'tbl' then
		t = 64
	elseif x.op == m.MakeClosure then
		t = 32
	elseif x.out == 'int' or x.out == 'float' then
		t = 3
	end
	if t == 1 or t == 2 then
		t = 3
	end
	return t == 127 and 0 or t
end
defEmit('Obj', function(f, mop)
	assert(objconst[mop[1]], 'Obj: unknown constant')(f)
end)
callmop('Type', typeof)
defEmit('IsTbl', function(f)
	f:call(typeof)
	f:i32(types.tbl)
	f:eq()
end)
defEmit('IsTblOrVec', {'i32'}, function(f, mop, ctx, r)
	f:call(typeof)
	f:tee(r)
	f:i32(types.tbl)
	f:eq()
	f:load(r)
	f:i32(types.vec)
	f:eq()
	f:bor()
end)
defEmit('IsNumOrStr', {'i32'}, function(f, mop, ctx, r)
	f:call(typeof)
	f:tee(r)
	f:i32(types.float)
	f:leu()
	f:load(r)
	f:i32(types.str)
	f:eq()
	f:bor()
end)
defEmit('LoadInt', function(f) alloc.intvalst(f) end)
defEmit('LoadInt31', function(f)
	f:block(M.functype({ V }, i32), function(out)
		f:block(M.functype({ V }, M.ref(M.heap.i31)), function(isi31)
			f:broncast(isi31, V, M.ref(M.heap.i31))
			f:drop()
			f:i32(-0x80000000)
			f:br(out)
		end)
		f:i31gets()
	end)
end)
defEmit('LoadFlt', function(f) f:structget(float, 'val') end)
defEmit('LoadStrLen', function(f)
	f:structget(str, 'bytes')
	f:arraylen()
end)
defEmit('Meta', function(f) f:structget(tbl, 'meta') end)
callmop('LoadTblLen', tbllen)
callmop('StrCmp', _string.strcmp)
defEmit('LoadFuncParamc', function(f)
	f:refcast(R.functy)
	f:structget(functy, 'paramc')
end)
callmop('TblGet', tblget)
callmop('NewTbl', alloc.newtblsz)
callmop('TblSet', tblset)
callmop('Box', alloc.newbox)
-- i31 when it fits, else box. Written out so the common case doesn't call
defEmit('IntObjFromInt', {'i32'}, function(f, mop, ctx, x)
	f:tee(x)
	f:i32(0x40000000)
	f:add()
	f:i32(0)
	f:ges()
	f:iff(V, function()
		f:load(x)
		f:refi31()
	end, function()
		f:load(x)
		f:i64extends()
		f:call(alloc.boxi64)
	end)
end)
defEmit('IntObjFromInt64', {'i64'}, function(f, mop, ctx, x)
	f:store(x)
	alloc.fitsi31(f, x)
	f:iff(V, function()
		f:load(x)
		f:i32wrap()
		f:refi31()
	end, function()
		f:load(x)
		f:call(alloc.boxi64)
	end)
end)
callmop('FltObjFromFlt', alloc.newf64)
numop('Abs', 'abs')
numop('Sqrt', 'sqrt')
callmop('SetMeta', require('gc').setmeta)
numop('Floor', 'floor')
callmop('Sin', rt.sin)
callmop('Cos', rt.cos)
callmop('Tan', rt.tan)
callmop('Asin', rt.asin)
callmop('Acos', rt.acos)
callmop('Atan', rt.atan)
callmop('Atan2', rt.atan2)
callmop('Exp', rt.exp)
callmop('Log', rt.log)
numop('Ceil', 'ceil')
defEmit('FltFitsInt', {'f64'}, function(f, mop, ctx, x)
	f:tee(x)
	f:f64(-0x1p63)
	f:ge()
	f:load(x)
	f:f64(0x1p63)
	f:lt()
	f:band()
end)
defEmit('FltIsInt', {'f64'}, function(f, mop, ctx, x)
	f:tee(x)
	f:load(x)
	f:floor()
	f:eq()
	f:load(x)
	f:f64(-0x1p63)
	f:ge()
	f:band()
	f:load(x)
	f:f64(0x1p63)
	f:lt()
	f:band()
end)
defEmit('I31', function(f) f:refi31() end)
defEmit('Extend', function(f) f:i64extends() end)
defEmit('StrByte', {'i32'}, function(f, mop, ctx, i)
	f:store(i)
	f:structget(str, 'bytes')
	f:load(i)
	f:arrayget(bytes, false)
end)
defEmit('OneByte', {'i32'}, function(f, mop, ctx, i)
	f:store(i)
	f:loadg(_string.onebyte)
	f:load(i)
	f:arrayget(alloc.vals)
end)
callmop('TblGetI', _table.tblgeti)
callmop('VargGet', frame.varg)
-- In & SetOut use the wasm locals the inlining piece gives in ctx.inargs & ctx.outs, Bail branches to its ctx.bail
defEmit('In', function(f, mop, ctx)
	f:load(assert(ctx.inargs, 'In outside an inlined builtin')[mop[1]])
end)
defMop('SetOut', function(mop, ctx)
	resolve(ctx, mop[2])
	cg(ctx, function(f)
		f:store(ctx.outs[mop[1]])
	end)
end)
defMop('SetOutN', function(mop, ctx)
	resolve(ctx, mop[1])
	cg(ctx, function(f)
		f:store(ctx.outn[mop[1].out])
	end)
end)
defMop('Bail', function(mop, ctx)
	cg(ctx, function(f)
		f:br(ctx.bail)
		f:unreach()
		ctx.js.dead = true
	end)
end)
defEmit('Flt64Int', function(f) f:i64truncs() end)
defEmit('Int64Flt', function(f) f:f64converts() end)
-- Push & Pop are written out here rather than calling tmppush & tmppop, the engine doesn't inline them into eval
-- In JIT code they're gaps, see jitpieces
defEmit('Push', {'obj', 'i32'}, function(f, mop, ctx, v, n)
	local js = ctx.js
	if js then
		f:gap{ kind = 'push', sp = js.sp, facts = factsof(mop[1]) }
		f:pop()
		js.sp = js.sp + 1
		js.top = math.max(js.top, js.sp)
		return
	end
	f:store(v)
	stackfield(f, 'len')
	f:tee(n)
	stackfield(f, 'arr')
	f:arraylen()
	f:geu()
	f:iff(function()
		f:i32(1)
		f:call(_stack.reserve)
	end)
	stackfield(f, 'arr')
	f:load(n)
	f:load(v)
	f:arrayset(vals)
	f:loadg(gstack)
	f:load(n)
	addk(f, 1)
	f:structset(stack, 'len')
end)
defEmit('Pop', {'i32', 'vals'}, function(f, mop, ctx, n, a)
	local js = ctx.js
	if js then
		f:gap{ kind = 'pop', sp = js.sp }
		f:push(V)
		js.sp = js.sp - 1
		js.low = math.min(js.low, js.sp)
		return
	end
	stackfield(f, 'arr')
	f:tee(a)
	stackfield(f, 'len')
	addk(f, -1)
	f:tee(n)
	f:arrayget(vals)
	-- slots past len are nil
	f:load(a)
	f:load(n)
	f:refnull(M.heap.eq)
	f:arrayset(vals)
	f:loadg(gstack)
	f:load(n)
	f:structset(stack, 'len')
end)
defEmit('Peek', function(f, mop, ctx)
	local js = ctx.js
	if js then
		f:gap{ kind = 'peek', sp = js.sp }
		f:push(V)
		js.low = math.min(js.low, js.sp - 1)
		return
	end
	f:i32(1)
	f:call(nthtmp)
end)
defMop('Saw', function(mop, ctx)
	if ctx.jit or ctx.hooked then
		return
	end
	local v = newreg(ctx, 'obj')
	resolve(ctx, mop[1])
	cg(ctx, function(f)
		f:store(v.r)
		f:load(ctx.fn.r)
		f:load(ctx.pc.r)
		f:load(v.r)
		f:call(frame.sawtype)
	end)
end)
defMop('SawIdx', function(mop, ctx)
	if ctx.jit or ctx.hooked then
		return
	end
	local v, t, k = newreg(ctx, 'obj'), newreg(ctx, 'obj'), newreg(ctx, 'obj')
	resolve(ctx, mop[1])
	resolve(ctx, mop[2])
	resolve(ctx, mop[3])
	cg(ctx, function(f)
		f:store(k.r)
		f:store(t.r)
		f:store(v.r)
		f:load(ctx.fn.r)
		f:load(ctx.pc.r)
		f:load(v.r)
		f:load(t.r)
		f:load(k.r)
		f:call(frame.sawidx)
	end)
end)
defMop('SawTbl', function(mop, ctx)
	if ctx.jit or ctx.hooked then
		return
	end
	local t = newreg(ctx, 'tbl')
	resolve(ctx, mop[1])
	cg(ctx, function(f)
		f:store(t.r)
		f:load(ctx.fn.r)
		f:load(ctx.pc.r)
		f:load(t.r)
		f:call(frame.sawtbl)
	end)
end)
-- JIT only: a value known to be of a type, it's the value
defEmit('Known', function() end)
-- JIT only, the typed ops' mops (microbc's tops). rep is how jit.lua numbers the types: 1 i64, 2 f64
local reps = { i64 = 1, f64 = 2 }
defEmit('PopN', function(f, mop, ctx)
	local js = assert(ctx.js, 'PopN outside the JIT')
	f:gap{ kind = 'pop', sp = js.sp, rep = reps[mop[1]] }
	f:push(microTypeToWasmType(mop[1]))
	js.sp = js.sp - 1
	js.low = math.min(js.low, js.sp)
end)
defEmit('PushN', function(f, mop, ctx)
	local js = assert(ctx.js, 'PushN outside the JIT')
	f:gap{ kind = 'push', sp = js.sp, rep = reps[mop[1].out] }
	f:pop()
	js.sp = js.sp + 1
	js.top = math.max(js.top, js.sp)
end)
defEmit('PushGuardF', function(f, mop, ctx)
	local js = assert(ctx.js, 'PushGuardF outside the JIT')
	f:gap{ kind = 'push', sp = js.sp }
	f:pop()
	f:gap{ kind = 'guard', sp = js.sp + 1, rep = reps.f64, inner = f.scope - ctx.jitroot }
	js.sp = js.sp + 1
	js.top = math.max(js.top, js.sp)
end)
defEmit('ConstN', function(f, mop, ctx)
	assert(ctx.js, 'ConstN outside the JIT')
	f:gap{ kind = 'const', mop[1], rep = reps[mop[2]] }
	f:push(microTypeToWasmType(mop[2]))
end)
-- Where a SetPc goes, for the JIT: { 'arg', k } is the 4 byte arg k bytes past the opcode,
-- { 'pc', k } is k bytes past the opcode
local function jittarget(node)
	local m = microbc.mops
	if node.op == m.Arg then
		return { 'arg', node[1] * 4 }
	elseif node.op == m.ArgAt then
		return { 'arg', node[1] }
	elseif node.op == m.Add and node[1].op == m.Pc and node[2].op == m.Int then
		return { 'pc', node[2][1] }
	end
	error('SetPc: the JIT needs a target read from the bytecode')
end
-- eval's jump to the pc in outpc. Jumps back go to the end of eval's loop, see jumpback in mkeval
local function evaljump(f, ctx, scopes)
	f:load(ctx.outpc.r)
	f:load(ctx.pc.r)
	f:ltu()
	f:brif(ctx.jumpback)
	f:load(ctx.outpc.r)
	f:store(ctx.pc.r)
	f:br(scopes.nop)
end
defMop('SetPc', function(mop, ctx)
	if ctx.jit then
		-- the JIT makes this a branch to the target op
		local t = jittarget(mop[1])
		cg(ctx, function(f)
			f:gap{ kind = 'jmp', t[1], t[2], inner = f.scope - ctx.jitroot, sp = ctx.js.sp }
			f:unreach()
			ctx.js.dead = true
		end)
		return
	end
	if ctx.outlined then
		-- an op in its own func gives eval the pc, see evalops
		resolve(ctx, mop[1])
		cg(ctx, function(f, scopes)
			f:store(ctx.pc.r)
			f:br(scopes.nop)
		end)
		return
	end
	resolve(ctx, mop[1])
	cg(ctx, function(f, scopes)
		f:store(ctx.outpc.r)
		evaljump(f, ctx, scopes)
	end)
end)
-- Arg n is the nth 4 byte arg after the opcode. pc already points past the opcode.
-- The JIT puts in the value from the bytecode
defEmit('Arg', function(f, mop, ctx)
	if ctx.jit then
		f:gap{ kind = 'arg', mop[1] * 4 }
		f:push(i32)
		return
	end
	f:load(ctx.bc.r)
	f:load(ctx.pc.r)
	addk(f, mop[1] * 4)
	f:call(frame.bcarg)
end)
defEmit('ArgAt', function(f, mop, ctx)
	if ctx.jit then
		f:gap{ kind = 'arg', mop[1] }
		f:push(i32)
		return
	end
	f:load(ctx.bc.r)
	f:load(ctx.pc.r)
	addk(f, mop[1])
	f:call(frame.bcarg)
end)
defEmit('Pc', function(f, mop, ctx)
	if ctx.jit then
		f:gap{ kind = 'pc' }
		f:push(i32)
		return
	end
	f:load(ctx.pc.r)
end)
-- Slot n of the function's consts or frees.
-- eval reads both from the frame's function when it changes frames
local function defVecSlot(name, which)
	defMop(name, function(mop, ctx)
		cg(ctx, function(f)
			f:load(ctx[which].r)
		end)
		resolve(ctx, mop[1])
		cg(ctx, function(f)
			f:arrayget(vals)
		end)
	end)
end
defVecSlot('LoadConst', 'consts')
defVecSlot('LoadFree', 'frees')
-- JIT code: a local's index is Arg(n) or Arg(n) + k. Gives n's byte offset & k
local function jitslot(node)
	local m = microbc.mops
	if node.op == m.Arg then
		return node[1] * 4, 0
	elseif node.op == m.Add and node[1].op == m.Arg and node[2].op == m.Int then
		return node[1][1] * 4, node[2][1]
	end
	error('the JIT needs a local index read from the bytecode')
end
-- Stack slot n, from base (params) or locbase (locals).
-- In JIT code params & locals are wasm locals, see jit.lua
local function defStackSlot(lname, sname, basereg)
	local which = basereg == 'base' and 0 or 1
	defMop(lname, function(mop, ctx)
		if ctx.jit then
			local off, k = jitslot(mop[1])
			cg(ctx, function(f)
				f:gap{ kind = 'lget', off, k, inner = which }
				f:push(V)
			end)
			return
		end
		resolve(ctx, mop[1])
		cg(ctx, function(f)
			f:load(ctx[basereg].r)
			f:add()
			f:call(sget)
		end)
	end)
	defMop(sname, function(mop, ctx)
		if ctx.jit then
			local off, k = jitslot(mop[1])
			resolve(ctx, mop[2])
			cg(ctx, function(f)
				f:gap{ kind = 'lset', off, k, inner = which }
				f:pop()
			end)
			return
		end
		resolve(ctx, mop[1])
		cg(ctx, function(f)
			f:load(ctx[basereg].r)
			f:add()
		end)
		resolve(ctx, mop[2])
		cg(ctx, function(f)
			f:call(sset)
		end)
	end)
end
defStackSlot('LoadLocal', 'StoreLocal', 'locbase')
for i, name in ipairs{ 'Param', 'Local' } do
	local which = i - 1
	defMop('Load' .. name .. 'N', function(mop, ctx)
		assert(ctx.jit, 'typed load outside the JIT')
		local off, k = jitslot(mop[1])
		cg(ctx, function(f)
			f:gap{ kind = 'lget', off, k, inner = which, rep = reps[mop[2]] }
			f:push(microTypeToWasmType(mop[2]))
		end)
	end)
	defMop('Store' .. name .. 'N', function(mop, ctx)
		assert(ctx.jit, 'typed store outside the JIT')
		local off, k = jitslot(mop[1])
		resolve(ctx, mop[2])
		cg(ctx, function(f)
			f:gap{ kind = 'lset', off, k, inner = which, rep = reps[mop[2].out] }
			f:pop()
		end)
	end)
end
defStackSlot('LoadParam', 'StoreParam', 'base')
-- Not nil & not false
defEmit('Truthy', {'obj'}, function(f, mop, ctx, v)
	f:tee(v)
	f:refisnull()
	f:load(v)
	alloc.lfalse(f)
	f:refeq()
	f:bor()
	f:eqz()
end)
numop('Eq', 'eq')
numop('Lt', 'lt', 'lts')
numop('Le', 'le', 'les')
numop('Gt', 'gt', 'gts')
numop('Ge', 'ge', 'ges')
numop('Add', 'add')
numop('Sub', 'sub')
numop('Mul', 'mul')
numop('Div', 'div', 'divs')
numop('BAnd', 'band')
numop('BOr', 'bor')
numop('BXor', 'xor')
numop('And', 'band')
numop('Or', 'bor')
defMop('Negate', function(mop, ctx)
	if isfloat(mop[1].out) then
		resolve(ctx, mop[1])
		cg(ctx, function(f)
			f:neg()
		end)
	else
		-- ints have no neg op: 0 - x
		cg(ctx, function(f)
			f:i64(0)
		end)
		resolve(ctx, mop[1])
		cg(ctx, function(f)
			f:sub()
		end)
	end
end)
-- Lua's // and %: round toward minus infinity, so the remainder takes the divisor's sign.
-- An int divisor of 0 is caught before these. x // -1 is -x & x % -1 is 0, wasm traps on minint / -1
defEmit('IDiv', {'i64', 'i64'}, function(f, mop, ctx, ra, rb)
	if isfloat(mop[1].out) then
		f:div()
		f:floor()
		return
	end
	f:store(rb)
	f:store(ra)
	f:load(rb)
	f:i64(-1)
	f:eq()
	f:iff(i64, function()
		f:i64(0)
		f:load(ra)
		f:sub()
	end, function()
		f:load(ra)
		f:load(rb)
		f:divs()
		-- subtract 1 when there's a remainder & the signs differ
		f:load(ra)
		f:load(rb)
		f:rems()
		f:i64(0)
		f:ne()
		f:load(ra)
		f:load(rb)
		f:xor()
		f:i64(0)
		f:lts()
		f:band()
		f:i64extendu()
		f:sub()
	end)
end)
defEmit('Mod', {'i64', 'i64', 'f64', 'f64'}, function(f, mop, ctx, rb, rr, fa, fb)
	if isfloat(mop[1].out) then
		-- like C Lua: fmod, then add b when the remainder is nonzero & its sign differs from b's
		f:store(fb)
		f:store(fa)
		f:load(fa)
		f:load(fb)
		f:call(require('_float').fmod)
		f:store(fa)
		f:load(fa)
		f:load(fb)
		f:add()
		f:load(fa)
		f:load(fa)
		f:f64(0)
		f:gt()
		f:load(fb)
		f:f64(0)
		f:lt()
		f:band()
		f:load(fa)
		f:f64(0)
		f:lt()
		f:load(fb)
		f:f64(0)
		f:gt()
		f:band()
		f:bor()
		f:select()
		return
	end
	f:tee(rb)
	f:rems()
	f:tee(rr)
	-- add b when there's a remainder & its sign differs from b
	f:load(rb)
	f:i64(0)
	f:load(rr)
	f:i64(0)
	f:ne()
	f:load(rr)
	f:load(rb)
	f:xor()
	f:i64(0)
	f:lts()
	f:band()
	f:select()
	f:add()
end)
callmop('Pow', rt.pow)
-- Numeric for setup, like C Lua's forprep. Gives 0 to run the loop, 1 to skip it,
-- 2 when a value isn't a number or step is 0 (ForCoerce then deals with it).
-- Stores the loop's state in stack slots at, at+1 & at+2:
-- ints: init, the last value the loop reaches & step, so the loop never overflows.
-- floats (when init or step isn't an int): init, limit & step, all floats
local forprep = func(V, V, V, i32, i32, function(f, init, limit, step, at)
	local ti, tl, ts = f:locals(i32, 3)
	local i, l, s, n = f:locals(i64, 4)
	local fi, fl, fs = f:locals(f64, 3)
	-- stack slot at+k = what val leaves on the stack
	local function setslot(k, val)
		f:load(at)
		addk(f, k)
		val()
		f:call(sset)
	end
	-- s < 0 or s > 0
	local function stepcmp(cmp)
		f:load(s)
		f:i64(0)
		f[cmp](f)
	end
	f:load(init)
	f:call(typeof)
	f:tee(ti)
	f:load(limit)
	f:call(typeof)
	f:tee(tl)
	f:bor()
	f:load(step)
	f:call(typeof)
	f:tee(ts)
	f:bor()
	-- int is 0 & float is 1, anything else isn't a number
	f:i32(1)
	f:gtu()
	retif(f, 2)
	f:load(ti)
	f:load(ts)
	f:bor()
	f:eqz()
	f:iff(function()
		-- int loop
		intval(f, init)
		f:store(i)
		intval(f, step)
		f:tee(s)
		f:eqz()
		retif(f, 2)
		f:load(tl)
		f:iff(function()
			-- float limit: round towards the loop's start, clip to the int range
			fltval(f, limit)
			f:store(fl)
			stepcmp('lts')
			f:iff(f64, function()
				f:load(fl)
				f:ceil()
			end, function()
				f:load(fl)
				f:floor()
			end)
			f:tee(fl)
			f:f64(9223372036854775808.0)
			f:ge()
			f:iff(function()
				-- too big
				stepcmp('lts')
				retif(f, 1)
				f:i64(math.maxinteger)
				f:store(l)
			end, function()
				f:load(fl)
				f:f64(-9223372036854775808.0)
				f:lt()
				f:iff(function()
					-- too small
					stepcmp('gts')
					retif(f, 1)
					f:i64(math.mininteger)
					f:store(l)
				end, function()
					-- NaN skips the loop
					f:load(fl)
					f:load(fl)
					f:ne()
					retif(f, 1)
					f:load(fl)
					f:i64truncs()
					f:store(l)
				end)
			end)
		end, function()
			intval(f, limit)
			f:store(l)
		end)
		-- n = how many steps after the first, unsigned
		stepcmp('gts')
		f:iff(function()
			f:load(i)
			f:load(l)
			f:gts()
			retif(f, 1)
			f:load(l)
			f:load(i)
			f:sub()
			f:load(s)
			f:divu()
			f:store(n)
		end, function()
			f:load(i)
			f:load(l)
			f:lts()
			retif(f, 1)
			f:load(i)
			f:load(l)
			f:sub()
			-- -(s+1)+1 doesn't overflow for the smallest int
			f:i64(0)
			f:load(s)
			f:i64(1)
			f:add()
			f:sub()
			f:i64(1)
			f:add()
			f:divu()
			f:store(n)
		end)
		setslot(0, function()
			f:load(init)
		end)
		setslot(1, function()
			f:load(i)
			f:load(n)
			f:load(s)
			f:mul()
			f:add()
			f:call(alloc.newi64)
		end)
		setslot(2, function()
			f:load(step)
		end)
		f:i32(0)
		f:ret()
	end)
	-- float loop
	local function tof(v, t, out)
		f:load(t)
		f:iff(f64, function()
			fltval(f, v)
		end, function()
			intval(f, v)
			f:f64converts()
		end)
		f:store(out)
	end
	tof(init, ti, fi)
	tof(limit, tl, fl)
	tof(step, ts, fs)
	f:load(fs)
	f:f64(0)
	f:eq()
	retif(f, 2)
	-- runs when step <= 0 ? init >= limit : limit >= init, so NaN skips it
	f:f64(0)
	f:load(fs)
	f:ge()
	f:iff(i32, function()
		f:load(fi)
		f:load(fl)
		f:ge()
	end, function()
		f:load(fl)
		f:load(fi)
		f:ge()
	end)
	f:eqz()
	retif(f, 1)
	for k, v in ipairs({fi, fl, fs}) do
		setslot(k-1, function()
			f:load(v)
			f:call(alloc.newf64)
		end)
	end
	f:i32(0)
end)
defMop('ForPrep', function(mop, ctx)
	for i=2,4 do
		resolve(ctx, mop[i])
	end
	resolve(ctx, mop[1])
	cg(ctx, function(f)
		f:load(ctx.locbase.r)
		f:add()
		f:call(forprep)
		if ctx.jit then
			-- forprep wrote the 3 locals on the Lua stack, read them into the wasm locals
			local off = jitslot(mop[1])
			f:gap{ kind = 'lload', off, 3, rep = reps[mop[5]] }
		end
	end)
end)
-- Lua shifts are logical. Shifting 64 or more either way gives 0, a negative count shifts the other way
local shl64 = func(i64, i64, i64, function(f, a, n)
	f:load(n)
	f:i64(63)
	f:add()
	f:i64(126)
	f:gtu()
	f:iff(i64, function()
		f:i64(0)
	end, function()
		f:load(n)
		f:i64(0)
		f:ges()
		f:iff(i64, function()
			f:load(a)
			f:load(n)
			f:shl()
		end, function()
			f:load(a)
			f:i64(0)
			f:load(n)
			f:sub()
			f:shru()
		end)
	end)
end)
callmop('Shl', shl64)
defEmit('Shr', {'i64'}, function(f, mop, ctx, rn)
	f:store(rn)
	f:i64(0)
	f:load(rn)
	f:sub()
	f:call(shl64)
end)
defEmit('Str', function(f, mop)
	f:loadg(assert(GS[mop[1]], 'Str: string missing from rt statics'))
end)
callmop('ObjMetalessEq', _obj.eq)
-- x == k for a string k: no __eq, as k isn't a table
defEmit('StrEq', {'obj', 'str'}, function(f, mop, ctx, x, k)
	f:store(k)
	f:tee(x)
	f:reftest(M.ref(str))
	f:iff(i32, function()
		f:load(x)
		f:refcast(R.str)
		f:load(k)
		f:call(_obj.streq)
	end, function()
		f:i32(0)
	end)
end)
defEmit('IsNull', function(f) f:refisnull() end)
defEmit('ForStep', function(f, mop, ctx)
	if ctx.hooked then
		-- the call is made, for its call hook
		f:drop()
		f:drop()
		f:drop()
		f:i32(0)
	else
		f:call(frame.forstep)
	end
end)
defEmit('ForKey', function(f) f:loadg(frame.forkey) end)
defEmit('ForVal', function(f) f:loadg(frame.forval) end)
callmop('BadKey', _obj.badkey)
-- An int within 2^53 of 0 is exact as a float, so it's a float compare. Else cmpifs.
-- For an int const the JIT'd code's range check folds away
defEmit('CmpIF', {'i64', 'f64'}, function(f, mop, ctx, i, x)
	f:store(x)
	f:store(i)
	f:load(i)
	f:i64(1 << 53)
	f:add()
	f:i64(1 << 54)
	f:leu()
	f:iff(i32, function()
		f:load(i)
		f:f64converts()
		f:load(x)
		f[mop[3]](f)
	end, function()
		f:load(i)
		f:load(x)
		f:call(_obj.cmpifs[mop[3]])
	end)
end)
-- metaget & binmeta also take the name's bit in tbl.noflags, known here when the name is a Str
local function metamask(node)
	return node.op == microbc.mops.Str and frame.metabits[node[1]] or 0
end
defEmit('MetaGet', function(f, mop)
	f:i32(metamask(mop[2]))
	f:call(frame.metaget)
end)
defEmit('BinMeta', function(f, mop)
	f:i32(metamask(mop[3]))
	f:call(frame.binmeta)
end)
callmop('IdxWalk', frame.idxget)
callmop('NewIdxWalk', frame.idxset)
-- A table's array slot read inline, idxgeti for the rest: a key past the array part, a nil or a float in farr
defEmit('IdxWalkI', {'obj', 'i64', 'tbl', 'obj'}, function(f, mop, ctx, a, k, t, v)
	f:store(k)
	f:store(a)
	f:block(V, function(done)
		f:block(function(slow)
			if mop[1].out ~= 'tbl' then
				f:load(a)
				f:reftest(M.ref(tbl))
				f:eqz()
				f:brif(slow)
			end
			f:load(a)
			f:refcast(R.tbl)
			f:tee(t)
			f:structget(tbl, 'asize')
			f:i64extendu()
			f:load(k)
			f:i64(1)
			f:sub()
			f:leu()
			f:brif(slow)
			f:load(t)
			f:structget(tbl, 'arr')
			f:load(k)
			f:i32wrap()
			f:i32(1)
			f:sub()
			f:arrayget(vals)
			f:tee(v)
			f:refisnull()
			f:load(v)
			f:loadg(alloc.fmark)
			f:refeq()
			f:bor()
			f:brif(slow)
			f:i32(0)
			f:storeg(frame.idxcall)
			f:load(v)
			f:br(done)
		end)
		f:load(a)
		f:load(k)
		f:call(frame.idxgeti)
	end)
end)
callmop('NewIdxWalkI', frame.idxseti)
callmop('NewIdxWalkIF', frame.idxsetf)
callmop('IdxGetF', frame.idxgetf)
defEmit('IdxFHit', function(f) f:loadg(frame.idxfhit) end)
callmop('IdxWalkS', frame.idxgets)
callmop('NewIdxWalkS', frame.idxsets)
callmop('StrConcat', _string.strconcat)
callmop('StrOf', _string.strof)
defEmit('StrJoin', function(f, mop) f:call(_string.strjoin[#mop]) end)
defEmit('TblFill', function(f, mop) f:call(frame.tblfill[#mop - 1]) end)
callmop('StrSub', _string.substr)
callmop('StrFind', require('stdstr').findw)
callmop('StrMatch', require('stdstr').matchw)
callmop('StrGsub', require('stdstr').gsubw)
defEmit('GsubCount', function(f) f:loadg(require('stdstr').gcount) end)
callmop('GsPut', require('stdstr').gbput)
callmop('GsDone', require('stdstr').gbdone)
defEmit('GsUsed', function(f) f:loadg(require('stdstr').gbused) end)
defEmit('MatchEnd', function(f) f:loadg(require('stdstr').mend) end)
defEmit('MatchLevel', function(f) f:loadg(require('stdstr').mlevel) end)
callmop('MatchCap', require('stdstr').capobj)
callmop('MatchUnf', require('stdstr').capsunf)
callmop('Capture', require('stdstr').capturew)
callmop('GetMeta', frame.getmeta)
callmop('TblNext', _table.tblnextk)
defEmit('NextVal', function(f) f:loadg(_table.nextv) end)
callmop('ToString', _string.numtostr)
callmop('StrNum', require('_lex').strnumv)
callmop('StrMap', require('stdstr').strmapw)
callmop('StrRep', require('stdstr').strrepw)
callmop('TblConcat', require('stdstr').concatall)
callmop('TblRemove', _table.tblremove)
defEmit('Removed', function(f) f:loadg(_table.removed) end)
callmop('TblInsert', _table.tblinsert)
callmop('MakeClosure', frame.makeclosure)
callmop('VargPushN', frame.loadvarg)
callmop('AppendN', frame.appendn)
callmop('AppendVarg', frame.appendvarg)
callmop('ConcatN', frame.concatn)
callmop('VargCount', frame.vargc)
defEmit('IdxSelf', function(f) f:loadg(frame.idxself) end)
defEmit('IdxCalls', function(f) f:loadg(frame.idxcall) end)
defEmit('VargPush', function(f)
	f:call(frame.pushvarg)
	f:drop()
end)
-- A frame helper left the pc to run next on the stack, -1 means the main function returned.
-- The top frame may be a different one now: save pc in it & go back to where eval reads the frame.
-- keep is when this function's frame stays under the new one (a call, not a return or tail call):
-- then JIT code writes its wasm locals back to the Lua stack on the way out
local function switchframe(f, ctx, scopes, keep)
	f:tee(ctx.pc.r)
	f:i32(0)
	f:lts()
	-- an op eval calls out to gives -1 for eval to return 1, see evalops
	retif(f, ctx.outlined and -1 or 1)
	setf(f, 'pc', function() f:load(ctx.pc.r) end)
	if ctx.jit then
		-- back to eval, which reads the frame again
		f:i32(0)
		if keep == 'tail' then
			-- a tail call of one function not from load keeps this frame under the callee's (frame.tailcall),
			-- so leave as a call does & carry on at the Return after it
			f:gap{ kind = 'arg', 4 }
			f:push(i32)
			f:i32(1)
			f:eq()
			f:loadg(gframes)
			f:structget(alloc.frames, 'len')
			f:load(ctx.myat)
			f:i32(df.sizeof)
			f:add()
			f:gtu()
			f:band()
			f:iff(function()
				f:i32(0)
				f:gap{ kind = 'exit', inner = f.scope - ctx.jitroot }
				f:unreach()
			end)
			f:ret()
		elseif keep then
			f:gap{ kind = 'exit', inner = f.scope - ctx.jitroot }
		else
			f:ret()
		end
		f:unreach()
		ctx.js.dead = true
	else
		f:br(ctx.reload)
	end
end
-- JIT code: before pushing onto the Lua stack, the values the JIT kept in locals go there first
local function jitflush(ctx)
	if ctx.jit then
		cg(ctx, function(f)
			-- the block it's in, the JIT can leave out the rest of it (see piece)
			local g = f:gap{ kind = 'flush', sp = ctx.js.sp, inner = f.scope - ctx.jitroot }
			g.sc = f.scopes[f.scope]
		end)
	end
end
-- Push mop's args from the ith on to the Lua stack
local function pushargs(ctx, mop, i)
	for j=i,#mop do
		resolve(ctx, mop[j])
		cg(ctx, function(f)
			f:call(tmppush)
		end)
	end
end
-- Push the prelude's errfn & the string naming the error kind
local function pusherrfn(ctx, kind)
	cg(ctx, function(f)
		f:loadg(frame.errfn)
		f:call(tmppush)
		f:loadg(assert(GS[kind], 'error kind missing from rt statics'))
		f:call(tmppush)
	end)
end
-- Call the function on the Lua stack under its argc args, keeping retc results.
-- It returns to pc + pcoff, a pc in this op's bytecode
local function callmeta(ctx, argc, callty, retc, pcoff)
	cg(ctx, function(f, scopes)
		f:i32(argc)
		f:i32(callty)
		f:i32(retc)
		f:load(ctx.pc.r)
		addk(f, pcoff)
		f:call(frame.callmeta)
		switchframe(f, ctx, scopes, true)
	end)
end
-- Error(kind, operands...): call the prelude's errfn(kind, operands...), which raises the error.
-- Raises 'invalid operation' before errfn is set, or without a kind
defMop('Error', function(mop, ctx)
	jitflush(ctx)
	cg(ctx, function(f, scopes)
		f:loadg(frame.errfn)
		f:refisnull()
		if mop[1] then
			f:iff(function()
				f:loadg(GS['invalid operation'])
				f:call(frame.throw)
				switchframe(f, ctx, scopes)
			end)
			-- only that branch left
			if ctx.js then
				ctx.js.dead = false
			end
		else
			f:drop()
			f:loadg(GS['invalid operation'])
			f:call(frame.throw)
			switchframe(f, ctx, scopes)
		end
	end)
	if mop[1] then
		pusherrfn(ctx, mop[1])
		pushargs(ctx, mop, 2)
		callmeta(ctx, #mop, calltypes.norm, 0, ctx.argoffset)
	end
end)
-- ArgErr(args...): call the prelude's argfn(args...), keeping its 1 result. Raises 'invalid operation' before it's set
defMop('ArgErr', function(mop, ctx)
	jitflush(ctx)
	cg(ctx, function(f, scopes)
		f:loadg(frame.argfn)
		f:refisnull()
		f:iff(function()
			f:loadg(GS['invalid operation'])
			f:call(frame.throw)
			switchframe(f, ctx, scopes)
		end)
		-- only that branch left
		if ctx.js then
			ctx.js.dead = false
		end
		f:loadg(frame.argfn)
		f:call(tmppush)
	end)
	pushargs(ctx, mop, 1)
	callmeta(ctx, #mop, calltypes.norm, 1, ctx.argoffset)
end)
defMop('CallMeta', function(mop, ctx)
	jitflush(ctx)
	pushargs(ctx, mop, 2)
	-- 'none' is a norm call that keeps no results
	local retc = mop[1] == 'none' and 0 or 1
	local callty = assert(calltypes[mop[1] == 'none' and 'norm' or mop[1]], 'CallMeta: unknown call type')
	callmeta(ctx, #mop-2, callty, retc, ctx.argoffset)
end)
-- 3 results, then back to the start of this op
defMop('ForCoerce', function(mop, ctx)
	jitflush(ctx)
	pusherrfn(ctx, 'for')
	pushargs(ctx, mop, 1)
	callmeta(ctx, 4, calltypes.norm, 3, -1)
end)
defMop('CallChain', function(mop, ctx)
	local callty = assert(calltypes[mop[1]], 'CallChain: unknown call type')
	local helper
	if mop[3] then
		helper = mop[2] and frame.tailchainvarg or frame.tailchain
	else
		helper = mop[2] and frame.callchainvarg or frame.callchain
	end
	local r = ctx.jit and newreg(ctx, 'i32')
	cg(ctx, function(f, scopes)
		local function chain()
			f:load(ctx.bc.r)
			f:load(ctx.pc.r)
			f:i32(callty)
			f:call(helper)
		end
		if ctx.jit and not mop[2] and not mop[3] then
			-- args from the bytecode are constants here: retc, how many calls, then each one's arg count.
			-- One call goes to callone, which gives -2 when callchain has to do it
			f:gap{ kind = 'arg', 4 }
			f:push(i32)
			f:i32(1)
			f:eq()
			f:iff(i32, function()
				f:gap{ kind = 'arg', 8 }
				f:push(i32)
				f:gap{ kind = 'arg', 0 }
				f:push(i32)
				f:load(ctx.pc.r)
				addk(f, 12)
				f:i32(callty)
				f:call(frame.callone)
			end, function()
				f:i32(-2)
			end)
			f:tee(r.r)
			f:i32(-2)
			f:eq()
			f:iff(function()
				chain()
				f:store(r.r)
			end)
			f:load(r.r)
		else
			if not ctx.jit and not ctx.hooked and not mop[2] then
				f:load(ctx.fn.r)
				f:load(ctx.pc.r)
				f:call(frame.sawcall)
			end
			chain()
		end
		switchframe(f, ctx, scopes, mop[3] and 'tail' or true)
	end)
end)
defMop('Ret', function(mop, ctx)
	cg(ctx, function(f, scopes)
		f:call(ctx.jit and frame.retone or frame.retframe)
		switchframe(f, ctx, scopes)
	end)
end)
defMop('RetVarg', function(mop, ctx)
	cg(ctx, function(f, scopes)
		if ctx.jit then
			-- in a direct call, up to JITNRES results on the Lua stack go straight back in frame.dres, see dpop
			f:load(ctx.dargs)
			f:i32(0)
			f:ges()
			f:iff(function()
				for i = 1, alloc.JITNRES do
					f:refnull(M.heap.eq)
					f:storeg(frame.dres[i])
				end
				f:i32(0)
				f:storeg(frame.dresn)
				f:load(ctx.myat)
				f:load(ctx.base.r)
				f:i32(0)
				f:call(frame.dpop)
				f:iff(function()
					f:i32(4)
					f:ret()
				end)
			end)
		end
		f:call(ctx.jit and frame.retone or frame.retframe)
		switchframe(f, ctx, scopes)
	end)
end)
-- JIT code: each branch of an If or Typeck starts from the stack use before it.
-- After, the stack use is that of the branches that didn't leave the op, which have to agree.
-- fallsthru is when there's no else & code can skip all the branches
local function jitbranches(ctx, fallsthru)
	local js = ctx.js
	if not js then
		return function(fn) return fn end, function() end
	end
	local sp0 = js.sp
	local live = {}
	if fallsthru then
		live[1] = sp0
	end
	local function wrap(fn)
		return fn and function()
			js.sp, js.dead = sp0, false
			fn()
			if not js.dead then
				live[#live+1] = js.sp
			end
		end
	end
	local function merge()
		for i = 2, #live do
			assert(live[i] == live[1], 'jit: branches leave the Lua stack at different heights')
		end
		js.sp, js.dead = live[1] or sp0, #live == 0
	end
	return wrap, merge
end
defMop('If', function(mop, ctx)
	resolve(ctx, mop[1])
	local wty = microTypeToWasmType(mop.out)
	local t = genblock(ctx, mop.thenb, wty)
	local e = mop.elseb and genblock(ctx, mop.elseb, wty)
	cg(ctx, function(f, scopes)
		local wrap, merge = jitbranches(ctx, not e)
		f:iff(wty,
			wrap(function()
				t(f, scopes)
			end),
			wrap(e and function()
				e(f, scopes)
			end)
		)
		merge()
	end)
end)
defMop('Select', function(mop, ctx)
	resolve(ctx, mop[1])
	local wty = microTypeToWasmType(mop.out)
	local t = thunk(ctx, function(subctx)
		resolve(subctx, mop[2])
	end)
	local e = thunk(ctx, function(subctx)
		resolve(subctx, mop[3])
	end)
	cg(ctx, function(f, scopes)
		f:iff(wty, function()
			t(f, scopes)
		end, function()
			e(f, scopes)
		end)
	end)
end)
-- In a builtin inlined at a call (ctx.inargc is the call's argc), the type of an arg In(i) has an argty gap
-- first. When the types pass knows the arg is an int or a float, jit.lua writes the type there & leaves out
-- the skip bytes after the gap, the code that works out the type
defMop('Typeck', function(mop, ctx)
	local n = #mop
	local rs = {}
	for i=1,n do
		rs[i] = newreg(ctx, 'i32')
		local v = newreg(ctx, 'obj')
		local node = mop[i]
		resolve(ctx, node)
		cg(ctx, function(f)
			f:store(v.r)
			local argc = ctx.inargc
			if argc and node.op == microbc.mops.In then
				-- the arg's slot from the op's start, like a pop gap's sp - 1
				local g = f:gap{ kind = 'argty', sp = node[1] - argc - 1 }
				typeofv(f, v.r)
				g.skip = #f.bcode - g.pos
				assert(g.skip < 256, 'argty: type code too long for its gap')
			else
				typeofv(f, v.r)
			end
			f:store(rs[i].r)
		end)
	end
	local wty = microTypeToWasmType(mop.out)
	local cases = mop.cases
	local bodies = {}
	for i, case in ipairs(cases) do
		bodies[i] = genblock(ctx, case.block, wty)
	end
	local default = mop.default and genblock(ctx, mop.default, wty)
	cg(ctx, function(f, scopes)
		local wrap, merge = jitbranches(ctx, not default)
		-- if case 1 then ... else if case 2 then ... else default
		local function rec(i)
			local case = cases[i]
			if not case then
				if default then
					wrap(function() default(f, scopes) end)()
				end
				return
			end
			for j=1,n do
				f:load(rs[j].r)
				f:i32(case.tys[j])
				f:eq()
				if j > 1 then
					f:band()
				end
			end
			f:iff(wty, wrap(function()
				bodies[i](f, scopes)
			end), (cases[i+1] or default) and function()
				rec(i+1)
			end)
		end
		rec(1)
		merge()
	end)
end)

-- Builtins written in wasm. Reads its own 1 byte arg: which builtin, numbered by rt/sys.lua
defMop('Syscall', function(mop, ctx)
	cg(ctx, function(f, scopes)
		-- required here: these modules require vm
		local std = require 'std'
		local stdcoro = require 'stdcoro'
		local stddebug = require 'stddebug'
		local stdmath = require 'stdmath'
		local stdstr = require 'stdstr'

		-- Each builtin is a wasm func to call, or a function that writes its code inline.
		-- { sw = fn } is a builtin that may switch frames: fn gets the pc after the syscall
		-- & returns the pc to run next, the way call ops do.
		-- { err = fn } is one that switches frames only on a bad arg, see frame.raise
		local impl = {
			pcall = { sw = std.pcall },
			xpcall = { sw = std.xpcall },
			_fn_set_info = std.fn_set_info,
			_fn_info = std.fn_info,
			_frame = std.frame,
			_seterrfns = std.seterrfns,
			select = { sw = std.select },
			error = { sw = std.error },
			rawset = { err = std.rawset },
			next = { err = std.next },
			string_byte = { err = std.string_byte },
			string_char = { err = std.string_char },
			coro_status = stdcoro.coro_status,
			coro_running = stdcoro.coro_running,
			coro_create = { err = stdcoro.coro_create },
			coro_resume = { sw = stdcoro.coro_resume },
			coro_yield = { sw = stdcoro.coro_yield },
			assert = { err = std.assert },
			debug_getmetatable = stddebug.debug_getmetatable,
			debug_setmetatable = { err = stddebug.debug_setmetatable },
			math_sin = { err = stdmath.math_sin },
			math_cos = { err = stdmath.math_cos },
			math_tan = { err = stdmath.math_tan },
			math_asin = { err = stdmath.math_asin },
			math_acos = { err = stdmath.math_acos },
			math_exp = { err = stdmath.math_exp },
			math_log = { err = stdmath.math_log },
			math_atan = { err = stdmath.math_atan },
			math_max = { err = stdmath.math_max },
			math_min = { err = stdmath.math_min },
			_fn_set_localc = std.fn_set_localc,
			_fn_set_paramc = std.fn_set_paramc,
			_fn_set_isdotdotdot = std.fn_set_isdotdotdot,
			_fn_set_bc = std.fn_set_bc,
			_fn_set_frees = std.fn_set_frees,
			_fn_set_consts = std.fn_set_consts,
			_vec_new = std.vec_new,
			_fn_new = std.fn_new,
			_objid = std.objid,
			_upvalid = std.upvalid,
			_upval = std.upval,
			_fdepth = std.fdepth,
			_slot = std.slot,
			string_sub = { err = std.string_sub },
			_reinterp = std.reinterp,
			_host = std.host,
			table_unpack = { err = std.table_unpack },
			table_insert = { err = std.table_insert },
			_lex = std.lexgen,
			_tonum = std.tonum,
			_fmod = std.fmod,
			_compile = std.compile,
			_strmap = stdstr.strmap,
			_strrep = stdstr.strrep,
			_concat = stdstr.concat,
			_match = stdstr.match,
			_capture = stdstr.capture,
			_captures = stdstr.captures,
			_fltdigits = stdstr.fltdigits,
			_fmtint = stdstr.fmtint,
			_findplain = stdstr.findplain,
			_tbclist = stdcoro.tbclist,
			_corodetach = stdcoro.corodetach,
			_coroexit = { sw = stdcoro.coroexit },
			_cororeset = stdcoro.cororeset,
			_clua = std.clua,
			_gsub = stdstr.gsub,
			_find = stdstr.find,
			_smatch = stdstr.smatch,
			_sfind = stdstr.sfind,
			_gmstep = stdstr.gmstep,
			string_format = { err = stdstr.fmt },
			_gsput = stdstr.gsput,
			_tostr = std.tostr,
			_sort = std.sort,
			_tremove = std.tremove,
			_dump = stdstr.dump,
			_fn_get = std.fn_get,
			_gcsync = std.gcsync,
			_gc = std.gc,
			_gcfn = require('gc').setgcfn,
			_gccount = require('gc').gccount,
			_tblnew = std.tblnew,
			_udnew = std.udnew,
			_hook = { sw = std.hook },
			_random = function()
				f:call(rt.random)
				f:call(alloc.newf64)
				f:call(tmppush)
			end,
		}

		local function syscall(nop)
			local cases = {}
			for i, name in ipairs(require 'sys') do
				local body = assert(impl[name], 'Syscall has no impl: ' .. name)
				cases[#cases+1] = i-1
				cases[#cases+1] = function()
					if type(body) == 'function' then
						body()
					elseif type(body) == 'table' and rawget(body, 'sw') then
						f:load(ctx.pc.r)
						f:call(body.sw)
						switchframe(f, ctx, scopes)
					elseif type(body) == 'table' and rawget(body, 'err') then
						f:call(body.err)
						f:loadg(frame.raised)
						f:iff(function()
							f:i32(0)
							f:storeg(frame.raised)
							f:loadg(frame.raisepc)
							switchframe(f, ctx, scopes)
						end)
						if ctx.js then
							ctx.js.dead = false
						end
					else
						f:call(body)
					end
					brnop(f, ctx, nop)
				end
			end
			f:switch(function()
				f:load(ctx.bc.r)
				f:load(ctx.pc.r)
				f:arrayget(bytes, false)
				f:load(ctx.pc.r)
				addk(f, 1)
				f:store(ctx.pc.r)
				-- builtins may look at the frame's pc
				setf(f, 'pc', function() f:load(ctx.pc.r) end)
			end, table.unpack(cases))
			f:unreachable()
		end
		-- JIT code has no block ending right after the op to branch to, so it makes one
		if ctx.jit then
			f:block(syscall)
		else
			syscall(scopes.nop)
		end
	end)
end)

-- debug.sethook. Event bits, as in a coro's hookmask & what hookstep gives the prelude's hookfn.
-- VRET comes with RET when the op returns the varargs, which aren't on the stack yet
local HCALL, HRET, HLINE, HCOUNT, HVRET = 1, 2, 4, 8, 16
-- A coro with a hook mask runs in hookeval, a copy of eval that calls this before each op of the top frame,
-- which runs fn & is at pc. Gives the events due: call at a frame's first op, return at a return op,
-- & in functions from load (their info is a table) line at each op & count when the coro's hookleft runs out.
-- The prelude's hookfn works out which to show.
-- None while a hook runs: hookn is the frames' length when hookfn was called, the hook's frames are past it.
-- When hookfn is done it makes hookn -1-n: once it has returned, the op it was called before runs without being
-- checked again.
-- Gives -2 to run the op, else calls hookfn(events) & gives the pc to run next, like a frame helper
local hookstep = func(i32, i32, R.functy, i32, function(f, pc, op, fn)
	local co = f:locals(R.coro)
	local n, hn, mask, ev, left = f:locals(i32, 5)
	local function addev(bits)
		f:load(ev)
		f:i32(bits)
		f:bor()
		f:store(ev)
	end
	local function goon()
		f:i32(-2)
		f:ret()
	end
	f:loadg(gframes)
	f:structget(frames, 'len')
	f:store(n)
	f:loadg(oluastack)
	f:tee(co)
	f:structget(coro, 'hookn')
	f:tee(hn)
	f:i32(alloc.NOHOOK)
	f:ne()
	f:iff(function()
		f:load(hn)
		f:i32(0)
		f:ges()
		f:iff(function()
			-- a hook is running, or an error left it
			f:load(n)
			f:load(hn)
			f:gts()
			f:iff(goon)
			f:load(co)
			f:i32(alloc.NOHOOK)
			f:structset(coro, 'hookn')
		end, function()
			-- hookfn is done: none till it has returned, then skip the op it ran before
			f:i32(-1)
			f:load(hn)
			f:sub()
			f:tee(hn)
			f:load(n)
			f:lts()
			f:iff(goon)
			f:load(co)
			f:i32(alloc.NOHOOK)
			f:structset(coro, 'hookn')
			f:load(hn)
			f:load(n)
			f:eq()
			f:iff(goon)
		end)
	end)
	f:loadg(frame.hookfn)
	f:refisnull()
	f:iff(goon)
	f:load(co)
	f:structget(coro, 'hookmask')
	f:store(mask)
	f:load(fn)
	f:structget(functy, 'info')
	f:call(typeof)
	f:i32(types.tbl)
	f:eq()
	f:iff(function()
		f:load(mask)
		f:i32(HCOUNT)
		f:band()
		f:eqz()
		f:eqz()
		-- ops C Lua has no instruction for don't count: reading & writing locals, which are its registers, boxing,
		-- & Dup & Swap
		f:load(op)
		f:i32(64)
		f:ltu()
		f:iff(i32, function()
			local m = 0
			for _, o in ipairs{ ops.LoadLocal, ops.LoadParam, ops.LoadParamBox, ops.LoadLocalBox, ops.BoxParam,
					ops.BoxLocal, ops.StoreLocal, ops.StoreParam, ops.Dup, ops.Swap } do
				assert(o < 64)
				m = m | 1 << o
			end
			f:i64(m)
			f:load(op)
			f:i64extendu()
			f:shru()
			f:i32wrap()
			f:i32(1)
			f:band()
		end, function()
			f:i32(0)
		end)
		f:eqz()
		f:band()
		f:iff(function()
			f:load(co)
			f:load(co)
			f:structget(coro, 'hookleft')
			f:i32(1)
			f:sub()
			f:tee(left)
			f:i32(0)
			f:les()
			f:iff(i32, function()
				addev(HCOUNT)
				f:load(co)
				f:structget(coro, 'hookcount')
			end, function()
				f:load(left)
			end)
			f:structset(coro, 'hookleft')
		end)
		f:load(mask)
		f:i32(HLINE)
		f:band()
		f:load(ev)
		f:bor()
		f:store(ev)
	end)
	-- a frame's first op. SEENBIT keeps a jump back to pc 0 from counting
	f:load(mask)
	f:i32(HCALL)
	f:band()
	f:load(pc)
	f:eqz()
	f:band()
	f:iff(function()
		getf(f, 'extra')
		f:i32(frame.SEENBIT)
		f:band()
		f:eqz()
		f:iff(function()
			setf(f, 'extra', function()
				getf(f, 'extra')
				f:i32(frame.SEENBIT)
				f:bor()
			end)
			addev(HCALL)
		end)
	end)
	f:load(mask)
	f:i32(HRET)
	f:band()
	f:iff(function()
		f:load(op)
		f:i32(ops.Return)
		f:eq()
		f:iff(function()
			addev(HRET)
		end)
		f:load(op)
		f:i32(ops.ReturnVarg)
		f:eq()
		f:iff(function()
			addev(HRET | HVRET)
		end)
	end)
	f:load(ev)
	f:eqz()
	f:iff(goon)
	f:load(co)
	f:load(n)
	f:structset(coro, 'hookn')
	f:loadg(frame.hookfn)
	f:call(tmppush)
	f:load(ev)
	f:refi31()
	f:call(tmppush)
	f:i32(1)
	f:i32(calltypes.norm)
	f:i32(0)
	f:load(pc)
	f:call(frame.callmeta)
end)

-- The interpreter. hooked makes hookeval, which runs hooks & never JIT'd code.
-- Each switches to the other when it reads a frame & the running coro's hook mask says to,
-- passing on its budget in evalbudget. 0 when the host starts eval.
-- floor is 0 when the host calls it: it gives 1 when main returned, 0 to go back to the host.
-- Else JIT'd code called it to run the frame at floor (see jitpieces' runframes): it gives 0 once that frame is
-- gone or the Lua stack changed, 1 when main returned, 2 to go back to the host
local eval, hookeval
local evalbudget = M.global(i32, true)

-- Rare ops get a func of their own that eval & hookeval call, so each has less code for V8 to compile.
-- The func takes eval's locals & gives the pc to go on at, -2 when the top frame changed (eval reads it again),
-- or -1 when main returned (eval returns 1). Ops with a short version in microbc's evalfast also get one,
-- which runs when the short version gets to a Slow.
local outlined = {
	'Syscall', 'Concat', 'LoadFunc', 'ErrNNil', 'ToStr',
	'LoadVarg', 'VargCount', 'AppendVarg', 'ReturnVarg', 'CallVarg', 'ReturnCallVarg', 'AppendCallVarg',
	'BAnd', 'BOr', 'BXor', 'Shl', 'Shr', 'BNot', 'IDiv', 'Mod', 'Pow',
	'BType', 'BMathType', 'BRawequal', 'BRawlen', 'BRawget', 'BMathAbs', 'BMathFloor', 'BMathCeil', 'BMathSqrt',
	'BSetmetatable',
}
-- fullout: ops eval only calls out to. outlinedop: those & the ops with a short version in eval
local fullout, outlinedop = {}, {}
for _, name in ipairs(outlined) do
	fullout[assert(ops[name], name)] = true
	outlinedop[ops[name]] = true
end
for op in pairs(microbc.evalfast) do
	outlinedop[op] = true
end
for op in pairs(outlinedop) do
	evalops[op] = func(i32, i32, i32, R.bytes, R.vals, R.vals, R.functy, i32,
	function(f, base, locbase, pc, bc, consts, frees, fn)
		local ctx = mkcgctx(f, {
			base = base, locbase = locbase, bc = bc, pc = pc, consts = consts, frees = frees, fn = fn,
		})
		ctx.outlined = true
		local emit = genOp(ctx, op)
		for _, wty in ipairs(ctx.regtys) do
			local regdef = ctx.regdef[wty]
			local rs = table.pack(f:locals(wty, #regdef))
			for i=1,#regdef do
				regdef[i].r = rs[i]
			end
		end
		f:block(function(reload)
			ctx.reload = reload
			f:block(function(nop)
				emit({ nop = nop })
			end)
			f:load(pc)
			f:ret()
		end)
		f:i32(-2)
	end)
end

defMop('Slow', function(mop, ctx)
	for i=1,#mop do
		resolve(ctx, mop[i])
		cg(ctx, function(f)
			f:call(tmppush)
		end)
	end
	cg(ctx, function(f)
		f:br(ctx.slow)
	end)
end)

local function mkeval(hooked) return func(i32, i32, function(f, floor)
	local base, locbase, pc, at = f:locals(i32, 4)
	local bc = f:locals(R.bytes)
	local consts, frees = f:locals(R.vals, 2)
	local farr = f:locals(R.i32s)
	local fn = f:locals(R.functy)
	-- Counted down by jumps back & frame switches, see jumpback. At 0 go back to the host, so it can do other work
	local budget = f:locals(i32)
	-- the pc a SetPc or a func in evalops gave
	local outpc = f:locals(i32)

	local L = {
		base = base, locbase = locbase, bc = bc, pc = pc, consts = consts, frees = frees, fn = fn,
		budget = budget, outpc = outpc, hooked = hooked,
	}
	local ctx = mkcgctx(f, L)

	-- Ops only branch to nop, slow or jumpback, so their order doesn't matter
	local switchparams = {}
	-- ops whose br_table entry goes straight to slow
	local slowops = {}
	local oplist = {}
	for op in pairs(microbc.ops) do
		oplist[#oplist+1] = op
	end
	table.sort(oplist)
	for _, op in ipairs(oplist) do
		if fullout[op] then
			slowops[#slowops+1] = op
		else
			switchparams[#switchparams+1] = op
			switchparams[#switchparams+1] = genOp(ctx, op, microbc.evalfast[op])
		end
	end
	switchparams[#switchparams+1] = 'nop'
	local handled = {}
	for i=1,#switchparams,2 do
		handled[switchparams[i]] = true
	end
	for _, op in ipairs(slowops) do
		handled[op] = true
	end
	for name, op in pairs(ops) do
		if not handled[op] then
			error('no handler for op ' .. name .. ': ' .. tostring(microbc.broken[op]))
		end
	end

	-- Registers microbc asked for during genOp
	for _, wty in ipairs(ctx.regtys) do
		local regdef = ctx.regdef[wty]
		local rs = table.pack(f:locals(wty, #regdef))
		for i=1,#regdef do
			regdef[i].r = rs[i]
		end
	end

	local code = f:locals(R.jitfty)
	local jr = f:locals(i32)
	-- 1 when JIT code gave back 3: run the top frame here until it switches frames or jumps back
	local nojit = f:locals(i32)
	-- hookstep's result
	local hk = f:locals(i32)
	-- the Lua stack the frame at floor is on
	local fstack = f:locals(R.stack)
	f:loadg(gstack)
	f:store(fstack)
	f:load(floor)
	f:eqz()
	f:iff(function()
		-- the host started this, so nothing is on the wasm stack: a safe time for gc.lua to collect
		f:call(require('gc').autogc)
		f:i32(0)
		f:storeg(frame.jitdepth)
		f:i32(0x10000)
		f:storeg(frame.jitfuel)
	end)
	-- in bytes of bytecode
	f:loadg(evalbudget)
	f:tee(budget)
	f:eqz()
	f:iff(function()
		f:i32(0x40000)
		f:store(budget)
	end)
	f:i32(0)
	f:storeg(evalbudget)
	f:loop(function(reload)
		-- ops that switch frames come back here. Other ops leave the frame alone,
		-- so its fields stay in locals & pc is only saved in the frame when leaving
		ctx.reload = reload
		f:load(floor)
		f:iff(function()
			frame.ftop(f, farr, at)
			f:load(at)
			f:load(floor)
			f:lts()
			f:loadg(gstack)
			f:load(fstack)
			f:refeq()
			f:eqz()
			f:bor()
			f:iff(function()
				f:i32(0)
				f:ret()
			end)
		end)
		f:loadg(oluastack)
		f:structget(coro, 'hookmask')
		if hooked then
			f:eqz()
		end
		f:iff(function()
			f:load(budget)
			f:storeg(evalbudget)
			f:load(floor)
			f:retcall(hooked and eval or hookeval)
		end)
		-- a frame switch costs about as much as a few ops. pc is in the frame already
		f:load(budget)
		f:i32(8)
		f:sub()
		f:tee(budget)
		f:i32(0)
		f:les()
		f:iff(function()
			f:i32(2)
			f:i32(0)
			f:load(floor)
			f:select()
			f:ret()
		end)
		frame.ftop(f, farr, at)
		frame.frd(f, farr, at, 'base')
		f:tee(base)
		frame.frd(f, farr, at, 'locals')
		f:add()
		f:store(locbase)
		frame.frd(f, farr, at, 'pc')
		f:store(pc)
		-- the function is at base-1
		f:load(base)
		f:i32(1)
		f:sub()
		f:call(sget)
		f:refcast(R.functy)
		f:tee(fn)
		f:structget(functy, 'bc')
		f:store(bc)
		f:load(fn)
		f:structget(functy, 'consts')
		f:store(consts)
		f:load(fn)
		f:structget(functy, 'frees')
		f:store(frees)

		if not hooked then
			-- run the function's JIT'd code if it has some, else count towards making it
			f:load(fn)
			f:load(pc)
			f:call(hotcode)
			f:tee(code)
			f:refisnull()
			f:eqz()
			f:load(nojit)
			f:eqz()
			f:band()
			f:iff(function()
				f:load(base)
				f:load(locbase)
				f:load(pc)
				f:load(bc)
				f:load(consts)
				f:load(frees)
				pushnoargs(f)
				f:load(code)
				f:callref(alloc.jitfty)
				f:tee(jr)
				f:i32(3)
				f:eq()
				f:iff(function()
					-- the JIT'd code can't start at the top frame's pc, see jit.lua
					f:i32(1)
					f:store(nojit)
					f:br(reload)
				end)
				f:load(jr)
				f:iff(function()
					-- main returned, or out of budget. pc is in the frame already
					f:load(jr)
					f:load(jr)
					f:i32(1)
					f:eq()
					f:load(floor)
					f:select()
					f:ret()
				end)
				-- it switched frames
				f:br(reload)
			end)
			f:i32(0)
			f:store(nojit)
		end

		f:loop(function(loop)
			f:block(function(jumpback)
				ctx.jumpback = jumpback
				f:block(function(slow)
					ctx.slow = slow
					local params = { table.unpack(switchparams) }
					params[#params+1] = { table.unpack(slowops) }
					table.insert(params[#params], slow)
					if hooked then
						f:load(pc)
						f:load(bc)
						f:load(pc)
						f:arrayget(bytes, false)
						f:load(fn)
						f:call(hookstep)
						f:tee(hk)
						f:i32(-2)
						f:ne()
						f:iff(function()
							f:load(hk)
							f:store(pc)
							setf(f, 'pc', function() f:load(pc) end)
							f:br(reload)
						end)
					end
					f:switch(function(scopes)
						-- switch bc[pc++]
						f:load(bc)
						f:load(pc)
						f:arrayget(bytes, false)
						f:load(pc)
						addk(f, 1)
						f:store(pc)
					end, table.unpack(params))
					f:br(loop)
				end)
				-- slow: the op's func in evalops runs it, the opcode is at pc - 1
				f:load(base)
				f:load(locbase)
				f:load(pc)
				f:load(bc)
				f:load(consts)
				f:load(frees)
				f:load(fn)
				f:loadg(gevalops)
				f:load(bc)
				f:load(pc)
				addk(f, -1)
				f:arrayget(bytes, false)
				f:arrayget(evalopsarr)
				f:callref(evalfty)
				f:tee(outpc)
				f:i32(0)
				f:ges()
				f:iff(function()
					-- the pc to go on at, below pc for a jump back
					f:load(outpc)
					f:load(pc)
					f:ltu()
					f:brif(jumpback)
					f:load(outpc)
					f:store(pc)
					f:br(loop)
				end)
				f:load(outpc)
				f:i32(-1)
				f:eq()
				retif(f, 1)
				f:br(reload)
			end)
			-- a jump back to outpc: take the bytes jumped over from the budget, about how many ops the loop ran.
			-- At 0 save pc & go back to the host, 2 when JIT'd code called eval
			f:load(budget)
			f:load(outpc)
			f:add()
			f:load(pc)
			f:sub()
			f:tee(budget)
			f:i32(0)
			f:les()
			f:iff(function()
				setf(f, 'pc', function() f:load(outpc) end)
				f:i32(2)
				f:i32(0)
				f:load(floor)
				f:select()
				f:ret()
			end)
			-- go to the JIT'd code once there is some, it can start at any op. hookeval runs none
			if not hooked then
				f:load(fn)
				f:i32(0)
				f:call(hotcode)
				f:refisnull()
				f:eqz()
				f:iff(function()
					setf(f, 'pc', function() f:load(outpc) end)
					f:br(reload)
				end)
			end
			f:load(outpc)
			f:store(pc)
			f:br(loop)
		end)
	end)
	-- eval only leaves by return
	f:unreachable()
end) end
eval, hookeval = mkeval(false), mkeval(true)

-- The JIT's pieces of code. Each op's microcode built like eval's,
-- in a function of the JIT module jm, which imports what it uses from rt.
-- The JIT function's params are base, locbase, pc, bc, consts & frees, the same as eval's locals.
-- Inside an op, pc is the pc after the opcode, like in eval
local function jitpieces(jm)
	local fparams = { i32, i32, i32, R.bytes, R.vals, R.vals, i32 }
	for _ = 1, alloc.JITNARG do
		fparams[#fparams+1] = V
	end
	local f = jm:builder(fparams, { i32 })
	-- dargs & the direct call's args, see dcall
	local dargs = 7
	local ctx = {
		f = f,
		jit = true,
		regdef = {},
		regtys = {},
		base = { r = 1 },
		locbase = { r = 2 },
		pc = { r = 3 },
		bc = { r = 4 },
		consts = { r = 5 },
		frees = { r = 6 },
		-- how the op being emitted uses the Lua stack: sp is pushes less pops so far,
		-- low & top how far below & above where it started it got, dead once the code left the op
		js = {},
	}
	-- jumps back count this down, & leave when it reaches 0
	local budget = f:locals(i32)
	-- the Lua stack when the function started, see jit.lua's writeback
	local entrystack = f:locals(R.stack)
	-- for runframes: why the loop was left, the frame index of this function's frame,
	-- frame.setlocals when it started, & the frame it calls
	local xcode, myat, epoch, at, cbase = f:locals(i32, 5)
	ctx.myat, ctx.dargs = myat, dargs
	local farr = f:locals(R.i32s)
	local cfn = f:locals(R.functy)
	-- for idxk
	local ikey = f:locals(V)
	local iarr = f:locals(R.vals)
	local ipair, iic = f:locals(i32, 2)
	local ik1 = f:locals(V)
	local ccode = f:locals(R.jitfty)
	local ccell = f:locals(R.jitcell)
	-- the frames it started with, & gstack while writing back, see wbguard
	local entryframes = f:locals(R.frames)
	local curstack = f:locals(R.stack)
	-- this function's own consts & frees, inlined calls use the locals the ops read for theirs (see fnenter)
	local ownconsts, ownfrees = f:locals(R.vals, 2)
	-- dcall's function & args (dret's results), the callee's base, & its function's slot
	local dfn = f:locals(V)
	local dout = table.pack(f:locals(V, alloc.JITNARG))
	local dpc, dfs = f:locals(i32, 2)
	-- for a known callee (dcallcore's o.known), where its locals start past its base
	local dlb = f:locals(i32)
	-- a builtin inlined at a call reads its args from dout & sets its results in outs, see dcall
	local outs = table.pack(f:locals(V, alloc.JITNRES))
	-- a call chain's outer function & its args, cout[0] being the function, & their arg count once known (see dchain),
	-- & whether a builtin was inlined, see dcall
	local cout = table.pack(f:locals(V, alloc.JITNCHAIN + 1))
	for i = 0, alloc.JITNCHAIN do
		cout[i] = cout[i + 1]
	end
	local dn, dinl = f:locals(i32, 2)
	-- or its 1 result unboxed, see microbc's inline
	local outn = { i64 = f:locals(i64), f64 = f:locals(f64) }
	ctx.inargs, ctx.outs, ctx.outn = dout, outs, outn
	-- The JIT keeps the top of the Lua stack in these locals between ops, see jit.lua
	local NSLOT = 16
	-- & when known to be ints or floats, in these, NSLOT i64s then NSLOT f64s
	local slots = table.pack(f:locals(V, NSLOT))
	table.move(table.pack(f:locals(i64, NSLOT)), 1, NSLOT, NSLOT + 1, slots)
	table.move(table.pack(f:locals(f64, NSLOT)), 1, NSLOT, 2 * NSLOT + 1, slots)
	for i = 2, 3 * NSLOT do
		assert(slots[i] == slots[1] + i - 1)
	end
	-- for boxing & unboxing numbers
	local t64 = f:locals(i64)
	local tv = f:locals(V)
	-- Before using the Lua stack or the frames, see frame.unlazy
	local function unlazy(f)
		f:load(entryframes)
		f:load(entrystack)
		f:load(myat)
		f:call(frame.unlazy)
	end
	-- Leaves 1 when this frame is lazy: a direct call whose frame isn't counted in the frames' & Lua stack's
	-- lengths yet. Its caller wrote its record & function past those ends, see dcall
	local function islazy(f)
		f:load(myat)
		f:load(entryframes)
		f:structget(frames, 'len')
		f:geu()
	end
	-- Leaves 1 when the record at myat is still this function's frame: counted in the frames it started with,
	-- with the same base & a function with this code at base-1. After an error unwinds past it, another frame
	-- can take its place with the same base, eg the one pcall makes for tbcfn
	local function ismine(f)
		f:load(myat)
		f:load(entryframes)
		f:structget(frames, 'len')
		f:lts()
		f:iff(i32, function()
			f:load(entryframes)
			f:structget(frames, 'arr')
			f:load(myat)
			f:i32(df.base)
			f:add()
			f:arrayget(alloc.i32s)
			f:load(ctx.base.r)
			f:eq()
			f:iff(i32, function()
				f:load(entrystack)
				f:structget(stack, 'arr')
				f:load(ctx.base.r)
				f:i32(1)
				f:sub()
				f:arrayget(vals)
				f:tee(tv)
				f:reftest(M.ref(functy))
				f:iff(i32, function()
					f:load(tv)
					f:refcast(R.functy)
					f:structget(functy, 'bc')
					f:load(ctx.bc.r)
					f:refeq()
				end, function()
					f:i32(0)
				end)
			end, function()
				f:i32(0)
			end)
		end, function()
			f:i32(0)
		end)
	end
	local oplist = {}
	for op in pairs(microbc.ops) do
		oplist[#oplist+1] = op
	end
	table.sort(oplist)
	local gens = {}
	for _, op in ipairs(oplist) do
		gens[op] = genOp(ctx, op)
	end
	-- the typed ops: tgens[op][i] for microbc.tops[op][i]
	local tgens = {}
	for _, op in ipairs(oplist) do
		local list = microbc.tops[op]
		if list then
			tgens[op] = {}
			for i, v in ipairs(list) do
				tgens[op][i] = genOp(ctx, op, v.blk)
			end
		end
	end
	local idxfgen = genOp(ctx, ops.Idx, microbc.idxf)
	-- ConcatN of n values for JIT'd code, see concatns below
	local cblks, cgens = {}, {}
	for n = 2, alloc.CONCATMAX do
		local blk, err = microbc.concatn(n)
		assert(not err, err)
		cblks[n], cgens[n] = blk, genOp(ctx, ops.ConcatN, blk)
	end
	-- Append of n values for JIT'd code, see appendks below
	local agens = {}
	for n = 1, alloc.FILLMAX do
		local blk, err = microbc.appendk(n)
		assert(not err, err)
		agens[n] = genOp(ctx, ops.Append, blk)
	end
	-- builtins inlined at calls, see microbc's builtins: igens[bi][argc][retc],
	-- vgens[retc] for select at a CallVarg & vtgen at a ReturnCallVarg
	-- ngens[bi][argc] gives bi's 1 result unboxed, for a bi with res i64 or f64
	-- imost[bi][argc] is the most results igens[bi][argc] give, a call keeping more sets the rest nil (see dcall)
	local igens, ngens, imost, vgens, vsel, vtgen = {}, {}, {}, {}, nil, nil
	for bix, bi in ipairs(microbc.builtins) do
		local function gen(argc, retc, varg, exact, rep, pad)
			local blk, err = microbc.inline(bi, argc, retc, varg, exact, rep, pad)
			assert(not err, bi.name .. ': ' .. tostring(err))
			return genOp(ctx, nil, blk)
		end
		igens[bix] = {}
		ngens[bix] = {}
		imost[bix] = {}
		if bi.res and bi.res ~= '*' then
			for _, argc in ipairs(bi.inline or {}) do
				ngens[bix][argc] = gen(argc, 1, nil, nil, bi.res)
			end
		end
		local rets = {}
		for _, retc in ipairs(bi.rets or {}) do
			rets[retc] = true
		end
		for _, argc in ipairs(bi.inline or {}) do
			igens[bix][argc] = {}
			local _, _, most = microbc.inline(bi, argc, alloc.JITNRES)
			imost[bix][argc] = most
			for retc = 0, alloc.JITNRES do
				if not bi.rets or rets[retc] then
					igens[bix][argc][retc] = gen(argc, retc, nil, nil, nil, most)
				end
			end
		end
		if bi.varg then
			vsel = bi
			for retc = 0, alloc.JITNRES do
				vgens[retc] = gen(1, retc, true)
			end
			vtgen = gen(1, 1, true, true)
		end
	end
	for _, wty in ipairs(ctx.regtys) do
		local regdef = ctx.regdef[wty]
		local rs = table.pack(f:locals(wty, #regdef))
		for i=1,#regdef do
			regdef[i].r = rs[i]
		end
	end
	local function bytestr(t, i, j)
		local parts = {}
		for k = i, j, 4096 do
			parts[#parts+1] = string.char(table.unpack(t, k, math.min(k + 4095, j)))
		end
		return table.concat(parts)
	end
	-- The code fn emits as a string, & its gaps with pos made relative to it
	local js = ctx.js
	-- & pcu, whether it uses the pc local: the JIT sets it at an op's start only for those
	local function piece(fn)
		js.sp, js.low, js.top, js.dead = 0, 0, 0, false
		f:pushscope('block', {}, {})
		ctx.jitroot = f.scope
		local start = #f.bcode
		f.gaps = {}
		local pcu = false
		for _, name in ipairs{ 'load', 'store', 'tee' } do
			local m = f[name]
			f[name] = function(self, x)
				if x == ctx.pc.r then
					pcu = true
				end
				return m(self, x)
			end
		end
		fn()
		f.load, f.store, f.tee = nil, nil, nil
		f:popscope()
		for _, g in ipairs(f.gaps) do
			-- a flush gap that leaves the op branches out of its block: the bytes after it in the block can go
			if g.sc then
				g.skip = g.sc.endpos - g.pos
				g.sc = nil
			end
			g.pos = g.pos - start
		end
		return { code = bytestr(f.bcode, start + 1, #f.bcode), gaps = f.gaps, pcu = pcu }
	end
	-- ops that use the Lua stack other than with Push, Pop & Peek, leave the op for a call or return,
	-- or read the frame (VargCount)
	local m = microbc.mops
	local stackmops = { [m.CallChain] = true, [m.Ret] = true, [m.RetVarg] = true, [m.VargPush] = true, [m.VargPushN] = true,
		[m.AppendN] = true, [m.AppendVarg] = true, [m.ConcatN] = true, [m.Syscall] = true, [m.MakeClosure] = true,
		[m.VargCount] = true }
	local pieces, oplen = {}, {}
	for _, op in ipairs(oplist) do
		local p = piece(function() gens[op]({}) end)
		pieces[op] = p
		-- pops it needs, most values above where it started, & change when it falls through to the next op
		p.need, p.top = -js.low, js.top
		p.fall = not js.dead and js.sp or nil
		p.slots = true
		microbc.walk(microbc.ops[op], function(node)
			if stackmops[node.op] then
				p.slots = false
			end
		end)
		-- bytes the op takes: call ops have a count of calls, Syscall a 1 byte arg
		local len = 1 + argsize(microbc.ops[op])
		microbc.walk(microbc.ops[op], function(node)
			if node.op == microbc.mops.CallChain then
				len = 'call'
			elseif node.op == microbc.mops.Syscall then
				len = 2
			end
		end)
		oplen[op] = len
		-- typed versions: the pattern packed 7 bits a type, the set of types it takes (see jit.lua's TI & co),
		-- the pops' types first (top first), then the local's at bit 21 & the const's at bit 28.
		-- They have to use the stack like the op does, so they fit in its place
		local tys = factset
		if tgens[op] then
			p.vars = {}
			p.kpops = 0
			for i, v in ipairs(microbc.tops[op]) do
				local vp = piece(function() tgens[op][i]({}) end)
				vp.need, vp.top = -js.low, js.top
				vp.fall = not js.dead and js.sp or nil
				vp.slots = true
				-- one may always jump where its op only sometimes does, like a test of a number
				assert(vp.need == p.need and vp.top == p.top and (vp.fall == p.fall or not vp.fall),
					'typed op uses the stack unlike its op')
				-- all 5 anything to start with
				local pat = (1 << 35) - 1
				local function setpat(j, t)
					pat = pat & ~(127 << 7 * j) | assert(tys[t]) << 7 * j
				end
				assert(#v.pat <= 3, 'typed op looks at more than 3 pops')
				for j, t in ipairs(v.pat) do
					setpat(j - 1, t)
				end
				p.kpops = math.max(p.kpops, #v.pat)
				if v.pat.l then
					setpat(3, v.pat.l)
					p.kloc = true
				end
				if v.pat.c then
					setpat(4, v.pat.c)
					p.kconst = true
				end
				vp.pat = pat
				p.vars[i] = vp
				-- jit.lua's version for an Idx value guessed a float, see microbc's idxf
				if op == ops.Idx and #v.pat == 2 and v.pat[1] == 'i64' and v.pat[2] == 'tbl' then
					local fp = piece(function() idxfgen({}) end)
					fp.need, fp.top = -js.low, js.top
					fp.fall = not js.dead and js.sp or nil
					fp.slots = true
					vp.typed, vp.res = fp, reps.f64
				end
			end
		end
	end
	-- concatns[n + 1] is ConcatN's piece for n values, which JIT'd code uses in place of the op's (see jit.lua's recof).
	-- The op's own uses the Lua stack
	local concatns = { false, false }
	for n = 2, alloc.CONCATMAX do
		local p = piece(function() cgens[n]({}) end)
		p.need, p.top = -js.low, js.top
		p.fall = not js.dead and js.sp or nil
		p.slots = true
		assert(p.need == n and 1 + argsize(cblks[n]) == oplen[ops.ConcatN])
		concatns[n + 1] = p
	end
	-- appendks[n + 1] is Append's piece for n values, like concatns
	local appendks = { false }
	for n = 1, alloc.FILLMAX do
		local p = piece(function() agens[n]({}) end)
		p.need, p.top = -js.low, js.top
		p.fall = not js.dead and js.sp or nil
		p.slots = true
		assert(p.need == n + 1 and p.fall == -n)
		appendks[n + 1] = p
	end
	local prologue = piece(function()
		f:i32(0x10000)
		f:store(budget)
		f:loadg(gstack)
		f:store(entrystack)
		f:loadg(gframes)
		f:store(entryframes)
		f:load(ctx.consts.r)
		f:store(ownconsts)
		f:load(ctx.frees.r)
		f:store(ownfrees)
		-- a direct call packs its frame index & arg count in dargs, see dcall
		f:load(dargs)
		f:i32(0)
		f:ges()
		f:iff(function()
			f:load(dargs)
			f:i32(alloc.JITDSH)
			f:shru()
			f:store(myat)
			f:load(dargs)
			f:i32((1 << alloc.JITDSH) - 1)
			f:band()
			f:store(dargs)
		end, function()
			frame.ftop(f, farr, myat)
		end)
		f:loadg(frame.setlocals)
		f:store(epoch)
	end)
	-- After the loop was left & the locals written back (see jit.lua). xcode 0 is a call:
	-- run the frames above this one with their JIT'd code, calling it directly (or eval for one without code),
	-- until this frame is on top again, then carry on at its pc with a br (the gap) to the loop round everything.
	-- Anything else goes back to eval: a different Lua stack, this frame gone, too deep, or debug.setlocal ran. The locals are on the Lua stack by then, so eval can start this frame again
	local runframes = piece(function()
		f:load(xcode)
		f:iff(function()
			f:load(xcode)
			f:ret()
		end)
		f:loop(function(again)
			f:loadg(gstack)
			f:load(entrystack)
			f:refeq()
			f:eqz()
			f:iff(function()
				f:i32(0)
				f:ret()
			end)
			frame.ftop(f, farr, at)
			f:load(at)
			f:load(myat)
			f:eq()
			f:iff(i32, function()
				ismine(f)
			end, function()
				f:i32(0)
			end)
			f:iff(function()
				f:loadg(frame.setlocals)
				f:load(epoch)
				f:ne()
				f:iff(function()
					f:i32(0)
					f:ret()
				end)
				frame.frd(f, farr, at, 'pc')
				f:store(ctx.pc.r)
				f:gap{ kind = 'nop', inner = f.scope - ctx.jitroot }
				f:unreach()
			end)
			-- at myat but not this frame: it's gone, another took its place
			f:load(at)
			f:load(myat)
			f:les()
			f:loadg(frame.jitdepth)
			f:i32(JITDEPTH)
			f:ges()
			f:bor()
			f:iff(function()
				f:i32(0)
				f:ret()
			end)
			-- out of fuel: back to the host, like a jump back out of budget. The top frame's pc is saved
			f:loadg(frame.jitfuel)
			f:i32(1)
			f:sub()
			f:tee(cbase)
			f:i32(0)
			f:les()
			f:iff(function()
				f:i32(2)
				f:ret()
			end)
			f:load(cbase)
			f:storeg(frame.jitfuel)
			-- the function is at base-1
			frame.frd(f, farr, at, 'base')
			f:tee(cbase)
			f:i32(1)
			f:sub()
			f:call(sget)
			f:refcast(R.functy)
			f:tee(cfn)
			f:structget(functy, 'jit')
			f:tee(ccell)
			f:refisnull()
			f:iff(i32, function()
				f:i32(1)
			end, function()
				f:load(ccell)
				f:structget(alloc.jitcell, 'code')
				f:tee(ccode)
				f:refisnull()
			end)
			f:iff(function()
				-- no code yet: eval runs that frame till it's gone, counting it towards compiling.
				-- Going back to eval instead would leave every JIT'd frame under it, & eval would start each again
				f:loadg(frame.jitdepth)
				f:i32(1)
				f:add()
				f:storeg(frame.jitdepth)
				f:load(at)
				f:call(eval)
				f:store(xcode)
				f:loadg(frame.jitdepth)
				f:i32(1)
				f:sub()
				f:storeg(frame.jitdepth)
				f:load(xcode)
				f:iff(function()
					f:load(xcode)
					f:ret()
				end)
				f:br(again)
			end)
			f:loadg(frame.jitdepth)
			f:i32(1)
			f:add()
			f:storeg(frame.jitdepth)
			f:load(cbase)
			f:load(cbase)
			frame.frd(f, farr, at, 'locals')
			f:add()
			frame.frd(f, farr, at, 'pc')
			f:load(cfn)
			f:structget(functy, 'bc')
			f:load(cfn)
			f:structget(functy, 'consts')
			f:load(cfn)
			f:structget(functy, 'frees')
			pushnoargs(f)
			f:load(ccode)
			f:callref(alloc.jitfty)
			f:tee(xcode)
			f:loadg(frame.jitdepth)
			f:i32(1)
			f:sub()
			f:storeg(frame.jitdepth)
			f:iff(function()
				f:load(xcode)
				f:ret()
			end)
			f:br(again)
		end)
		f:unreachable()
	end)
	local rfgap = assert(runframes.gaps[1])
	-- after a jump back has set pc: count budget down, at 0 save pc & leave.
	-- The jit puts the branch to the exit at the gap, so it's split in two there
	local backedge = piece(function()
		f:load(budget)
		f:i32(1)
		f:sub()
		f:tee(budget)
		f:eqz()
		f:iff(function()
			unlazy(f)
			setf(f, 'pc', function() f:load(ctx.pc.r) end)
			f:i32(2)
			f:gap{ kind = 'exit', inner = f.scope - ctx.jitroot }
			f:unreach()
		end)
	end)
	local begap = assert(backedge.gaps[1])
	-- a Pop or Push gap of an object, like the Pop & Push emits
	local function gpop()
		f:gap{ kind = 'pop', sp = js.sp }
		f:push(V)
		js.sp = js.sp - 1
		js.low = math.min(js.low, js.sp)
	end
	local function gpush()
		f:gap{ kind = 'push', sp = js.sp }
		f:pop()
		js.sp = js.sp + 1
		js.top = math.max(js.top, js.sp)
	end
	-- A piece that uses slots, with the counts jit.lua wants, like an op's
	local function slotpiece(fn)
		local p = piece(fn)
		p.need, p.top = -js.low, js.top
		p.fall = not js.dead and js.sp or nil
		p.slots = true
		return p
	end
	-- Where a piece is split into parts that jit.lua's joined puts together again, with other parts between them.
	-- It notes the Lua stack's use so far, & starts the next part's
	local function cut()
		local g = f:gap{ kind = 'cut' }
		g.sp, g.low, g.top, g.dead = js.sp, js.low, js.top, js.dead
		js.low, js.top = js.sp, js.sp
	end
	-- While splitting, the code fn emits is a part of its own, see chainparts
	local splitting = false
	local function vary(fn)
		if splitting then
			cut()
		end
		fn()
		if splitting then
			cut()
		end
	end
	-- p, a piece made with cuts, split at them: each part a piece with its own counts & gaps
	local function parts(p)
		local out, from, gaps, sp0 = {}, 0, {}, 0
		local function part(to, sp, low, top, dead)
			for _, g in ipairs(gaps) do
				assert(g.kind ~= 'flush', 'flush gap in a part')
				g.pos = g.pos - from
				if g.sp then
					g.sp = g.sp - sp0
				end
			end
			out[#out+1] = { code = p.code:sub(from + 1, to), gaps = gaps, pcu = p.pcu, slots = true,
				need = sp0 - low, top = top - sp0, fall = not dead and sp - sp0 or nil }
			from, gaps, sp0 = to, {}, sp
		end
		for _, g in ipairs(p.gaps) do
			if g.kind == 'cut' then
				part(g.pos, g.sp, g.low, g.top, g.dead)
			else
				gaps[#gaps+1] = g
			end
		end
		part(#p.code, js.sp, js.low, js.top, js.dead)
		return out
	end
	-- The pc of the op after this call op: pc + n, or when n is nil, + the op's length from its count of calls
	local function pcnext(n)
		f:load(ctx.pc.r)
		if n then
			addk(f, n)
		else
			f:gap{ kind = 'arg', 4 }
			f:push(i32)
			f:i32(2)
			f:add()
			f:i32(2)
			f:shl()
			f:add()
		end
	end
	-- Append the op's fixed values & dresn results on the Lua stack to the table under them, see dcallpush
	local function pushappend()
		f:gap{ kind = 'arg', 0 }
		f:push(i32)
		f:loadg(frame.dresn)
		f:add()
		f:call(frame.appendn)
	end
	-- Direct call, jit.lua uses it for a Call op with one call, the function & its argc args in slots,
	-- keeping retc results. When the function has JIT'd code & takes at least argc params, it calls the code
	-- with call_ref, the args as wasm params (see alloc.jitfty), & the callee keeps them in its wasm locals.
	-- The callee's frame is lazy: its record & its function at base-1 are written past the ends of the frames
	-- & the Lua stack, & their lengths stay as they are. Only when the callee uses the Lua stack or the frames does
	-- it count itself in them (unlazy), & with it the lazy frames under it, so a call that doesn't costs no more.
	-- dargs passes the callee its frame index & argc, at << alloc.JITDSH | argc.
	-- 4 back means it returned with the results in frame.dres, they go into slots & this function carries on.
	-- Anything else means the callee left its JIT'd code, so this one leaves too (exit), writing back its
	-- locals then. If it can't call directly it pushes the function & args & makes a normal call.
	-- Slots under the function stay in slots, with room left for them under the callee's frame.
	-- The under gaps are for them: 0 is i32.const of how many, 1 pushes them onto the Lua stack,
	-- 2 writes them in that room (undset)
	-- The call, after the function & args were popped into dfn & dout. It leaves the results in frame.dres.
	-- o.argc is how many args, or nil when dn has it, o.arg(i) loads param i (null past the args), o.retc how many
	-- results ('arg' when it's the op's retc arg & the results aren't kept here, 'push' for dcallpush, 'n' when it's the op's
	-- retc arg & the code for each result is left to cuts, see dcall2), o.nextpc the bytes from pc to
	-- the next op, or nil for pcnext's. o.slow is the normal call, after unlazy & the under slots went on the
	-- Lua stack: it pushes the function & args & leaves the pc. o.keep when this frame stays under the call (not a tail call).
	-- o.chain is 'call' or 'tail' for the inner call of a chain, see dchain, with f & its o.k args in cout
	local function dcallcore(o)
		local retc = o.retc
		local function argc()
			if o.argc then
				vary(function() f:i32(o.argc) end)
			else
				f:load(dn)
			end
		end
		-- how many values go under the function: the under slots, & in a chain f & its args
		local function under()
			f:gap{ kind = 'under', 0 }
			f:push(i32)
			if o.chain then
				vary(function()
					f:i32(o.k + 1)
					f:add()
				end)
			end
		end
		-- the known callee's numbers the JIT fills in for this call: 0 its jitcell id, then its frame's
		-- 1 dotdotdot, 2 frame & 3 locals (see jit.knownv)
		local function known(n)
			f:gap{ kind = 'kcall', n }
			f:push(i32)
		end
		f:block(function(ok)
			f:block(function(slow)
				-- dsetup's call, leaving dfs
				local function gensetup()
					f:load(dfn)
					argc()
					if retc == 'arg' or retc == 'push' or retc == 'n' then
						f:gap{ kind = 'arg', 0 }
						f:push(i32)
					else
						f:i32(retc)
					end
					f:load(myat)
					f:load(ctx.base.r)
					under()
					pcnext(o.nextpc)
					if o.chain then
						vary(function() f:i32(o.k | (o.chain == 'tail' and 256 or 0)) end)
						f:call(frame.dsetupc)
					else
						f:call(retc == 'push' and frame.dsetupp or frame.dsetup)
					end
				end
				-- where the callee's locals start past its base: past its params, or past the args when
				-- there are more & it takes varargs
				local function locstart()
					argc()
					f:load(cfn)
					f:structget(functy, 'paramc')
					f:load(cfn)
					f:structget(functy, 'isdotdotdot', false)
					argc()
					f:load(cfn)
					f:structget(functy, 'paramc')
					f:gtu()
					f:band()
					f:select()
				end
				if o.known then
					-- cfn, ccode & dlb set for the call below
					f:block(i32, function(have)
						f:block(function(generic)
							-- fn is the function eval saw here: a closure of it, with JIT'd code
							f:load(dfn)
							f:reftest(M.ref(functy))
							f:eqz()
							f:brif(generic)
							f:load(dfn)
							f:refcast(R.functy)
							f:tee(cfn)
							f:structget(functy, 'jit')
							f:bronnull(generic)
							f:tee(ccell)
							f:structget(alloc.jitcell, 'id')
							known(0)
							f:ne()
							f:brif(generic)
							f:load(ccell)
							f:structget(alloc.jitcell, 'code')
							f:bronnull(generic)
							f:store(ccode)
							known(3)
							f:store(dlb)
							f:load(dfn)
							if retc == 'n' then
								f:gap{ kind = 'arg', 0 }
								f:push(i32)
							else
								f:i32(retc)
							end
							f:load(myat)
							f:load(ctx.base.r)
							under()
							pcnext(o.nextpc)
							known(1)
							known(3)
							known(2)
							f:call(frame.dsetupk)
							f:br(have)
						end)
						-- another function: dsetup
						gensetup()
						f:tee(dfs)
						f:i32(0)
						f:lts()
						f:brif(slow)
						f:load(dfn)
						f:refcast(R.functy)
						f:tee(cfn)
						f:structget(functy, 'jit')
						f:structget(alloc.jitcell, 'code')
						f:store(ccode)
						locstart()
						f:store(dlb)
						f:load(dfs)
					end)
				else
					gensetup()
				end
				f:tee(dfs)
				f:i32(0)
				f:lts()
				f:brif(slow)
				f:load(dfs)
				under()
				f:sub()
				f:store(cbase)
				if o.chain then
					-- f & its args go in their room now, as when g returns normally its results go after them
					-- & f's frame is set up from there
					vary(function()
						for i = 0, o.k do
							f:load(entrystack)
							f:structget(stack, 'arr')
							f:load(dfs)
							f:i32(o.k + 1 - i)
							f:sub()
							f:load(cout[i])
							f:arrayset(vals)
						end
					end)
				end
				if not o.known then
					f:load(dfn)
					f:refcast(R.functy)
					f:store(cfn)
				end
				f:load(dfs)
				f:i32(1)
				f:add()
				f:tee(dpc)
				f:load(dpc)
				if o.known then
					f:load(dlb)
				else
					locstart()
				end
				f:add()
				f:i32(0)
				f:load(cfn)
				f:structget(functy, 'bc')
				f:load(cfn)
				f:structget(functy, 'consts')
				f:load(cfn)
				f:structget(functy, 'frees')
				-- the callee's frame index & argc, see dsetup & the prologue: myat + sizeof, or past f's frame in a chain
				f:load(myat)
				f:i32(alloc.JITDSH)
				f:shl()
				if o.argc then
					vary(function() f:i32((df.sizeof << alloc.JITDSH) * (o.chain == 'call' and 2 or 1) + o.argc) end)
					f:add()
				else
					f:i32(df.sizeof << alloc.JITDSH)
					f:add()
					f:load(dn)
					f:add()
				end
				vary(function()
					for i = 1, alloc.JITNARG do
						o.arg(i)
					end
				end)
				if o.known then
					f:load(ccode)
				else
					f:load(cfn)
					f:structget(functy, 'jit')
					f:structget(alloc.jitcell, 'code')
				end
				f:callref(alloc.jitfty)
				f:tee(xcode)
				f:i32(4)
				f:eq()
				f:brif(ok)
				f:loadg(frame.jitdepth)
				f:i32(1)
				f:sub()
				f:storeg(frame.jitdepth)
				-- the callee left its JIT'd code, it counted its frame & so this one in the lengths first.
				-- The slots under the function go in their room, if this frame is still there (see wbguard)
				ismine(f)
				f:iff(function()
					f:gap{ kind = 'under', 2 }
				end)
				f:load(xcode)
				f:gap{ kind = 'exit', inner = f.scope - ctx.jitroot }
				f:unreach()
			end)
			-- the normal call
			unlazy(f)
			f:gap{ kind = 'under', 1 }
			vary(o.slow)
			switchframe(f, ctx, nil, o.keep)
		end)
		js.dead = false
		f:load(dfs)
		f:load(cbase)
		f:call(frame.ddone)
		if not o.argc then
			-- args past JITNARG were in the callee's room, see dcallstk
			f:load(dn)
			f:i32(alloc.JITNARG)
			f:gtu()
			f:iff(function()
				f:loadg(gstack)
				f:structget(stack, 'arr')
				f:load(dfs)
				f:i32(1)
				f:add()
				f:refnull(M.heap.eq)
				f:load(dn)
				f:arrayfill(vals)
			end)
		end
		if o.chain then
			-- the room for f & its args is past the stack's end again
			f:loadg(gstack)
			f:structget(stack, 'arr')
			f:load(dfs)
			vary(function()
				f:i32(o.k + 1)
				f:sub()
				f:refnull(M.heap.eq)
				f:i32(o.k + 1)
			end)
			f:arrayfill(vals)
			if o.chain == 'call' then
				-- when g counted its frame it counted f's too, & its return left that one in
				f:loadg(gframes)
				f:structget(frames, 'len')
				f:load(myat)
				f:i32(df.sizeof)
				f:add()
				f:gtu()
				f:iff(function()
					f:loadg(gframes)
					f:load(myat)
					f:i32(df.sizeof)
					f:add()
					f:structset(frames, 'len')
				end)
			end
		elseif o.keep then
			-- debug.setlocal ran: the results go on the Lua stack & eval runs this frame, see runframes
			f:loadg(frame.setlocals)
			f:load(epoch)
			f:ne()
			f:iff(function()
				unlazy(f)
				f:gap{ kind = 'under', 1 }
				local all = retc == frame.RETALL or retc == 'push'
				if retc == 'n' then
					cut()
				end
				for i = 1, (all and alloc.JITNRES) or (retc == 'n' and 0) or retc do
					if all then
						f:loadg(frame.dresn)
						f:i32(i)
						f:ges()
						f:iff(function()
							f:loadg(frame.dres[i])
							f:call(tmppush)
						end)
					else
						f:loadg(frame.dres[i])
						f:call(tmppush)
					end
				end
				if retc == 'push' then
					pushappend()
				end
				f:i32(0)
				f:gap{ kind = 'exit', inner = f.scope - ctx.jitroot }
				f:unreach()
			end)
		end
	end
	-- params of a direct call: dout's argc, then null
	local function doutarg(argc)
		return function(i)
			if i <= argc then
				f:load(dout[i])
			else
				f:refnull(M.heap.eq)
			end
		end
	end
	-- Before the call, inlines the builtin bi when the function is bi (see microbc's builtins): gen is bi's
	-- microcode, it reads the args from dout & sets the results in outs, or bails to the call
	local function inlined(bi, gen, retc, call)
		f:block(function(done)
			f:block(function(slow)
				f:load(dfn)
				f:loadg(GF[bi.name])
				f:refeq()
				f:eqz()
				f:brif(slow)
				ctx.bail = slow
				gen({})
				ctx.bail = nil
				f:br(done)
			end)
			js.dead = false
			call()
			js.dead = false
		end)
		for i = 1, retc do
			f:load(outs[i])
			gpush()
		end
	end
	-- A Call op with one call, the function & its argc args in slots, keeping retc results, or a ReturnCall op of
	-- one. It's 2 pieces, jit.lua puts dcall2's after this one. This one pops the function into dfn & the args into dout, dn being how many.
	-- With bi it inlines the builtin bi when the function is bi (see microbc's builtins): gen is bi's microcode,
	-- it reads the args from dout & sets the results in outs, or bails to the call. dinl is 1 when it ran, else 0.
	-- gen sets the first most results, the rest up to retc are set nil after it, each its own part while splitting
	local function dcall(argc, bi, gen, most, retc)
		for i = argc, 1, -1 do
			gpop()
			f:store(dout[i])
		end
		gpop()
		f:store(dfn)
		f:i32(argc)
		f:store(dn)
		f:i32(0)
		f:store(dinl)
		if bi then
			f:block(function(slow)
				f:load(dfn)
				f:loadg(GF[bi.name])
				f:refeq()
				f:eqz()
				f:brif(slow)
				ctx.bail, ctx.inargc = slow, argc
				gen({})
				ctx.bail, ctx.inargc = nil, nil
				for r = most + 1, retc do
					if splitting then
						cut()
					end
					lnil(f)
					f:store(outs[r])
				end
				if splitting then
					cut()
				end
				f:i32(1)
				f:store(dinl)
			end)
			js.dead = false
		end
	end
	-- A call op's first piece when its function & args aren't all in slots, or it has more than JITNARG args:
	-- the op doesn't use slots, so they're on the Lua stack. The function & the first JITNARG args go in dfn & dout,
	-- & the stack's length drops to under the function. Args past JITNARG stay past the end, where a direct call
	-- has the callee's params (see dsetup). dcall2 follows
	local function dcallstk()
		f:gap{ kind = 'arg', 8 }
		f:push(i32)
		f:store(dn)
		f:i32(0)
		f:store(dinl)
		f:loadg(gstack)
		f:call(stacklen)
		f:load(dn)
		f:sub()
		f:i32(1)
		f:sub()
		f:tee(dfs)
		f:structset(stack, 'len')
		f:loadg(gstack)
		f:structget(stack, 'arr')
		f:load(dfs)
		f:arrayget(vals)
		f:store(dfn)
		for i = 1, alloc.JITNARG do
			f:load(dn)
			f:i32(i)
			f:ges()
			f:iff(function()
				f:loadg(gstack)
				f:structget(stack, 'arr')
				f:load(dfs)
				f:i32(i)
				f:add()
				f:arrayget(vals)
				f:store(dout[i])
			end)
		end
		-- past the stack's end is nil but for those args
		f:loadg(gstack)
		f:structget(stack, 'arr')
		f:load(dfs)
		f:refnull(M.heap.eq)
		f:load(dn)
		f:i32(alloc.JITNARG)
		f:load(dn)
		f:i32(alloc.JITNARG)
		f:ltu()
		f:select()
		f:i32(1)
		f:add()
		f:arrayfill(vals)
	end
	-- select inlined at a CallVarg op of one call with 1 fixed arg, keeping retc results, else the normal call.
	-- With tail at a ReturnCallVarg: its 1 result goes in a slot for the Return after it, else the normal tail call
	local function vselect(retc, tail)
		gpop()
		f:store(dout[1])
		gpop()
		f:store(dfn)
		-- the microcode reads this frame's varargs
		unlazy(f)
		inlined(vsel, tail and vtgen or vgens[retc], retc, function()
			f:gap{ kind = 'under', 1 }
			f:load(dfn)
			f:call(tmppush)
			f:load(dout[1])
			f:call(tmppush)
			f:load(ctx.bc.r)
			f:load(ctx.pc.r)
			f:i32(calltypes.norm)
			f:call(tail and frame.tailchainvarg or frame.callchainvarg)
			switchframe(f, ctx, nil, not tail)
		end)
	end
	-- A CallVarg or ReturnCallVarg op's first piece, its one call's function & k fixed args in slots: with this frame's
	-- varargs that's up to JITNARG args, they go in dfn & dout like dcall's & the call's second piece follows.
	-- Else the normal call, like the op's
	local function dcallv(k, tail)
		for i = k, 1, -1 do
			gpop()
			f:store(dout[i])
		end
		gpop()
		f:store(dfn)
		f:i32(0)
		f:store(dinl)
		-- the varargs are on the Lua stack
		unlazy(f)
		f:call(frame.vargc)
		f:tee(dn)
		f:i32(alloc.JITNARG - k)
		f:gtu()
		f:iff(function()
			f:gap{ kind = 'under', 1 }
			f:load(dfn)
			f:call(tmppush)
			for i = 1, k do
				f:load(dout[i])
				f:call(tmppush)
			end
			f:load(ctx.bc.r)
			f:load(ctx.pc.r)
			f:i32(calltypes.norm)
			f:call(tail and frame.tailchainvarg or frame.callchainvarg)
			switchframe(f, ctx, nil, not tail)
		end)
		js.dead = false
		for i = 1, alloc.JITNARG - k do
			f:load(dn)
			f:i32(i)
			f:ges()
			f:iff(function()
				f:i32(i - 1)
				f:call(frame.varg)
				f:store(dout[k + i])
			end)
		end
		f:load(dn)
		f:i32(k)
		f:add()
		f:store(dn)
	end
	-- Direct return, jit.lua uses it for a Return op with its c results in slots. In a direct call (dargs >= 0)
	-- they go in frame.dres, & when frame.dpop says it's returned that way, it returns 4. Else they go on the Lua stack for a normal return
	local function dret(c)
		for i = c, 1, -1 do
			gpop()
			f:store(dout[i])
		end
		f:load(dargs)
		f:i32(0)
		f:ges()
		f:iff(function()
			for i = 1, alloc.JITNRES do
				if i <= c then
					f:load(dout[i])
				else
					f:refnull(M.heap.eq)
				end
				f:storeg(frame.dres[i])
			end
			f:i32(c)
			f:storeg(frame.dresn)
			f:load(myat)
			f:load(ctx.base.r)
			f:i32(c)
			f:call(frame.dpop)
			f:iff(function()
				f:i32(4)
				f:ret()
			end)
		end)
		for i = 1, c do
			f:load(dout[i])
			f:call(tmppush)
		end
		f:call(frame.retone)
		switchframe(f, ctx, nil)
	end
	-- Push dres' frame.dresn results onto the Lua stack
	local function pushdres()
		for i = 1, alloc.JITNRES do
			f:loadg(frame.dresn)
			f:i32(i)
			f:ges()
			f:iff(function()
				f:loadg(frame.dres[i])
				f:call(tmppush)
			end)
		end
	end
	-- Return the frame.dresn results in dres: straight back in a direct call when frame.dpop lets it, like dret,
	-- else on the Lua stack
	local function retdres()
		f:load(dargs)
		f:i32(0)
		f:ges()
		f:iff(function()
			f:load(myat)
			f:load(ctx.base.r)
			f:i32(0)
			f:call(frame.dpop)
			f:iff(function()
				f:i32(4)
				f:ret()
			end)
		end)
		unlazy(f)
		pushdres()
		f:call(frame.retone)
		switchframe(f, ctx, nil)
	end
	-- Tail call of the function in dfn, argc (a function leaving it) args, arg(i) loading param i.
	-- In a direct call (dargs >= 0), when frame.dtail lets the function take over this frame, its code is called
	-- with a wasm tail call, so it returns straight to this function's caller.
	-- Else when it isn't a function from load (frame.isluafn), it doesn't take over this frame in C Lua either:
	-- it gets a direct call (o, for dcallcore) & its results are returned. Else it branches to slow
	local function tailcore(argc, arg, o, slow)
		f:block(function(notail)
			f:load(dargs)
			f:i32(0)
			f:lts()
			f:brif(notail)
			if o.known then
				-- cfn & ccode set for the call below
				f:block(i32, function(have)
					f:block(function(generic)
						-- fn is the function eval saw here (see dcallcore), the JIT checked the rest of dtail's checks
						f:load(dfn)
						f:reftest(M.ref(functy))
						f:eqz()
						f:brif(generic)
						f:load(dfn)
						f:refcast(R.functy)
						f:tee(cfn)
						f:structget(functy, 'jit')
						f:bronnull(generic)
						f:tee(ccell)
						f:structget(alloc.jitcell, 'id')
						f:gap{ kind = 'kcall', 0 }
						f:push(i32)
						f:ne()
						f:brif(generic)
						f:load(ccell)
						f:structget(alloc.jitcell, 'code')
						f:bronnull(generic)
						f:store(ccode)
						f:load(dfn)
						f:load(myat)
						f:load(ctx.base.r)
						f:gap{ kind = 'kcall', 1 }
						f:push(i32)
						f:gap{ kind = 'kcall', 3 }
						f:push(i32)
						f:gap{ kind = 'kcall', 2 }
						f:push(i32)
						f:call(frame.dtailk)
						f:br(have)
					end)
					-- another function: dtail
					f:load(dfn)
					argc()
					f:load(myat)
					f:load(ctx.base.r)
					f:call(frame.dtail)
					f:eqz()
					f:brif(notail)
					f:load(dfn)
					f:refcast(R.functy)
					f:tee(cfn)
					f:structget(functy, 'jit')
					f:structget(alloc.jitcell, 'code')
					f:store(ccode)
					f:i32(1)
				end)
			else
				f:load(dfn)
				argc()
				f:load(myat)
				f:load(ctx.base.r)
				f:call(frame.dtail)
			end
			f:eqz()
			f:brif(notail)
			-- args past JITNARG are past the stack's end after dfs (see dcallstk), dtail left them there:
			-- move them to their params, then clear what's left up to where they ended
			f:load(dn)
			f:i32(alloc.JITNARG)
			f:gtu()
			f:iff(function()
				f:load(ctx.base.r)
				f:i32(alloc.JITNARG)
				f:add()
				f:load(dfs)
				f:i32(alloc.JITNARG + 1)
				f:add()
				f:load(dn)
				f:i32(alloc.JITNARG)
				f:sub()
				f:call(_stack.scopy)
				f:loadg(gstack)
				f:structget(stack, 'arr')
				f:load(ctx.base.r)
				f:load(dn)
				f:add()
				f:refnull(M.heap.eq)
				f:load(dfs)
				f:i32(1)
				f:add()
				f:load(ctx.base.r)
				f:sub()
				f:arrayfill(vals)
			end)
			if not o.known then
				f:load(dfn)
				f:refcast(R.functy)
				f:store(cfn)
			end
			f:load(ctx.base.r)
			f:load(ctx.base.r)
			f:load(cfn)
			f:structget(functy, 'paramc')
			f:add()
			f:i32(0)
			f:load(cfn)
			f:structget(functy, 'bc')
			f:load(cfn)
			f:structget(functy, 'consts')
			f:load(cfn)
			f:structget(functy, 'frees')
			f:load(myat)
			f:i32(alloc.JITDSH)
			f:shl()
			argc()
			f:add()
			for i = 1, alloc.JITNARG do
				arg(i)
			end
			if o.known then
				f:load(ccode)
			else
				f:load(cfn)
				f:structget(functy, 'jit')
				f:structget(alloc.jitcell, 'code')
			end
			f:retcallref(alloc.jitfty)
		end)
		f:load(dfn)
		f:call(frame.isluafn)
		f:brif(slow)
		o.retc = frame.RETALL
		o.keep = false
		dcallcore(o)
		retdres()
	end
	-- A Call op of a chain of 2 calls, f(a1..ak, g(b1..bm)), all in slots, or with tail a ReturnCall op of one.
	-- It's 2 pieces, jit.lua puts dcall2's after this one. g gets a direct call like dcall's, with f's frame
	-- record waiting between this frame & g's like callchain's (frame.dsetupc), so if g leaves its JIT'd code,
	-- its return calls f as eval would. When g returns directly, f goes in dfn & its args in dout: cout's,
	-- then g's results (frame.dresn of them), dn being how many. More than JITNARG is a normal call (frame.calln)
	local function dchain(k, m, tail)
		vary(function()
			for i = m, 1, -1 do
				gpop()
				f:store(dout[i])
			end
			gpop()
			f:store(dfn)
			for i = k, 0, -1 do
				gpop()
				f:store(cout[i])
			end
		end)
		dcallcore{ argc = m, k = k, retc = tail and 0 or 'arg', arg = doutarg(m), chain = tail and 'tail' or 'call',
			keep = not tail, nextpc = 16, slow = function()
				for i = 0, k do
					f:load(cout[i])
					f:call(tmppush)
				end
				f:load(dfn)
				f:call(tmppush)
				for i = 1, m do
					f:load(dout[i])
					f:call(tmppush)
				end
				f:load(ctx.bc.r)
				f:load(ctx.pc.r)
				f:i32(calltypes.norm)
				f:call(tail and frame.tailchain or frame.callchain)
			end }
		f:loadg(frame.dresn)
		vary(function() addk(f, k) end)
		f:store(dn)
		f:i32(0)
		f:store(dinl)
		f:load(cout[0])
		f:store(dfn)
		vary(function()
			if k + alloc.JITNRES > alloc.JITNARG then
				f:block(function(fits)
					f:load(dn)
					f:i32(alloc.JITNARG)
					f:leu()
					f:brif(fits)
					unlazy(f)
					f:gap{ kind = 'under', 1 }
					for i = 0, k do
						f:load(cout[i])
						f:call(tmppush)
					end
					pushdres()
					f:load(dn)
					if tail then
						f:i32(0)
					else
						f:gap{ kind = 'arg', 0 }
						f:push(i32)
					end
					f:load(ctx.pc.r)
					addk(f, 16)
					f:i32(calltypes.norm)
					f:i32(tail and 1 or 0)
					f:call(frame.calln)
					switchframe(f, ctx, nil, not tail)
				end)
				js.dead = false
			end
			for i = 1, k do
				f:load(cout[i])
				f:store(dout[i])
			end
			for i = 1, math.min(alloc.JITNRES, alloc.JITNARG - k) do
				f:loadg(frame.dres[i])
				f:store(dout[k + i])
			end
		end)
	end
	-- the call's args from dout, & pushing the function & its args on the Lua stack, see dcall2
	local function darg(i)
		f:load(dout[i])
	end
	local function dpushargs()
		f:load(dfn)
		f:call(tmppush)
		for i = 1, alloc.JITNARG do
			f:load(dn)
			f:i32(i)
			f:ges()
			f:iff(function()
				f:load(dout[i])
				f:call(tmppush)
			end)
		end
		-- the ones past JITNARG are still in the stack's array after them, see dcallstk
		f:load(dn)
		f:i32(alloc.JITNARG)
		f:gtu()
		f:iff(function()
			f:loadg(gstack)
			f:call(stacklen)
			f:load(dn)
			f:i32(alloc.JITNARG)
			f:sub()
			f:add()
			f:structset(stack, 'len')
		end)
	end
	-- dcall2's normal call, keeping retc results in outs: callone's fast path, else frame.calln.
	-- known when the JIT knows the callee, see dcallcore
	local function normalcall(retc, known)
		local function rc()
			if retc == 'n' then
				f:gap{ kind = 'arg', 0 }
				f:push(i32)
			else
				f:i32(retc)
			end
		end
		dcallcore{ retc = retc, arg = darg, keep = true, known = known, slow = function()
			dpushargs()
			f:load(dn)
			rc()
			pcnext()
			f:i32(calltypes.norm)
			f:call(frame.callone)
			f:tee(xcode)
			f:i32(-2)
			f:eq()
			f:iff(function()
				f:load(dn)
				rc()
				pcnext()
				f:i32(calltypes.norm)
				f:i32(0)
				f:call(frame.calln)
				f:store(xcode)
			end)
			f:load(xcode)
		end }
		if retc == 'n' then
			cut()
		elseif retc ~= frame.RETALL then
			for i = 1, retc do
				f:loadg(frame.dres[i])
				f:store(outs[i])
			end
		end
	end
	-- The second piece of a call, after dcall's or dchain's: the function in dfn & dn args in dout, keeping retc
	-- results, or with tail a tail call (see tailcore). dout past dn can hold stale values, the callee only reads the
	-- params below its argc. When dinl is 1 a builtin was inlined, its results are in outs already.
	-- known when the JIT knows the callee (dcalls2k), see dcallcore
	local function dcall2(retc, tail, known)
		local function slowcall(rc)
			return function()
				dpushargs()
				f:load(dn)
				f:i32(rc)
				pcnext()
				f:i32(calltypes.norm)
				f:i32(tail and 1 or 0)
				f:call(frame.calln)
			end
		end
		if tail then
			f:block(function(slow)
				tailcore(function() f:load(dn) end, darg,
					{ arg = darg, known = known, slow = slowcall(frame.RETALL) }, slow)
			end)
			js.dead = false
			unlazy(f)
			slowcall(0)()
			switchframe(f, ctx, nil)
			return
		end
		f:block(function(done)
			f:load(dinl)
			f:brif(done)
			normalcall(retc, known)
		end)
		for i = 1, retc == 'n' and 0 or retc do
			f:load(outs[i])
			gpush()
		end
	end
	-- dcall2 keeping every result. The op doesn't use slots, so they go on the Lua stack
	local function dcallall()
		normalcall(frame.RETALL)
		unlazy(f)
		pushdres()
	end
	-- dcall2 for an AppendCall: keeps every result & appends them, after the op's fixed values, to the table
	-- under those. The callee's frame has type push, so when it leaves its JIT'd code eval's return appends them.
	-- The op doesn't use slots, so the table & fixed values are on the Lua stack
	local function dcallpush()
		local function slowcall(callf)
			f:load(dn)
			f:gap{ kind = 'arg', 0 }
			f:push(i32)
			pcnext()
			f:i32(calltypes.push)
			if callf == frame.calln then
				f:i32(0)
			end
			f:call(callf)
		end
		dcallcore{ retc = 'push', arg = darg, keep = true, slow = function()
			dpushargs()
			slowcall(frame.callone)
			f:tee(xcode)
			f:i32(-2)
			f:eq()
			f:iff(function()
				slowcall(frame.calln)
				f:store(xcode)
			end)
			f:load(xcode)
		end }
		unlazy(f)
		pushdres()
		pushappend()
	end
	-- dcall2 keeping 1 result after a first piece that inlined a builtin giving it unboxed as rep (see microbc's
	-- inline). With dinl 1 that's pushed as an i64 or f64. Else the normal call's result is pushed, & a guard gap
	-- checks it has that type & unboxes it, or this function leaves to eval at the next op
	local function dcall2n(rep)
		local sp = js.sp
		f:block(function(done)
			f:block(function(slow)
				f:load(dinl)
				f:eqz()
				f:brif(slow)
				f:load(outn[rep])
				f:gap{ kind = 'push', sp = sp, rep = reps[rep] }
				f:pop()
				f:br(done)
			end)
			normalcall(1)
			f:load(outs[1])
			f:gap{ kind = 'push', sp = sp }
			f:pop()
			f:gap{ kind = 'guard', sp = sp + 1, rep = reps[rep], inner = f.scope - ctx.jitroot }
		end)
		js.sp = sp + 1
		js.top = math.max(js.top, js.sp)
	end
	-- dcall2 for a ReturnCall when the first piece inlined a builtin that gives 1 result: with dinl 1 that's pushed
	-- for the Return after it, else it's a tail call
	local function dcalltail()
		f:load(dinl)
		f:eqz()
		f:iff(function()
			dcall2(0, true)
		end)
		js.dead = false
		f:load(outs[1])
		gpush()
	end
	-- dcall2 in a function inlined into this one: no frame to call from, so without a builtin inlined it leaves
	local function dcallin(retc)
		f:load(dinl)
		f:eqz()
		f:iff(function()
			f:gap{ kind = 'flush', sp = js.sp, inner = f.scope - ctx.jitroot }
			f:unreach()
		end)
		for i = 1, retc do
			f:load(outs[i])
			gpush()
		end
	end
	-- dcalls[argc + 1], icalls[((bi - 1) * (JITNARG + 1) + argc) * (JITNRES + 1) + retc + 1] (false for none)
	-- & dchains[(k * (JITNARG + 1) + m) * 2 + tail + 1] are a call's first piece, & dcalls2[retc + 1] its second,
	-- dcalls2[JITNRES + 2] for a tail call. nopiece is jit.lua's for a call's second piece when the first isn't
	-- one of these. drets[c + 1]
	local dcalls, dcalls2, drets, dchains = {}, {}, {}, { recipes = {} }
	-- dchains are joined by jit.lua (see joined): each split where it varies with k & m, the parts in between are the
	-- same for all with the same tail. A part that's the same in two gets one record
	splitting = true
	local shared, same = {}, {}
	local function key(p)
		local t = { p.code, p.need, p.top, tostring(p.fall) }
		for _, g in ipairs(p.gaps) do
			for _, x in ipairs{ 'kind', 1, 2, 'sp', 'inner', 'rep', 'pos' } do
				t[#t+1] = tostring(g[x])
			end
		end
		return table.concat(t, '\0')
	end
	for k = 0, alloc.JITNCHAIN do
		for m = 0, alloc.JITNARG do
			for tail = 0, 1 do
				local ps = parts(slotpiece(function() dchain(k, m, tail == 1) end))
				shared[tail] = shared[tail] or ps
				for i, p in ipairs(ps) do
					local s = key(p)
					if i % 2 == 1 then
						assert(s == key(shared[tail][i]), 'dchain varies outside vary')
					end
					same[s] = same[s] or p
					ps[i] = same[s]
				end
				dchains.recipes[#dchains.recipes + 1] = ps
			end
		end
	end
	splitting = false
	dchains.n = #dchains.recipes
	-- dcalls2[retc + 1] is joined by jit.lua from these parts (see joined): dcall2's code split where the code for
	-- each result goes, then for each result: its push onto the Lua stack when debug.setlocal ran, its copy from dres
	-- & its push
	local rparts = { {}, {}, {} }
	for i = 1, alloc.JITNRES do
		rparts[1][i] = slotpiece(function()
			f:loadg(frame.dres[i])
			f:call(tmppush)
		end)
		rparts[2][i] = slotpiece(function()
			f:loadg(frame.dres[i])
			f:store(outs[i])
		end)
		rparts[3][i] = slotpiece(function()
			f:load(outs[i])
			gpush()
		end)
	end
	-- each list's recipes: recipes[i] the parts jit.lua joins for its record i
	local function joins(list, known)
		local a, b, c = table.unpack(parts(slotpiece(function() dcall2('n', false, known) end)))
		list.recipes = {}
		for retc = 0, alloc.JITNRES do
			local r = { a }
			for _, x in ipairs{ 1, b, 2, c, 3 } do
				if type(x) == 'number' then
					table.move(rparts[x], 1, retc, #r + 1, r)
				else
					r[#r+1] = x
				end
			end
			list.recipes[retc + 1] = r
		end
		list.n = alloc.JITNRES + 2
		return list
	end
	joins(dcalls2, false)
	dcalls2[alloc.JITNRES + 2] = slotpiece(function() dcall2(0, true) end)
	-- dcalls2k[retc + 1]: dcalls2's for a callee the JIT knows, JITNRES + 2 for a tail call
	local dcalls2k = joins({}, true)
	dcalls2k[alloc.JITNRES + 2] = slotpiece(function() dcall2(0, true, true) end)
	local dcallt = slotpiece(dcalltail)
	local dcallstkp = piece(dcallstk)
	dcallstkp.need, dcallstkp.top, dcallstkp.fall, dcallstkp.slots = 0, 0, 0, false
	local dcallallp = piece(dcallall)
	dcallallp.need, dcallallp.top, dcallallp.fall, dcallallp.slots = 0, 0, 0, false
	local dcallpushp = piece(dcallpush)
	dcallpushp.need, dcallpushp.top, dcallpushp.fall, dcallpushp.slots = 0, 0, 0, false
	-- dcalls2n[rep], rep 1 for i64 & 2 for f64
	local dcalls2n = { slotpiece(function() dcall2n('i64') end), slotpiece(function() dcall2n('f64') end) }
	local dcalls3 = {}
	for retc = 0, alloc.JITNRES do
		dcalls3[retc + 1] = slotpiece(function() dcallin(retc) end)
	end
	-- for an inlined function: a call op that always leaves, & a Return, jit.lua writes what that does
	local leave = slotpiece(function()
		f:gap{ kind = 'flush', sp = 0, inner = f.scope - ctx.jitroot }
		f:unreach()
		js.dead = true
	end)
	local inret = slotpiece(function() js.dead = true end)
	local nopiece = slotpiece(function() end)
	-- Idx when the key is a const string just pushed: looks at one entry in t's hash, & gives the value when that entry
	-- has the key & it's not nil. The icj gap says which: a const, the entry eval last found the key at, else the
	-- op's guess in _table's icj. Else frame.icmiss looks in t, then in the op's entry of _table's icache.
	-- When neither says, it's Idx's version for a string key, which fills the entry.
	-- The icslot gap is the op's entry's index in icache.
	-- idxkt is for a value known to be a table
	local idxs, idxst
	for i, v in ipairs(microbc.tops[ops.Idx]) do
		if v.pat[1] == 'str' and v.pat[2] == 'tbl' then
			idxst = tgens[ops.Idx][i]
		elseif #v.pat == 1 and v.pat[1] == 'str' then
			idxs = tgens[ops.Idx][i]
		end
	end
	local function idxkp(known) return slotpiece(function()
		f:block(function(done)
			f:block(function(hit)
				f:block(function(slow)
					gpop()
					f:store(ikey)
					gpop()
					f:tee(tv)
					if not known then
						f:reftest(M.ref(tbl))
						f:eqz()
						f:brif(slow)
						f:load(tv)
					end
					f:refcast(R.tbl)
					f:structget(tbl, 'hash')
					f:store(iarr)
					f:gap{ kind = 'icslot' }
					f:push(i32)
					f:store(iic)
					f:block(function(miss)
						f:gap{ kind = 'icj' }
						f:push(i32)
						f:tee(ipair)
						f:load(iarr)
						f:arraylen()
						f:geu()
						f:brif(miss)
						f:load(iarr)
						f:load(ipair)
						f:arrayget(vals)
						f:load(ikey)
						f:refeq()
						f:eqz()
						f:brif(miss)
						f:load(iarr)
						f:load(ipair)
						f:i32(1)
						f:add()
						f:arrayget(vals)
						f:tee(ik1)
						f:refisnull()
						f:brif(miss)
						f:load(ik1)
						f:store(tv)
						f:br(hit)
					end)
					f:load(tv)
					f:refcast(R.tbl)
					f:load(ikey)
					f:load(iic)
					f:call(frame.icmiss)
					f:tee(tv)
					f:refisnull()
					f:eqz()
					f:brif(hit)
					f:loadg(frame.icnil)
					f:brif(hit)
				end)
				js.sp = 0
				if known then
					idxst({})
				else
					idxs({})
				end
				f:br(done)
			end)
			js.dead = false
			js.sp = -2
			f:load(tv)
			gpush()
		end)
	end) end
	local idxk, idxkt = idxkp(false), idxkp(true)
	-- TblSet when the key is a const string just pushed: when the entry the icjs gap guesses (the op's in _table's icj)
	-- has the key & a non nil value, sets it there. Else frame.setkmiss, else TblSet's version for a string key.
	-- jit.lua doesn't use it for __index, setting that can change a walk a cache has.
	-- setkt is for a value known to be a table
	local tsets, tsetst
	for i, v in ipairs(microbc.tops[ops.TblSet]) do
		if v.pat[1] == 'str' and v.pat[2] == 'tbl' then
			tsetst = tgens[ops.TblSet][i]
		elseif #v.pat == 1 and v.pat[1] == 'str' then
			tsets = tgens[ops.TblSet][i]
		end
	end
	local function setkp(known) return slotpiece(function()
		f:block(function(done)
			f:block(function(slow)
				gpop()
				f:store(ikey)
				gpop()
				f:tee(tv)
				if not known then
					f:reftest(M.ref(tbl))
					f:eqz()
					f:brif(slow)
					f:load(tv)
				end
				f:refcast(R.tbl)
				f:structget(tbl, 'hash')
				f:store(iarr)
				gpop()
				f:store(ik1)
				f:gap{ kind = 'icslot' }
				f:push(i32)
				f:store(iic)
				f:block(function(miss)
					f:gap{ kind = 'icjs' }
					f:push(i32)
					f:tee(ipair)
					f:load(iarr)
					f:arraylen()
					f:geu()
					f:brif(miss)
					f:load(iarr)
					f:load(ipair)
					f:arrayget(vals)
					f:load(ikey)
					f:refeq()
					f:eqz()
					f:brif(miss)
					f:load(iarr)
					f:load(ipair)
					f:i32(1)
					f:add()
					f:tee(ipair)
					f:arrayget(vals)
					f:refisnull()
					f:brif(miss)
					f:load(iarr)
					f:load(ipair)
					f:load(ik1)
					f:arrayset(vals)
					f:br(done)
				end)
				f:load(tv)
				f:refcast(R.tbl)
				f:load(ikey)
				f:load(ik1)
				f:load(iic)
				f:call(frame.setkmiss)
				f:brif(done)
			end)
			js.sp = 0
			if known then
				tsetst({})
			else
				tsets({})
			end
		end)
		js.dead = false
		js.sp = -3
	end) end
	local setk, setkt = setkp(false), setkp(true)
	for argc = 0, alloc.JITNARG do
		dcalls[argc + 1] = slotpiece(function() dcall(argc) end)
	end
	for c = 0, alloc.JITNRES do
		drets[c + 1] = slotpiece(function() dret(c) end)
	end
	-- vsels[retc + 1], & vsels[JITNRES + 2] at a ReturnCallVarg
	-- icalls keeping at least as many results as the builtin gives are joined by jit.lua (see joined): its code,
	-- a part setting each result past those nil, & the end of dcall's. Not the one with res, which TYPED needs
	-- a record for
	local icalls, vsels = { recipes = {} }, {}
	for bix, bi in ipairs(microbc.builtins) do
		for argc = 0, alloc.JITNARG do
			local most = imost[bix][argc]
			for retc = 0, alloc.JITNRES do
				local gen = igens[bix][argc] and igens[bix][argc][retc]
				local p = false
				if gen and retc >= most and not (retc == 1 and bi.res) then
					splitting = true
					local ps = parts(slotpiece(function() dcall(argc, bi, gen, most, retc) end))
					splitting = false
					for i, part in ipairs(ps) do
						local s = key(part)
						same[s] = same[s] or part
						ps[i] = same[s]
					end
					icalls.recipes[#icalls + 1] = ps
				elseif gen then
					p = slotpiece(function() dcall(argc, bi, gen, most, retc) end)
				end
				icalls[#icalls+1] = p
				if p and retc == 1 and bi.res then
					p.res = reps[bi.res]
					-- the version giving the result unboxed, for dcalls2n
					local ngen = ngens[bix][argc]
					if ngen then
						p.typed = slotpiece(function() dcall(argc, bi, ngen, 0, 0) end)
					end
				end
			end
		end
	end
	icalls.n = #icalls
	for retc = 0, alloc.JITNRES do
		vsels[retc + 1] = slotpiece(function() vselect(retc) end)
	end
	-- the one at a ReturnCallVarg is last
	vsels[#vsels+1] = slotpiece(function() vselect(1, true) end)
	-- dcallvs[k * 2 + tail + 1], tail 1 at a ReturnCallVarg
	local dcallvs = {}
	for k = 0, alloc.JITNARG do
		dcallvs[#dcallvs+1] = slotpiece(function() dcallv(k, false) end)
		dcallvs[#dcallvs+1] = slotpiece(function() dcallv(k, true) end)
	end
	-- the code for a Push, Pop & Peek on the Lua stack itself
	local function snippet(fn)
		local start = #f.bcode
		fn()
		return bytestr(f.bcode, start + 1, #f.bcode)
	end
	-- pieces for reading & writing Lua stack slots: i32.const n, then pbase or lbase gives the slot,
	-- then callsget, or local.get of the value & callsset
	local pbase = snippet(function()
		f:push(i32)
		f:load(ctx.base.r)
		f:add()
		f:pop()
	end)
	local lbase = snippet(function()
		f:push(i32)
		f:load(ctx.locbase.r)
		f:add()
		f:pop()
	end)
	local callsget = snippet(function()
		f:push(i32)
		f:call(sget)
		f:pop()
	end)
	local callsset = snippet(function()
		f:push(i32)
		f:push(V)
		f:call(sset)
	end)
	-- writing back is only safe while this function's frame is still there (see ismine),
	-- & its Lua stack reaches past its locals. After a direct call that stack may not be the
	-- running one (the callee yielded), so gstack is set to it while writing back, & wbdone puts it back.
	-- Leaves whether the frame is there, & how far the stack reaches past locbase for the JIT to test
	local wbguard = snippet(function()
		f:loadg(gstack)
		f:store(curstack)
		f:load(entrystack)
		f:storeg(gstack)
		ismine(f)
		f:call(stacklen)
		f:load(ctx.locbase.r)
		f:sub()
		f:pop()
		f:pop()
	end)
	-- write a slot under a direct call's function in the room left for it, see dcall: entrystack[cbase++] = v
	local undset = snippet(function()
		f:push(V)
		f:store(tv)
		f:load(entrystack)
		f:structget(stack, 'arr')
		f:load(cbase)
		f:load(tv)
		f:arrayset(vals)
		f:load(cbase)
		f:i32(1)
		f:add()
		f:store(cbase)
	end)
	-- see unlazy
	local unlazyc = snippet(function() unlazy(f) end)
	-- ForPrep wrote its locals past a lazy frame's stack, clear the slot at locbase + n (n on the stack) after
	-- reading them, as past the end has to be nil. Leaves whether it did: the JIT then sets them (dirty),
	-- so writing back puts them there
	local lnil = snippet(function()
		f:push(i32)
		f:store(at)
		islazy(f)
		f:iff(i32, function()
			f:load(at)
			f:load(ctx.locbase.r)
			f:add()
			f:refnull(M.heap.eq)
			f:call(sset)
			f:i32(1)
		end, function()
			f:i32(0)
		end)
		f:pop()
	end)
	local wbdone = snippet(function()
		f:load(curstack)
		f:storeg(gstack)
	end)
	local realpush = snippet(function()
		f:push(V)
		f:call(tmppush)
	end)
	local realpop = snippet(function()
		f:call(tmppop)
		f:pop()
	end)
	local realpeek = snippet(function()
		f:i32(1)
		f:call(nthtmp)
		f:pop()
	end)
	-- an int or float kept as an i64 or f64 to an object & back.
	-- Unboxing gives 0 for nil: a local that isn't set yet. For anything else it gives 0 too, or with strict,
	-- for a local read on entry, returns 3 so eval runs the frame: only debug.setlocal can put one there
	local boxint = snippet(function()
		f:push(i64)
		f:store(t64)
		alloc.fitsi31(f, t64)
		f:iff(V, function()
			f:load(t64)
			f:i32wrap()
			f:refi31()
		end, function()
			f:load(t64)
			f:call(alloc.boxi64)
		end)
		f:pop()
	end)
	local boxflt = snippet(function()
		f:push(f64)
		f:call(alloc.newf64)
		f:pop()
	end)
	-- strict 'spec' is for a type that was guessed (see jit.lua): setsite comes before it. Another type is only fine
	-- when the value isn't used
	local function fail(site)
		f:load(entrystack)
		f:load(ctx.base.r)
		site()
		f:call(frame.jitfail)
	end
	local function other(strict, ty)
		if strict then
			if strict == 'spec' then
				f:load(entrystack)
				f:load(ctx.base.r)
				f:load(ctx.pc.r)
				f:load(cbase)
				f:call(frame.badentry)
			else
				f:load(tv)
				f:refisnull()
			end
			f:eqz()
			f:iff(function()
				if strict ~= 'spec' then
					fail(function() f:i32(-1) end)
				end
				f:i32(3)
				f:ret()
			end)
		end
		if ty == i64 then
			f:i64(0)
		else
			f:f64(0)
		end
	end
	local function unboxint(strict) return snippet(function()
		f:push(V)
		f:store(tv)
		f:load(tv)
		f:reftest(M.ref(M.heap.i31))
		f:iff(i64, function()
			f:load(tv)
			f:refcast(M.ref(M.heap.i31))
			f:i31gets()
			f:i64extends()
		end, function()
			f:load(tv)
			f:reftest(M.ref(int))
			f:iff(i64, function()
				f:load(tv)
				f:refcast(M.ref(int))
				f:structget(int, 'val')
			end, function()
				other(strict, i64)
			end)
		end)
		f:pop()
	end) end
	local function unboxflt(strict) return snippet(function()
		f:push(V)
		f:store(tv)
		f:load(tv)
		f:reftest(M.ref(float))
		f:iff(f64, function()
			f:load(tv)
			f:refcast(M.ref(float))
			f:structget(float, 'val')
		end, function()
			other(strict, f64)
		end)
		f:pop()
	end) end
	-- a table guess for a param or local read on entry (see jit.lua's tk): the value stays, & another type is only
	-- fine when it isn't used
	local istbls = snippet(function()
		f:push(V)
		f:store(tv)
		f:load(tv)
		f:reftest(M.ref(tbl))
		f:eqz()
		f:iff(function()
			f:load(entrystack)
			f:load(ctx.base.r)
			f:load(ctx.pc.r)
			f:load(cbase)
			f:call(frame.badentry)
			f:eqz()
			f:iff(function()
				f:i32(3)
				f:ret()
			end)
		end)
		f:load(tv)
		f:pop()
	end)
	-- a slot guessed a number kept as an object (TI | TF in jit.lua), read on entry: the same for any number
	local isnums = snippet(function()
		f:push(V)
		f:store(tv)
		f:load(tv)
		f:reftest(M.ref(M.heap.i31))
		f:load(tv)
		f:reftest(M.ref(int))
		f:bor()
		f:load(tv)
		f:reftest(M.ref(float))
		f:bor()
		f:eqz()
		f:iff(function()
			f:load(entrystack)
			f:load(ctx.base.r)
			f:load(ctx.pc.r)
			f:load(cbase)
			f:call(frame.badentry)
			f:eqz()
			f:iff(function()
				f:i32(3)
				f:ret()
			end)
		end)
		f:load(tv)
		f:pop()
	end)
	-- For functions inlined into this one, see jit.lua.
	-- inlfn: (value, id) to the function or null, isnull: is it null
	local inlfn = snippet(function()
		f:push(V)
		f:push(i32)
		f:call(frame.inlfn)
		f:pop()
	end)
	local isnull = snippet(function()
		f:push(R.functy)
		f:refisnull()
		f:pop()
	end)
	-- the function on the stack's consts & frees are what ops read, & this function's own again
	local fnenter = snippet(function()
		f:push(R.functy)
		f:tee(cfn)
		f:structget(functy, 'consts')
		f:store(ctx.consts.r)
		f:load(cfn)
		f:structget(functy, 'frees')
		f:store(ctx.frees.r)
	end)
	local fnleave = snippet(function()
		f:load(ownconsts)
		f:store(ctx.consts.r)
		f:load(ownfrees)
		f:store(ctx.frees.r)
	end)
	local nilv = snippet(function()
		f:refnull(M.heap.eq)
		f:pop()
	end)
	-- helpers with their args on the stack
	local function helper(fn, args, res)
		return snippet(function()
			for _, ty in ipairs(args) do
				f:push(ty)
			end
			f:call(fn)
			if res then
				f:pop()
			end
		end)
	end
	local deoptcall = helper(frame.deoptcall, { i32, i32, i32, i32 })
	local deoptloc = helper(frame.deoptloc, { i32, V })
	local deoptend = helper(frame.deoptend, { i32 })
	local peekn = helper(nthtmp, { i32 }, true)
	-- site on the stack
	local failsite = snippet(function()
		f:push(i32)
		f:store(cbase)
		fail(function() f:load(cbase) end)
	end)
	local setsite = snippet(function()
		f:push(i32)
		f:store(cbase)
	end)
	-- a guess was wrong, see frame.typefail. The function it's in (ownfn for this one) & the site are on the stack
	local ownfn = snippet(function()
		f:refnull(functy)
		f:pop()
	end)
	-- for idxk's icj gap: the pair index of the entry icj guesses
	local icjload = snippet(function()
		f:loadg(_table.icj)
		f:load(iic)
		f:i32(2)
		f:shru()
		f:arrayget(alloc.i32s)
		f:i32(1)
		f:shl()
		f:pop()
	end)
	local typefail = snippet(function()
		f:push(R.functy)
		f:push(i32)
		f:store(cbase)
		f:load(entrystack)
		f:load(ctx.base.r)
		f:load(cbase)
		f:call(frame.typefail)
	end)
	-- the same for a guessed value on top of the Lua stack, see frame.typefailtop
	local typefailtop = snippet(function()
		f:push(R.functy)
		f:push(i32)
		f:store(cbase)
		f:load(entrystack)
		f:load(ctx.base.r)
		f:load(cbase)
		f:call(frame.typefailtop)
	end)
	-- an op took a slow path left out of its code, see frame.slowfail. The site is on the stack
	local slowfail = snippet(function()
		f:push(i32)
		f:store(cbase)
		f:load(entrystack)
		f:load(ctx.base.r)
		f:load(cbase)
		f:call(frame.slowfail)
	end)
	local getsite = snippet(function()
		f:load(cbase)
		f:pop()
	end)
	-- is an object an int, a float
	local isint = snippet(function()
		f:push(V)
		f:tee(tv)
		f:reftest(M.ref(M.heap.i31))
		f:load(tv)
		f:reftest(M.ref(int))
		f:bor()
		f:pop()
	end)
	local isflt = snippet(function()
		f:push(V)
		f:reftest(M.ref(float))
		f:pop()
	end)
	local istbl = snippet(function()
		f:push(V)
		f:reftest(M.ref(tbl))
		f:pop()
	end)
	-- For jit.lua's checkslot, which tests & unboxes a guessed value in one go:
	-- is an object an i31, an int box, & the i64 or f64 of an i31, an int box or a float box
	local isi31 = snippet(function()
		f:push(V)
		f:reftest(M.ref(M.heap.i31))
		f:pop()
	end)
	local isbint = snippet(function()
		f:push(V)
		f:reftest(M.ref(int))
		f:pop()
	end)
	local uni31 = snippet(function()
		f:push(V)
		f:refcast(M.ref(M.heap.i31))
		f:i31gets()
		f:i64extends()
		f:pop()
	end)
	local unbint = snippet(function()
		f:push(V)
		f:refcast(M.ref(int))
		f:structget(int, 'val')
		f:pop()
	end)
	local unbflt = snippet(function()
		f:push(V)
		f:refcast(M.ref(float))
		f:structget(float, 'val')
		f:pop()
	end)
	local fnty = {}
	jm:encodevt(fnty, R.functy)
	-- the locals' declarations, without their count: the JIT adds one for Lua's params & locals
	local vty, i64ty, f64ty = {}, {}, {}
	jm:encodevt(vty, V)
	jm:encodevt(i64ty, i64)
	jm:encodevt(f64ty, f64)
	return {
		ops = pieces,
		oplen = oplen,
		concatns = concatns,
		appendks = appendks,
		prologue = prologue.code,
		backedge = backedge.code:sub(1, begap.pos),
		backedge2 = backedge.code:sub(begap.pos + 1),
		beinner = begap.inner,
		runframes = runframes.code:sub(1, rfgap.pos),
		runframes2 = runframes.code:sub(rfgap.pos + 1),
		rfinner = rfgap.inner,
		xcode = xcode - 1,
		pbase = pbase,
		lbase = lbase,
		callsget = callsget,
		callsset = callsset,
		wbguard = wbguard,
		wbdone = wbdone,
		undset = undset,
		unlazy = unlazyc,
		lnil = lnil,
		dcalls = dcalls,
		dcalls2k = dcalls2k,
		drets = drets,
		dchains = dchains,
		dcalls2 = dcalls2,
		dcalls2n = dcalls2n,
		nopiece = nopiece,
		idxk = idxk,
		idxkt = idxkt,
		setk = setk,
		setkt = setkt,
		dcallt = dcallt,
		dcallstk = dcallstkp,
		dcallall = dcallallp,
		dcallpush = dcallpushp,
		dcalls3 = dcalls3,
		leave = leave,
		inret = inret,
		icalls = icalls,
		vsels = vsels,
		dcallvs = dcallvs,
		-- 0 based, the args follow it
		dargs = dargs - 1,
		locals = bytestr(f.localbc, 1, #f.localbc),
		nlocdecl = f.localbcn,
		vty = bytestr(vty, 1, #vty),
		i64ty = bytestr(i64ty, 1, #i64ty),
		f64ty = bytestr(f64ty, 1, #f64ty),
		boxint = boxint,
		boxflt = boxflt,
		unboxint = unboxint(),
		unboxflt = unboxflt(),
		unboxintx = unboxint(true),
		unboxfltx = unboxflt(true),
		unboxints = unboxint('spec'),
		unboxflts = unboxflt('spec'),
		inlfn = inlfn,
		isnull = isnull,
		fnenter = fnenter,
		fnleave = fnleave,
		nilv = nilv,
		deoptcall = deoptcall,
		deoptloc = deoptloc,
		deoptend = deoptend,
		peekn = peekn,
		failsite = failsite,
		setsite = setsite,
		getsite = getsite,
		ownfn = ownfn,
		typefail = typefail,
		typefailtop = typefailtop,
		icjload = icjload,
		slowfail = slowfail,
		isint = isint,
		isflt = isflt,
		istbl = istbl,
		istbls = istbls,
		isnums = isnums,
		isi31 = isi31,
		isbint = isbint,
		uni31 = uni31,
		unbint = unbint,
		unbflt = unbflt,
		fnty = bytestr(fnty, 1, #fnty),
		-- 0 based local indices. Lua's params & locals come after all of these
		loc0 = #f.localty,
		pclocal = ctx.pc.r - 1,
		slot0 = slots[1] - 1,
		nslot = NSLOT,
		realpush = realpush,
		realpop = realpop,
		realpeek = realpeek,
	}
end

return {
	calltypes = calltypes,
	init = init,
	eval = eval,
	hookeval = hookeval,
	jitpieces = jitpieces,
}

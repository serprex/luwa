-- Object layout on WasmGC. The engine owns objects, so refs held in locals stay valid across allocation.
-- A Lua value is V, a nullable eqref: nil is null, ints from -2^30 to 2^30-1 are i31s,
-- everything else is a struct under $obj. Its first field is a type id, so code can switch on it.
-- Bigger ints are int structs, an int never has both forms. false & true are 2 objs made at start
local M = require 'make'
local func = M.func
local i8 = M.i8

local types = {
	int = 0,
	float = 1,
	single = 2, -- nil, false, true. nil is null, false & true are plain objs
	tbl = 3,
	str = 4,
	vec = 5,
	udata = 6, -- full userdata
	functy = 7,
	coro = 8,
}
local corostate = {
	dead = 0,
	norm = 1,
	live = 2,
	wait = 3,
}

V = M.eqref

local bytes = M.array(M.mut(i8), { name = 'bytes' })
local vals = M.array(M.mut(V), { name = 'vals' })
local i32s = M.array(M.mut(i32), { name = 'i32s' })
local f64s = M.array(M.mut(f64), { name = 'f64s' })

local obj = M.struct({ { i8, name = 'type' } }, { name = 'obj', final = false })
local int = M.struct({ { i8, name = 'type' }, { i64, name = 'val' } }, { name = 'int', super = obj })
local float = M.struct({ { i8, name = 'type' }, { f64, name = 'val' } }, { name = 'float', super = obj })
-- hash & id are 0 until worked out. id is only for %p on long strings
local str = M.struct({
	{ i8, name = 'type' },
	{ i32, mut = true, name = 'hash' },
	{ M.ref(bytes), name = 'bytes' },
	{ i32, mut = true, name = 'id' },
}, { name = 'str', super = obj })
-- Fixed size list of values. Lua code sees it from the lexer & _luwa.vec_new
local vec = M.struct({
	{ i8, name = 'type' },
	{ M.ref(vals), name = 'arr' },
}, { name = 'vec', super = obj })
-- Objects hashed by identity get an id, wasm has no addresses.
-- mark is for gc.lua: the collect that last reached it, times 2, plus 1 when it's waiting for its __gc
local idobj = M.struct({ { i8, name = 'type' }, { i32, name = 'id' }, { i32, mut = true, name = 'mark' } },
	{ name = 'idobj', super = obj, final = false })
-- hash holds entries in the order their keys were added: key at 2j, value at 2j+1. hlen counts used entries.
-- hidx is the index into hash: a power of 2 size, each slot 0 when empty or an entry number + 1.
-- It's twice the entries hash has room for, or emptyidx when hash is small (see _table).
-- Keys 1..asize live in arr[k-1] instead, arr can be longer than asize. len is the last length # found, a hint for the next one.
-- hmax is at least the biggest integer key in 1..2^30 that hash has, 0 when it has none, so an append past it
-- doesn't look in hash for the next key.
-- farr is null or any length, indexed like arr: where arr[i] is fmark the value is the float farr[i], & then i < #farr.
-- It lets JIT'd code store floats unboxed.
-- noflags has a bit per metamethod name (frame.metabits), set when this table, as a metatable,
-- was found to have no such field. Adding a key clears them all
local tbl = M.struct(nil, { name = 'tbl', super = idobj })
tbl:define{
	{ i8, name = 'type' },
	{ i32, name = 'id' },
	{ i32, mut = true, name = 'mark' },
	{ i32, mut = true, name = 'len' },
	{ i32, mut = true, name = 'hlen' },
	{ i32, mut = true, name = 'hmax' },
	{ i32, mut = true, name = 'noflags' },
	{ M.ref(vals), mut = true, name = 'hash' },
	{ M.ref(i32s), mut = true, name = 'hidx' },
	{ i32, mut = true, name = 'asize' },
	{ M.ref(vals), mut = true, name = 'arr' },
	{ M.refnull(f64s), mut = true, name = 'farr' },
	{ M.refnull(tbl), mut = true, name = 'meta' },
}
-- JIT'd code for a function: (base, locbase, pc, bc, consts, frees, dargs, a1..aJITNARG) -> 0 when it switched frames,
-- 1 when the main function returned, 2 when it ran out of budget, 3 when it can't start at pc,
-- 4 when a direct call returned (results in frame.dres).
-- dargs is -1, or for a direct call from JIT'd code (see vm.jitpieces' dcall) the arg count, the args being a1..
-- & the ones past JITNARG on the Lua stack where its params go
-- JITNCHAIN: most args before the inner call in a direct call chain f(a1..ak, g(..)), see vm.jitpieces' dchain
local JITNARG, JITNRES, JITNCHAIN = 6, 4, 3
-- a direct call passes dargs as the callee's frame index << JITDSH + its arg count
local JITDSH = 8
-- Most values one ConcatN joins, a longer chain of .. is split into more ConcatNs (see lcode's concatchain)
local CONCATMAX = 16
-- Most positional fields a table constructor's Append can set from JIT'd code's slots, see frame.tblfill
-- 15 is vm.lua's 16 slots less the one the table takes
local FILLMAX = 15
local jitparams = { i32, i32, i32, M.refnull(bytes), M.refnull(vals), M.refnull(vals), i32 }
for i = 1, JITNARG do
	jitparams[#jitparams+1] = V
end
local jitfty = M.functype(jitparams, { i32 })
-- Shared by a proto & its closures: how often it ran, & its JIT'd code once there is some.
-- id is different for each cell, inlined calls check it (frame.inlfn).
-- calls is what eval saw each call op call, by the pc after the opcode: null for nothing yet, a function,
-- or an i31 for different ones, a call chain or a call not to inline. It's made when the function is half way to hot.
-- It also has the types eval saw table & box reads give, by the same pc, & calls, by the pc after the op, as an i31 of 1 for int, 2 for float & 4 for
-- others or a wrong guess, | 8 once an op there took a slow path its JIT'd code left out (frame.slowfail).
-- An Idx's i31 also has the entry number + 1 where it last found a string key, from bit 6 (frame.sawidx).
-- After the bytecode's length + 1 it has that for each param, & for each local only the 4.
-- lv says which locals with a guessed type are used later, a bit each by pc (frame.badentry)
-- fails counts how often its JIT'd code had to leave inlined code, found a type it didn't guess, or took a slow
-- path it left out (frame.jitfail).
-- drops is how many times that made it drop its code, at JITDROPS it's compiled without guesses
local jitcell = M.struct({
	{ i32, mut = true, name = 'hot' },
	{ M.refnull(jitfty), mut = true, name = 'code' },
	{ i32, name = 'id' },
	{ M.refnull(vals), mut = true, name = 'calls' },
	{ i32, mut = true, name = 'fails' },
	{ i32, mut = true, name = 'drops' },
	{ M.refnull(i32s), mut = true, name = 'lv' },
}, { name = 'jitcell' })
local JITDROPS = 8
local functy = M.struct({
	{ i8, name = 'type' },
	{ i32, name = 'id' },
	{ i32, mut = true, name = 'mark' },
	{ i8, mut = true, name = 'isdotdotdot' },
	{ M.refnull(bytes), mut = true, name = 'bc' },
	{ M.refnull(vals), mut = true, name = 'consts' },
	{ M.refnull(vals), mut = true, name = 'frees' },
	{ i32, mut = true, name = 'localc' },
	{ i32, mut = true, name = 'paramc' },
	-- Lua table from load: source, name, line table & such, for errors & debug. nil for builtins
	{ V, mut = true, name = 'info' },
	{ M.refnull(jitcell), mut = true, name = 'jit' },
}, { name = 'functy', super = idobj })
-- Growable lists: the Lua value stack, and the call frames (8 i32s each, see frame.lua)
local stack = M.struct({
	{ i32, mut = true, name = 'len' },
	{ M.ref(vals), mut = true, name = 'arr' },
}, { name = 'stack' })
-- pcalls: how many prot & xprot frames are in it, for C Lua's limit of 200 C calls
local frames = M.struct({
	{ i32, mut = true, name = 'len' },
	{ M.ref(i32s), mut = true, name = 'arr' },
	{ i32, mut = true, name = 'pcalls' },
}, { name = 'frames' })
local coro = M.struct(nil, { name = 'coro', super = idobj })
coro:define{
	{ i8, name = 'type' },
	{ i32, name = 'id' },
	{ i32, mut = true, name = 'mark' },
	{ i8, mut = true, name = 'state' },
	{ M.refnull(coro), mut = true, name = 'caller' },
	{ M.refnull(stack), mut = true, name = 'stack' },
	{ M.refnull(frames), mut = true, name = 'data' },
	-- the prelude's list of its to-be-closed variables, see _luwa.tbclist
	{ V, mut = true, name = 'tbc' },
	-- the error that killed it, for coroutine.close
	{ V, mut = true, name = 'err' },
	-- debug.sethook: which events (vm's hook bits), the count for count events & how many ops are left till the next.
	-- hookn is the frames' length when a hook was called, NOHOOK when none is running, see vm's hookstep
	{ i32, mut = true, name = 'hookmask' },
	{ i32, mut = true, name = 'hookcount' },
	{ i32, mut = true, name = 'hookleft' },
	{ i32, mut = true, name = 'hookn' },
}
local NOHOOK = 0x7fffffff
-- Full userdata: only its own metatable. The prelude keeps what a userdata holds in weak tables
local udata = M.struct({
	{ i8, name = 'type' },
	{ i32, name = 'id' },
	{ i32, mut = true, name = 'mark' },
	{ M.refnull(tbl), mut = true, name = 'meta' },
}, { name = 'udata', super = idobj })
-- Captured variable, stored in a local's slot. Not a Lua value
-- id is 0 until debug.upvalueid asks for one
local box = M.struct({ { V, mut = true, name = 'val' }, { i32, mut = true, name = 'id' } }, { name = 'box' })

-- Nullable ref of each type, what locals & fields use
local R = {
	bytes = M.refnull(bytes),
	vals = M.refnull(vals),
	i32s = M.refnull(i32s),
	f64s = M.refnull(f64s),
	obj = M.refnull(obj),
	int = M.refnull(int),
	float = M.refnull(float),
	str = M.refnull(str),
	vec = M.refnull(vec),
	idobj = M.refnull(idobj),
	tbl = M.refnull(tbl),
	functy = M.refnull(functy),
	jitcell = M.refnull(jitcell),
	jitfty = M.refnull(jitfty),
	stack = M.refnull(stack),
	frames = M.refnull(frames),
	coro = M.refnull(coro),
	box = M.refnull(box),
	udata = M.refnull(udata),
}

-- false & true, made once
local function newsingle(f)
	f:i32(types.single)
	f:structnew(obj)
end
gfalse = M.global(M.ref(obj), false, newsingle)
gtrue = M.global(M.ref(obj), false, newsingle)
-- In a table's arr, the value is in farr. Never seen outside tables
local fmark = M.global(M.ref(obj), false, newsingle)

-- Constant values, emitted inline
local function lnil(f)
	f:refnull(M.heap.eq)
end
local function lfalse(f)
	f:loadg(gfalse)
end
local function ltrue(f)
	f:loadg(gtrue)
end
-- i32 flag on the stack to false or true
local function lbool(f)
	f:iff(M.ref(obj), function()
		f:loadg(gtrue)
	end, function()
		f:loadg(gfalse)
	end)
end

idcount = M.global(i32, true)

-- idcount += 1, return it
local nextid = func(i32, function(f)
	f:loadg(idcount)
	f:i32(1)
	f:add()
	f:storeg(idcount)
	f:loadg(idcount)
end)

-- Type id of the value on the stack: an obj's type field, int for i31s, single for nil
local function typeofst(f)
	f:block(M.functype({ V }, i32), function(out)
		f:block(M.functype({ V }, M.ref(obj)), function(isobj)
			f:block(M.functype({ V }, M.ref(M.heap.i31)), function(isi31)
				f:broncast(isi31, V, M.ref(M.heap.i31))
				f:broncast(isobj, V, M.ref(obj))
				f:drop()
				f:i32(types.single)
				f:br(out)
			end)
			f:drop()
			f:i32(types.int)
			f:br(out)
		end)
		f:structget(obj, 'type', false)
	end)
end
-- Type id of any value
local typeof = func(V, i32, function(f, o)
	f:load(o)
	typeofst(f)
end)

-- i64 of the int on the stack, an i31 or an int struct
local function intvalst(f)
	f:block(M.functype({ V }, i64), function(out)
		f:block(M.functype({ V }, M.ref(M.heap.i31)), function(isi31)
			f:broncast(isi31, V, M.ref(M.heap.i31))
			f:refcast(M.ref(int))
			f:structget(int, 'val')
			f:br(out)
		end)
		f:i31gets()
		f:i64extends()
	end)
end
local function intval(f, o)
	f:load(o)
	intvalst(f)
end

-- Is i64 x in i31 range? x + 2^30 < 2^31 unsigned
local function fitsi31(f, x)
	f:load(x)
	f:i64(0x40000000)
	f:add()
	f:i64(0x80000000)
	f:ltu()
end
-- Int struct for x, only for x outside i31 range
local boxi64 = func(i64, M.ref(int), function(f, x)
	f:i32(types.int)
	f:load(x)
	f:structnew(int)
end)
-- Int value of x: an i31 when it fits
local newi64 = func(i64, V, function(f, x)
	fitsi31(f, x)
	f:iff(V, function()
		f:load(x)
		f:i32wrap()
		f:refi31()
	end, function()
		f:load(x)
		f:call(boxi64)
	end)
end)

local newf64 = func(f64, M.ref(float), function(f, x)
	f:i32(types.float)
	f:load(x)
	f:structnew(float)
end)

-- String of sz zero bytes
local newstr = func(i32, M.ref(str), function(f, sz)
	f:i32(types.str)
	f:i32(0)
	f:load(sz)
	f:arraynewdefault(bytes)
	f:i32(0)
	f:structnew(str)
end)
local strfrombytes = func(M.refnull(bytes), M.ref(str), function(f, b)
	f:i32(types.str)
	f:i32(0)
	f:load(b)
	f:refasnonnull()
	f:i32(0)
	f:structnew(str)
end)

-- Shared by every table with no array part yet. Never written, a table grows into a new array
local emptyvals = M.global(M.ref(vals), false, function(f)
	f:i32(0)
	f:arraynewdefault(vals)
end)

-- The hidx of every table with a small hash part (at most SMALL slots in hash): one empty slot, never written.
-- Such a table has no index, lookups look at each entry
local emptyidx = M.global(M.ref(i32s), false, function(f)
	f:i32(1)
	f:arraynewdefault(i32s)
end)
local SMALL = 8

local newtbl = func(M.ref(tbl), function(f)
	f:i32(types.tbl)
	f:call(nextid)
	f:i32(0)
	f:i32(0)
	f:i32(0)
	f:i32(0)
	f:i32(0)
	f:loadg(emptyvals)
	f:loadg(emptyidx)
	f:i32(0)
	f:loadg(emptyvals)
	f:refnull(f64s)
	f:refnull(tbl)
	f:structnew(tbl)
end)
-- Array & hash slots of tables from table.create since the last collect, plus those the last collect walked.
-- For collectgarbage'count', see gc.gccount
allocslots = M.global(i32, true)

-- A table with room for na array values & nh hash entries.
-- hidx stays at most half full, like tblset keeps it. Up to SMALL slots there's no hidx
local newtbln = func(i32, i32, M.ref(tbl), function(f, na, nh)
	local cap = f:locals(i32)
	f:load(nh)
	f:i32(1)
	f:shl()
	f:store(nh)
	f:i32(4)
	f:store(cap)
	f:loop(function(loop)
		f:load(cap)
		f:load(nh)
		f:ltu()
		f:iff(function()
			f:load(cap)
			f:i32(1)
			f:shl()
			f:store(cap)
			f:br(loop)
		end)
	end)
	f:i32(types.tbl)
	f:call(nextid)
	f:i32(0)
	f:i32(0)
	f:i32(0)
	f:i32(0)
	f:i32(0)
	f:load(nh)
	f:iff(M.ref(vals), function()
		f:load(cap)
		f:arraynewdefault(vals)
	end, function()
		f:loadg(emptyvals)
	end)
	f:load(cap)
	f:i32(SMALL)
	f:gtu()
	f:iff(M.ref(i32s), function()
		f:load(cap)
		f:arraynewdefault(i32s)
	end, function()
		f:loadg(emptyidx)
	end)
	f:i32(0)
	f:load(na)
	f:iff(M.ref(vals), function()
		f:load(na)
		f:arraynewdefault(vals)
	end, function()
		f:loadg(emptyvals)
	end)
	f:refnull(f64s)
	f:refnull(tbl)
	f:structnew(tbl)
end)
-- With v, the value read from arr slot s of t, on the stack: leaves the Lua value.
-- A float in farr is boxed & the box put in arr, so the slot isn't boxed again till the next unboxed store
local function arrval(f, t, s, v)
	f:tee(v)
	f:loadg(fmark)
	f:refeq()
	f:iff(function()
		f:load(t)
		f:structget(tbl, 'farr')
		f:load(s)
		f:arrayget(f64s)
		f:call(newf64)
		f:store(v)
		f:load(t)
		f:structget(tbl, 'arr')
		f:load(s)
		f:load(v)
		f:arrayset(vals)
	end)
	f:load(v)
end
-- newtbln with sz as na | nh << 16
local newtblsz = func(i32, M.ref(tbl), function(f, sz)
	f:load(sz)
	f:i32(0xffff)
	f:band()
	f:load(sz)
	f:i32(16)
	f:shru()
	f:call(newtbln)
end)

-- A fresh jitcell, for a new function that isn't a closure of another
local cellid = M.global(i32, true)
local function newjitcell(f)
	f:i32(0)
	f:refnull(jitfty)
	f:loadg(cellid)
	f:i32(1)
	f:add()
	f:storeg(cellid)
	f:loadg(cellid)
	f:refnull(vals)
	f:i32(0)
	f:i32(0)
	f:refnull(i32s)
	f:structnew(jitcell)
end

local newfunc = func(M.ref(functy), function(f)
	f:i32(types.functy)
	f:call(nextid)
	f:i32(0)
	f:i32(0)
	f:refnull(bytes)
	f:refnull(vals)
	f:refnull(vals)
	f:i32(0)
	f:i32(0)
	f:refnull(M.heap.eq)
	newjitcell(f)
	f:structnew(functy)
end)

local newstack = func(i32, M.ref(stack), function(f, sz)
	f:i32(0)
	f:load(sz)
	f:arraynewdefault(vals)
	f:structnew(stack)
end)
local newframes = func(i32, M.ref(frames), function(f, sz)
	f:i32(0)
	f:load(sz)
	f:arraynewdefault(i32s)
	f:i32(0)
	f:structnew(frames)
end)

local newcoro = func(M.ref(coro), function(f)
	f:i32(types.coro)
	f:call(nextid)
	f:i32(0)
	f:i32(corostate.wait)
	f:refnull(coro)
	f:refnull(stack)
	f:refnull(frames)
	f:refnull(M.heap.eq)
	f:refnull(M.heap.eq)
	f:i32(0)
	f:i32(0)
	f:i32(0)
	f:i32(NOHOOK)
	f:structnew(coro)
end)

-- A userdata with metatable mt, which can be null
local newudata = func(R.tbl, M.ref(udata), function(f, mt)
	f:i32(types.udata)
	f:call(nextid)
	f:i32(0)
	f:load(mt)
	f:structnew(udata)
end)

local newbox = func(V, M.ref(box), function(f, v)
	f:load(v)
	f:i32(0)
	f:structnew(box)
end)

return {
	types = types,
	corostate = corostate,
	bytes = bytes,
	vals = vals,
	i32s = i32s,
	f64s = f64s,
	obj = obj,
	int = int,
	float = float,
	str = str,
	vec = vec,
	idobj = idobj,
	tbl = tbl,
	functy = functy,
	jitfty = jitfty,
	JITNARG = JITNARG,
	JITDSH = JITDSH,
	CONCATMAX = CONCATMAX,
	FILLMAX = FILLMAX,
	JITNCHAIN = JITNCHAIN,
	JITNRES = JITNRES,
	jitcell = jitcell,
	newjitcell = newjitcell,
	JITDROPS = JITDROPS,
	stack = stack,
	frames = frames,
	coro = coro,
	box = box,
	udata = udata,
	R = R,
	lnil = lnil,
	lfalse = lfalse,
	ltrue = ltrue,
	lbool = lbool,
	nextid = nextid,
	typeof = typeof,
	typeofst = typeofst,
	intval = intval,
	intvalst = intvalst,
	fitsi31 = fitsi31,
	boxi64 = boxi64,
	newi64 = newi64,
	newf64 = newf64,
	newstr = newstr,
	strfrombytes = strfrombytes,
	newtbl = newtbl,
	fmark = fmark,
	arrval = arrval,
	emptyidx = emptyidx,
	SMALL = SMALL,
	newtbln = newtbln,
	newtblsz = newtblsz,
	newfunc = newfunc,
	newstack = newstack,
	newframes = newframes,
	newcoro = newcoro,
	NOHOOK = NOHOOK,
	newbox = newbox,
	newudata = newudata,
}

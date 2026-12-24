require 'rt' -- sets NIL/FALSE/TRUE globals
local alloc = require 'alloc'
local types = alloc.types
local bc = require 'bc'

-- Each bytecode op is a block: a list of statements, built in order by calling the block's methods.
-- Pure mops (math, compares, constants, reads of fields that never change) are plain functions
-- that build expression trees. Everything else is a statement, made with b:Name(...):
-- the statement runs where it's added, and its value (if any) can be used by later statements.
-- If & Typeck are statements holding nested blocks.
local mops = {}
local ops = {}
-- ops whose microcode doesn't typecheck yet: op -> error message
local broken = {}

-- Object types narrower than obj. Typeck branches see their operands as these,
-- and mops that need a certain kind of object take these types
local objtypes = { obj = true, int = true, float = true, str = true, tbl = true }
local narrowtype = {
	[types.int] = 'int',
	[types.float] = 'float',
	[types.str] = 'str',
	[types.tbl] = 'tbl',
}
local function subtype(t, want)
	return t == want or (want == 'obj' and objtypes[t] ~= nil)
end
-- Type that both a and b fit in, or nil
local function join(a, b)
	if a == b then
		return a
	elseif objtypes[a] and objtypes[b] then
		return 'obj'
	end
end

-- Result type of a node. Plain Lua values (atoms, nil) have no type
local function out(ast)
	if type(ast) ~= 'table' then
		return nil
	end
	return ast.out
end
-- Type errors are saved on the node instead of thrown,
-- so one unfinished op doesn't stop the whole file from loading
local function verify(mop)
	local arg = mop.arg
	if not arg then
		if #mop ~= 0 then
			mop.err = mop.err or (mops[mop.op] .. ': argless constructor received args')
		end
		return
	end
	for i=1,#arg do
		local a = arg[i]
		if a ~= 'atom' and not subtype(out(mop[i]), a) then
			mop.err = mop.err or (mops[mop.op] .. ': arg ' .. i .. ' expected ' .. tostring(a) .. ' got ' .. tostring(out(mop[i])))
		end
	end
end

local Block = {}
Block.__index = Block
local function newblock(parent)
	return setmetatable({ parent = parent, stmts = {} }, Block)
end
function Block:add(node)
	assert(not node.block, 'statement added twice')
	node.block = self
	self.stmts[#self.stmts+1] = node
	return node
end
-- New block nested in this one. fn(blk, ...) fills it, what fn returns is the block's value
function Block:sub(fn, ...)
	local blk = newblock(self)
	blk.result = fn(blk, ...)
	return blk
end

-- sig is a table, or a function given the new node that returns one.
-- sig.stmt marks a statement, so do alloc & exit. sig.argfx means codegen
-- does side effects between evaluating the args
local function mkMop(name, sig)
	local id = #mops+1
	mops[id] = name
	mops[name] = id
	local function ctor(...)
		local node = { op = id, ... }
		local meta = sig
		if type(sig) == 'function' then
			local ok, m = pcall(sig, node)
			if not ok then
				node.err = name .. ': ' .. tostring(m)
				return node
			end
			meta = m
		end
		for k,v in pairs(meta) do
			node[k] = v
		end
		if node.alloc or node.exit then
			node.stmt = true
		end
		verify(node)
		return node
	end
	Block[name] = function(self, ...)
		local node = ctor(...)
		if not node.stmt then
			error(name .. ' is pure, call it without the block')
		end
		return self:add(node)
	end
	return ctor
end

local function GenericUnOp(args)
	assert(#args == 1, 'GenericUnOp: expects 1 param')
	local _a = out(args[1])
	return {
		arg = { _a },
		out = _a,
	}
end
local function GenericBinOp(args)
	assert(#args == 2, 'GenericBinOp: expects 2 params')
	local _a, _b = out(args[1]), out(args[2])
	assert(_a == _b, 'GenericBinOp: received mixed types')
	return {
		arg = { _a, _b },
		out = _a,
	}
end
local Int = mkMop('Int', {
	arg = {'atom'},
	out = 'i32',
})
local Int64 = mkMop('Int64', {
	arg = {'atom'},
	out = 'i64',
})
local Flt = mkMop('Flt', {
	arg = {'atom'},
	out = 'f32',
})
local Flt64 = mkMop('Flt64', {
	arg = {'atom'},
	out = 'f64',
})
-- A constant value: NIL, FALSE or TRUE
local Obj = mkMop('Obj', {
	arg = {'atom'},
	out = 'obj',
})
local Str = mkMop('Str', {
	arg = {'atom'},
	out = 'str',
})
-- An object the JIT knows is one of a type in microbc's tops, see Push in vm.lua
local Known = mkMop('Known', {
	arg = {'obj', 'atom'},
	out = 'obj',
})
-- Treat an object as a narrower type without checking.
-- Only for values known by construction, Typeck is the checked way
local As = mkMop('As', function(args)
	assert(objtypes[args[2]], 'As: not an object type')
	return {
		arg = {'obj', 'atom'},
		out = args[2],
	}
end)
-- A number (int or float) as a string
mkMop('ToString', {
	alloc = true,
	arg = {'obj'},
	out = 'str',
})
local LoadInt = mkMop('LoadInt', {
	arg = {'int'},
	out = 'i64',
})
-- An int's value when it's an i31. Int structs are all outside i31 range & give -2^31,
-- so a range check sends them elsewhere
local LoadInt31 = mkMop('LoadInt31', {
	arg = {'int'},
	out = 'i32',
})
-- An i32 known to fit an i31, as an int
local I31 = mkMop('I31', {
	arg = {'i32'},
	out = 'int',
})
-- i32 to i64, keeping the sign
local Extend = mkMop('Extend', {
	arg = {'i32'},
	out = 'i64',
})
local LoadFlt = mkMop('LoadFlt', {
	arg = {'float'},
	out = 'f64',
})
-- Slots of the current function. Index comes first, value to store second
-- Local/Param live on the lua stack, Free/Const in the function's vecs
mkMop('LoadLocal', {
	stmt = true,
	arg = {'i32'},
	out = 'obj',
})
mkMop('StoreLocal', {
	stmt = true,
	arg = {'i32', 'obj'},
})
mkMop('LoadParam', {
	stmt = true,
	arg = {'i32'},
	out = 'obj',
})
mkMop('StoreParam', {
	stmt = true,
	arg = {'i32', 'obj'},
})
-- Frees & consts don't change while a function runs
local LoadFree = mkMop('LoadFree', {
	arg = {'i32'},
	out = 'obj',
})
local LoadConst = mkMop('LoadConst', {
	arg = {'i32'},
	out = 'obj',
})
-- Value inside a box (a vec of length 1)
mkMop('Unbox', {
	stmt = true,
	arg = {'obj'},
	out = 'obj',
})
mkMop('SetBox', {
	stmt = true,
	arg = {'obj', 'obj'},
})
-- Like GenericBinOp, but result is an i32 flag
local function GenericCmpOp(args)
	local sig = GenericBinOp(args)
	sig.out = 'i32'
	return sig
end
local Eq = mkMop('Eq', GenericCmpOp)
local Lt = mkMop('Lt', GenericCmpOp)
local Le = mkMop('Le', GenericCmpOp)
local Ge = mkMop('Ge', GenericCmpOp)
local Gt = mkMop('Gt', GenericCmpOp)
local Add = mkMop('Add', GenericBinOp)
local Sub = mkMop('Sub', GenericBinOp)
local Mul = mkMop('Mul', GenericBinOp)
local Div = mkMop('Div', GenericBinOp)
local BAnd = mkMop('BAnd', GenericBinOp)
local BOr = mkMop('BOr', GenericBinOp)
local BXor = mkMop('BXor', GenericBinOp)
local Negate = mkMop('Negate', GenericUnOp)
local Or = mkMop('Or', {
	arg = {'i32', 'i32'},
	out = 'i32',
})
local And = mkMop('And', {
	arg = {'i32', 'i32'},
	out = 'i32',
})
mkMop('NegateInt', {
	alloc = true,
	arg = {'obj'},
	out = 'obj',
})
mkMop('NegateFloat', {
	alloc = true,
	arg = {'obj'},
	out = 'obj',
})
mkMop('StrConcat', {
	alloc = true,
	arg = {'str','str'},
	out = 'str',
})
-- string.sub's bytes i..j of a string, from 1: 1 <= i & j <= its length, empty when i > j
mkMop('StrSub', {
	alloc = true,
	arg = {'str', 'i32', 'i32'},
	out = 'obj',
})
-- c ? a : b, on pure values. Only the chosen one is evaluated
local Select = mkMop('Select', function(args)
	local t = join(out(args[2]), out(args[3]))
	assert(t, 'Select: branches with unequal type')
	return {
		arg = {'i32', t, t},
		out = t,
	}
end)
local Arg = mkMop('Arg', {
	arg = { 'atom' },
	out =  'i32' ,
})
-- 4 byte value at this many bytes past the opcode, for reading the next op's arg.
-- Unlike Arg it isn't counted as part of this op
local ArgAt = mkMop('ArgAt', {
	arg = { 'atom' },
	out =  'i32' ,
})
-- pc of the byte after the opcode
local Pc = mkMop('Pc', {
	out = 'i32',
})
mkMop('Push', {
	stmt = true,
	arg = {'obj'},
})
mkMop('Pop', {
	stmt = true,
	arg = {},
	out = 'obj',
})
mkMop('Peek', {
	stmt = true,
	arg = {},
	out = 'obj',
})
mkMop('SetPc', {
	exit = true,
	arg = {'i32'},
})
local Truthy = mkMop('Truthy', {
	arg = {'obj'},
	out = 'i32',
})
mkMop('Box', {
	alloc = true,
	arg = {'obj'},
	out = 'obj',
})
-- Is a value nil or NaN, which can't be a table key
local BadKey = mkMop('BadKey', {
	arg = {'obj'},
	out = 'i32',
})
-- Int compared with a float exactly, the atom is lt, le, gt or ge
local CmpIF = mkMop('CmpIF', {
	arg = {'i64', 'f64', 'atom'},
	out = 'i32',
})
local IsNull = mkMop('IsNull', {
	arg = {'obj'},
	out = 'i32',
})
local ObjMetalessEq = mkMop('ObjMetalessEq', {
	arg = {'obj', 'obj'},
	out = 'i32',
})
-- StrEq(x, k): x == k for a string k
local StrEq = mkMop('StrEq', {
	arg = {'obj', 'str'},
	out = 'i32',
})
mkMop('IntObjFromInt', {
	alloc = true,
	arg = {'i32'},
	out = 'int',
})
mkMop('IntObjFromInt64', {
	alloc = true,
	arg = {'i64'},
	out = 'int',
})
mkMop('FltObjFromFlt', {
	alloc = true,
	arg = {'f64'},
	out = 'float',
})
local LoadStrLen = mkMop('LoadStrLen', {
	arg = {'str'},
	out = 'i32',
})
-- Error(kind, operands...) raises a runtime error, see vm.lua. Error() raises 'invalid operation'
mkMop('Error', function(args)
	local arg = { 'atom' }
	for i=2,#args do
		arg[i] = 'obj'
	end
	return { arg = #args > 0 and arg or nil, exit = true, argfx = true }
end)
-- Slow(vals...): in eval's short version of an op (evalfast), push vals back & run the whole op in its own func
mkMop('Slow', function(args)
	local arg = {}
	for i=1,#args do
		arg[i] = 'obj'
	end
	return { arg = #args > 0 and arg or nil, exit = true }
end)
-- Builtin written in wasm, reads its own 1 byte arg
mkMop('Syscall', {
	alloc = true,
})
local Int64Flt = mkMop('Int64Flt', {
	arg = {'i64'},
	out = 'f64',
})
local Flt64Int = mkMop('Flt64Int', {
	arg = {'f64'},
	out = 'i64',
})
local Meta = mkMop('Meta', {
	arg = {'tbl'},
	out = 'obj',
})
local Type = mkMop('Type', {
	arg = {'obj'},
	out = 'i32',
})
local IsTbl = mkMop('IsTbl', {
	arg = {'obj'},
	out = 'i32',
})
local IsTblOrVec = mkMop('IsTblOrVec', {
	arg = {'obj'},
	out = 'i32',
})
local IsNumOrStr = mkMop('IsNumOrStr', {
	arg = {'obj'},
	out = 'i32',
})
mkMop('TblGet', {
	stmt = true,
	arg = {'tbl', 'obj'},
	out = 'obj',
})
mkMop('TblSet', {
	alloc = true,
	arg = {'tbl', 'obj', 'obj'},
})
-- tbllen reads the table & saves a hint in it, so it's a statement
mkMop('LoadTblLen', {
	stmt = true,
	arg = {'tbl'},
	out = 'i32',
})
local LoadFuncParamc = mkMop('LoadFuncParamc', {
	arg = {'obj'},
	out = 'i32',
})
-- Metatable field, nil without a metatable. Strings use the string metatable
mkMop('MetaGet', {
	stmt = true,
	arg = {'obj', 'str'},
	out = 'obj',
})
-- Metamethod for a binary op: first operand's, else second's
mkMop('BinMeta', {
	stmt = true,
	arg = {'obj', 'obj', 'str'},
	out = 'obj',
})
-- a[b] following __index tables. If it ends at an __index function,
-- that's the result, IdxCalls is 1 & IdxSelf is what to call it with, otherwise IdxCalls is 0
mkMop('IdxWalk', {
	stmt = true,
	arg = {'obj', 'obj'},
	out = 'obj',
})
-- a[b] = c following __newindex tables. Gives nil once stored, or an __newindex
-- function to call with IdxSelf, b & c. a has to be a table or have a __newindex
mkMop('NewIdxWalk', {
	stmt = true,
	alloc = true,
	arg = {'obj', 'obj', 'obj'},
	out = 'obj',
})
-- IdxWalk & NewIdxWalk with an int key kept as an i64, JIT only
mkMop('IdxWalkI', {
	stmt = true,
	arg = {'obj', 'i64'},
	out = 'obj',
})
mkMop('NewIdxWalkI', {
	stmt = true,
	alloc = true,
	arg = {'obj', 'i64', 'obj'},
	out = 'obj',
})
-- t[k] as a float in t's array part, unboxed, when IdxFHit gives 1 after it. JIT only
mkMop('IdxGetF', {
	stmt = true,
	arg = {'obj', 'i64'},
	out = 'f64',
})
mkMop('IdxFHit', {
	stmt = true,
	out = 'i32',
})
-- JIT only: push an object that has to be a float, checked & unboxed like a guess.
-- When it isn't one the JIT'd function leaves to eval at the next op
mkMop('PushGuardF', {
	stmt = true,
	arg = {'obj'},
})
-- NewIdxWalkI with a float value kept as an f64, stored in the table's farr when it can be
mkMop('NewIdxWalkIF', {
	stmt = true,
	alloc = true,
	arg = {'obj', 'i64', 'f64'},
	out = 'obj',
})
-- IdxWalk & NewIdxWalk with a string key, JIT only
mkMop('IdxWalkS', {
	stmt = true,
	arg = {'obj', 'str'},
	out = 'obj',
})
mkMop('NewIdxWalkS', {
	stmt = true,
	alloc = true,
	arg = {'obj', 'str', 'obj'},
	out = 'obj',
})
mkMop('IdxSelf', {
	stmt = true,
	out = 'obj',
})
-- 1 when IdxWalk ended at an __index function
mkMop('IdxCalls', {
	stmt = true,
	out = 'i32',
})
-- Call a function with some args, its 1 result is pushed when it returns.
-- First arg is the call type: 'norm', 'bool' to make the result true/false, or 'none' to keep no result.
-- Leaves the op, so it has to come last. Pushes each arg as it goes
mkMop('CallMeta', function(args)
	local arg = { 'atom' }
	for i=2,#args do
		arg[i] = 'obj'
	end
	return { arg = arg, exit = true, argfx = true }
end)
-- Call op family, reads its own bytecode args. Args: call type, whether to pass varargs too,
-- whether the outermost call is a tail call
mkMop('CallChain', {
	exit = true,
	arg = {'atom', 'atom', 'atom'},
})
-- Return everything after the frame's locals
mkMop('Ret', {
	exit = true,
})
-- Ret after VargPush: in JIT code called directly, up to JITNRES values go straight back (see vm's RetVarg)
mkMop('RetVarg', {
	exit = true,
})
-- Push all varargs
mkMop('VargPush', {
	stmt = true,
})
-- Push the first n varargs, nil filled
mkMop('VargPushN', {
	stmt = true,
	arg = {'i32'},
})
-- Stack is table then n values: set them as t[1..n], leave the table
mkMop('AppendN', {
	alloc = true,
	arg = {'i32'},
})
-- TblFill(t, v1..vn): t[1..n] set to the values, see frame.tblfill
mkMop('TblFill', function(args)
	local arg = { 'tbl' }
	for i = 2, #args do
		arg[i] = 'obj'
	end
	return {
		alloc = true,
		arg = arg,
	}
end)
-- Stack's top n values joined into 1 when they're all strings or numbers, 1 then. Else 0 & the stack as it was,
-- see frame.concatn
mkMop('ConcatN', {
	alloc = true,
	arg = {'i32'},
	out = 'i32',
})
-- A string as itself, a number as a string, else null
mkMop('StrOf', {
	alloc = true,
	arg = {'obj'},
	out = 'obj',
})
-- Its 2 to CONCATMAX strings joined
mkMop('StrJoin', function(args)
	local arg = {}
	for i = 1, #args do
		arg[i] = 'str'
	end
	return {
		alloc = true,
		arg = arg,
		out = 'str',
	}
end)
-- How many varargs this frame got
mkMop('VargCount', {
	stmt = true,
	out = 'i32',
})
-- Like AppendN, with varargs after the n values
mkMop('AppendVarg', {
	alloc = true,
	arg = {'i32'},
})
-- Copy of a function proto, the top n values are popped as its frees
mkMop('MakeClosure', {
	alloc = true,
	arg = {'obj', 'i32'},
	out = 'obj',
})
-- Numeric for setup, see forprep in vm.lua: stores the loop's state in locals n, n+1 & n+2.
-- Gives 0 to run the loop, 1 to skip it, 2 when ForCoerce has to look at the values
mkMop('ForPrep', {
	stmt = true,
	alloc = true,
	arg = {'i32', 'obj', 'obj', 'obj'},
	out = 'i32',
})
-- The prelude's errfn('for', init, limit, step) turns strings into numbers or raises the error,
-- the 3 numbers it gives back are pushed & this op runs again
mkMop('ForCoerce', {
	exit = true,
	argfx = true,
	arg = {'obj', 'obj', 'obj'},
})
local Mod = mkMop('Mod', GenericBinOp)
-- Lua's //: floors, int//int stays int
local IDiv = mkMop('IDiv', GenericBinOp)
local Pow = mkMop('Pow', GenericBinOp)
local Shl = mkMop('Shl', GenericBinOp)
local Shr = mkMop('Shr', GenericBinOp)
local StrCmp = mkMop('StrCmp', {
	arg = {'str', 'str'},
	out = 'i32',
})
-- Arg sizes it, see alloc.newtblsz
mkMop('NewTbl', {
	alloc = true,
	arg = {'i32'},
	out = 'tbl',
})
-- ForStep(f, s, c): 1 when it ran a generic for's step, ForKey & ForVal are its values then, see frame.forstep
mkMop('ForStep', {
	stmt = true,
	arg = {'obj', 'obj', 'obj'},
	out = 'i32',
})
mkMop('ForKey', {
	stmt = true,
	out = 'obj',
})
mkMop('ForVal', {
	stmt = true,
	out = 'obj',
})
-- For the builtins below
local Abs = mkMop('Abs', GenericUnOp)
local Sqrt = mkMop('Sqrt', GenericUnOp)
-- setmetatable(t, mt), gives 0 without setting it when mt isn't a table or nil, or t's metatable is protected
mkMop('SetMeta', {
	stmt = true,
	arg = {'tbl', 'obj'},
	out = 'i32',
})
local Floor = mkMop('Floor', GenericUnOp)
-- math functions, each a call to its rt import
local function f64fn(name)
	return mkMop(name, {
		arg = {'f64'},
		out = 'f64',
	})
end
local Sin, Cos, Tan = f64fn('Sin'), f64fn('Cos'), f64fn('Tan')
local Asin, Acos, Atan = f64fn('Asin'), f64fn('Acos'), f64fn('Atan')
local Exp, Log = f64fn('Exp'), f64fn('Log')
local Atan2 = mkMop('Atan2', {
	arg = {'f64', 'f64'},
	out = 'f64',
})
local Ceil = mkMop('Ceil', GenericUnOp)
-- Is a float in the range of an int (false for NaN)
local FltFitsInt = mkMop('FltFitsInt', {
	arg = {'f64'},
	out = 'i32',
})
-- Does a float have an int value: a whole number in the range of an int
local FltIsInt = mkMop('FltIsInt', {
	arg = {'f64'},
	out = 'i32',
})
-- Byte i of a string, from 0
local StrByte = mkMop('StrByte', {
	arg = {'str', 'i32'},
	out = 'i32',
})
-- The one byte string of byte i, i in 0..255
local OneByte = mkMop('OneByte', {
	arg = {'i32'},
	out = 'obj',
})
-- The search of string.match & string.find (stdstr's findw) on s & p from si (from 0), with mode as _luwa.find's
-- plain: the start from 1, 0 for no match, below 0 for an error. Then MatchEnd is the end (just past the match),
-- MatchLevel the capture count, & MatchCap(i) capture i from 0, nil when it's unfinished
mkMop('StrFind', {
	stmt = true,
	arg = {'str', 'str', 'i32', 'i32'},
	out = 'i32',
})
-- _luwa.match's search (stdstr's matchw) on s & p from si with the pattern from pi, anchored when anchor is 1,
-- skipping a match that ends at last (all from 0, last -1 for none). Gives what StrFind does
mkMop('StrMatch', {
	stmt = true,
	arg = {'str', 'str', 'i32', 'i32', 'i32', 'i32'},
	out = 'i32',
})
-- s with its first maxn matches of p replaced by repl, a string or table (stdstr's gsubw): a string, else false or
-- an error code. GsubCount is then how many it replaced
mkMop('StrGsub', {
	alloc = true,
	arg = {'str', 'str', 'obj', 'i32'},
	out = 'obj',
})
-- For gsub with a function repl (stdstr's gbput): adds s's bytes from..from+len-1 (from 0) & then v to buf
-- with used bytes taken. Gives buf, or a new one when it grew, else nil when it'd be too big. GsUsed is then
-- how many bytes it uses
mkMop('GsPut', {
	alloc = true,
	arg = {'str', 'i32', 'str', 'i32', 'i32', 'str'},
	out = 'obj',
})
mkMop('GsUsed', {
	stmt = true,
	out = 'i32',
})
-- gsub's result from GsPut's buf with used bytes taken & s's bytes from..from+len-1 (stdstr's gbdone),
-- nil when it'd be too big
mkMop('GsDone', {
	alloc = true,
	arg = {'str', 'i32', 'str', 'i32', 'i32'},
	out = 'obj',
})
-- What tonumber gives for a string, nil when it isn't a number
mkMop('StrNum', {
	alloc = true,
	arg = {'str'},
	out = 'obj',
})
-- A string upper cased (0), lower cased (1) or reversed (2)
mkMop('StrMap', {
	alloc = true,
	arg = {'str', 'i32'},
	out = 'obj',
})
-- StrRep(s, n, sep), sep a string or nil. nil when it'd be too big
mkMop('StrRep', {
	alloc = true,
	arg = {'str', 'i32', 'obj'},
	out = 'obj',
})
-- table.concat(t, sep) of a table without a metatable, sep a string or nil. nil when that can't be done
mkMop('TblConcat', {
	alloc = true,
	arg = {'tbl', 'obj'},
	out = 'obj',
})
-- table.remove(t, pos) of a table without a metatable, pos 0 for the last: 1 when it did, Removed is the value then
mkMop('TblRemove', {
	alloc = true,
	stmt = true,
	arg = {'tbl', 'i32'},
	out = 'i32',
})
mkMop('Removed', {
	stmt = true,
	out = 'obj',
})
-- table.insert(t, pos, v) of a table without a metatable: 1 when it did
mkMop('TblInsert', {
	alloc = true,
	stmt = true,
	arg = {'tbl', 'i32', 'obj'},
	out = 'i32',
})
mkMop('GsubCount', {
	stmt = true,
	out = 'i32',
})
mkMop('MatchEnd', {
	stmt = true,
	out = 'i32',
})
mkMop('MatchLevel', {
	stmt = true,
	out = 'i32',
})
mkMop('MatchCap', {
	alloc = true,
	arg = {'i32'},
	out = 'obj',
})
-- 1 when a capture of the last match is unfinished
mkMop('MatchUnf', {
	stmt = true,
	out = 'i32',
})
-- _luwa.capture(i, si, e) (stdstr's capturew): the capture, nil for a bad index, false when it's unfinished
mkMop('Capture', {
	alloc = true,
	arg = {'i32', 'i32', 'i32'},
	out = 'obj',
})
-- The metatable debug.getmetatable gives (frame.getmeta)
mkMop('GetMeta', {
	stmt = true,
	arg = {'obj'},
	out = 'obj',
})
-- next(t, k)'s key, nil past the last & when k isn't in t. NextVal is then its value, or k when k isn't in t
mkMop('TblNext', {
	stmt = true,
	arg = {'tbl', 'obj'},
	out = 'obj',
})
mkMop('NextVal', {
	stmt = true,
	out = 'obj',
})
-- t[i] without metamethods. Nothing in an op changes tables before it reads, so it's pure
local TblGetI = mkMop('TblGetI', {
	arg = {'tbl', 'i64'},
	out = 'obj',
})
-- Vararg i of this frame, from 0. i has to be below VargCount
local VargGet = mkMop('VargGet', {
	arg = {'i32'},
	out = 'obj',
})
-- JIT only, for builtins inlined at a call (see microbc's builtins & vm.jitpieces' dcall):
-- In(i) is the call's arg i from 1, SetOut(i, v) sets its result i,
-- Bail leaves the inlined code for a normal call to the builtin
local In = mkMop('In', {
	arg = {'atom'},
	out = 'obj',
})
mkMop('SetOut', {
	stmt = true,
	arg = {'atom', 'obj'},
})
-- SetOutN(x) sets the 1 result as an i64 or f64, where it stays unboxed
mkMop('SetOutN', function(args)
	local t = out(args[1])
	assert(t == 'i64' or t == 'f64', 'SetOutN: expects an i64 or f64')
	return { stmt = true, arg = { t } }
end)
mkMop('Bail', {
	exit = true,
})
-- ArgErr(args...): a builtin got an arg it can't use. Calls the prelude's argfn with the args,
-- its 1 result is pushed when it returns (see frame.argfn). Raises 'invalid operation' before argfn is set.
-- Leaves the op, so it has to come last
mkMop('ArgErr', function(args)
	local arg = {}
	for i=1,#args do
		arg[i] = 'obj'
	end
	return { arg = #args > 0 and arg or nil, exit = true, argfx = true }
end)

-- JIT only, for the typed ops in tops: pop & push a number kept as an i64 or f64 instead of an object,
-- read & write a local or param kept that way, & a const known to be one
local function numty(t)
	assert(t == 'i64' or t == 'f64', 'not i64 or f64')
	return t
end
mkMop('PopN', function(args)
	return { stmt = true, arg = {'atom'}, out = numty(args[1]) }
end)
mkMop('PushN', function(args)
	return { stmt = true, arg = { numty(out(args[1])) } }
end)
for _, v in ipairs{ 'Local', 'Param' } do
	mkMop('Load' .. v .. 'N', function(args)
		return { stmt = true, arg = {'i32', 'atom'}, out = numty(args[2]) }
	end)
	mkMop('Store' .. v .. 'N', function(args)
		return { stmt = true, arg = {'i32', numty(out(args[2]))} }
	end)
end
-- const whose index is the 4 byte arg this many bytes past the opcode
local ConstN = mkMop('ConstN', function(args)
	return { arg = {'atom', 'atom'}, out = numty(args[2]) }
end)

-- Type of an If or Typeck: its branches' common result type.
-- If any branch has no result, there's no result & branch results are dropped
local function branchtype(blocks, hasDefault)
	local t
	for i, blk in ipairs(blocks) do
		local bt = out(blk.result)
		t = i == 1 and bt or (t and bt and join(t, bt))
		if not t then
			break
		end
	end
	if not hasDefault then
		t = nil
	end
	if not t then
		for _, blk in ipairs(blocks) do
			blk.result = nil
		end
	end
	return t
end
-- eval notes the value's type for the JIT, see alloc.jitcell
mkMop('Saw', { stmt = true, arg = {'obj'} })
-- Saw for an Idx: the value, the table & the key
mkMop('SawIdx', { stmt = true, arg = {'obj', 'obj', 'obj'} })
-- eval made a table at TblNew, for frame.sawtbl to size the next ones
mkMop('SawTbl', { stmt = true, arg = {'tbl'} })
local IfMop = mkMop('If', {
	stmt = true,
	arg = { 'i32' },
})
-- b:If(cond, function(b) ... end, function(b) ... end), else is optional
function Block:If(cond, thenf, elsef)
	local node = IfMop(cond)
	node.thenb = self:sub(thenf)
	node.elseb = elsef and self:sub(elsef)
	node.blocks = { node.thenb, node.elseb }
	node.out = branchtype(node.blocks, elsef ~= nil)
	return self:add(node)
end
function Block:IfNot(cond, thenf, elsef)
	return self:If(Eq(cond, Int(0)), thenf, elsef)
end
local TypeckMop = mkMop('Typeck', function(args)
	assert(#args > 0, 'Typeck expects values to check')
	local arg = {}
	for i=1,#args do
		arg[i] = 'obj'
	end
	return { stmt = true, arg = arg }
end)
-- b:Typeck({x, y}, {
--	{types.int, types.int, function(b, x, y) ... end},
--	...
-- }, function(b) ... end)
-- Runs the first case whose type ids match the values' types, else the default (optional).
-- A case's function gets the values narrowed to its types
function Block:Typeck(vals, cases, default)
	local n = #vals
	local node = TypeckMop(table.unpack(vals, 1, n))
	node.cases = {}
	node.blocks = {}
	for i, case in ipairs(cases) do
		local tys = {}
		for j=1,n do
			tys[j] = case[j]
			assert(type(tys[j]) == 'number', 'Typeck expects type ids')
		end
		local fn = assert(case[n+1], 'Typeck case without a body')
		local blk = newblock(self)
		local narrowed = {}
		for j=1,n do
			local ty = narrowtype[tys[j]]
			if ty then
				narrowed[j] = As(vals[j], ty)
				-- only valid inside this case
				narrowed[j].block = blk
			else
				narrowed[j] = vals[j]
			end
		end
		blk.result = fn(blk, table.unpack(narrowed, 1, n))
		node.cases[i] = { tys = tys, block = blk }
		node.blocks[i] = blk
	end
	if default then
		node.default = self:sub(default)
		node.blocks[#node.blocks+1] = node.default
	end
	node.out = branchtype(node.blocks, default ~= nil)
	return self:add(node)
end

-- Is blk def, or nested inside it?
local function visible(def, blk)
	while blk do
		if blk == def then
			return true
		end
		blk = blk.parent
	end
	return false
end
-- First error in an expression used in blk, or nil
local function checktree(node, blk)
	if type(node) == 'function' then
		return 'Lua function used where microcode expected'
	end
	if type(node) ~= 'table' then
		return nil
	end
	if not node.op then
		return 'not a microcode node'
	end
	if node.err then
		return node.err
	end
	if node.stmt and not node.block then
		return mops[node.op] .. ' is a statement, call it on the block'
	end
	if node.block and not visible(node.block, blk) then
		return mops[node.op] .. ' value used outside the block that made it'
	end
	if node.stmt then
		-- its args were checked where it was added
		return nil
	end
	for i=1,#node do
		local err = checktree(node[i], blk)
		if err then
			return err
		end
	end
end
local function checkblock(blk)
	for _, s in ipairs(blk.stmts) do
		if s.err then
			return s.err
		end
		for i=1,#s do
			local err = checktree(s[i], blk)
			if err then
				return err
			end
		end
		for _, sub in ipairs(s.blocks or {}) do
			local err = checkblock(sub)
			if err then
				return err
			end
		end
	end
	return checktree(blk.result, blk)
end
-- Call fn on every node in blk & its nested blocks, once each
local function walk(blk, fn, seen)
	seen = seen or {}
	local function tree(node)
		if type(node) ~= 'table' or seen[node] then
			return
		end
		seen[node] = true
		fn(node)
		for i=1,#node do
			tree(node[i])
		end
	end
	for _, s in ipairs(blk.stmts) do
		tree(s)
		for _, sub in ipairs(s.blocks or {}) do
			walk(sub, fn, seen)
		end
	end
	tree(blk.result)
end

local function mkblock(fn)
	local blk = newblock(nil)
	local ok, err = pcall(fn, blk)
	if ok then
		err = checkblock(blk)
	end
	return blk, err
end
-- Define op's microcode: fn(b) adds its statements to block b
local function op(code, fn)
	assert(code, 'op: unknown bytecode op')
	local blk, err = mkblock(fn)
	if err then
		broken[code] = tostring(err)
	else
		ops[code] = blk
	end
end
-- Typed versions of ops, for the JIT when it knows the types of what an op reads (see jit.lua).
-- tops[code] is a list of { pat, blk }. pat lists the types of the values the op pops, top first,
-- with pat.l the type of the local or param in arg 0 & pat.c of the const in arg 0.
-- A type is 'i64' (an int), 'f64' (a float), '*' (anything), or one of these kept as an object:
-- 'tru' (not nil or false), 'fal' (nil or false), 'nil', 'nonnil', 'str' (a string), 'tbl' (a table),
-- 'num' (an int or a float).
-- These versions have no type checks.
-- A version for objects comes after the i64 & f64 ones, as the first that fits is used
local tops = {}
-- Short versions of ops for eval, with only the common cases. Others end in a Slow, which runs ops[code].
-- The JIT uses ops[code]
local evalfast = {}
local function fastop(code, fn)
	local blk, err = mkblock(fn)
	assert(not err, err)
	evalfast[code] = blk
end
local function top(code, pat, fn)
	local blk, err = mkblock(fn)
	assert(not err, err)
	local list = tops[code] or {}
	tops[code] = list
	list[#list+1] = { pat = pat, blk = blk }
end
local I, F, N = 'i64', 'f64', 'num'
local Tru, Fal, Nil1, NonNil = 'tru', 'fal', 'nil', 'nonnil'
-- int & float pairs, as x's type & y's type
local numpairs = { {I, I}, {F, F}, {I, F}, {F, I} }

-- Box an i64 or f64 into a number object
local function NumObj(b, x)
	if out(x) == 'f64' then
		return b:FltObjFromFlt(x)
	else
		return b:IntObjFromInt64(x)
	end
end
-- Box an i32, i64 or f64
local function Box(b, x)
	if out(x) == 'i32' then
		return b:IntObjFromInt(x)
	end
	return NumObj(b, x)
end
local function Nil() return Obj(NIL) end
local function False() return Obj(FALSE) end
local function True() return Obj(TRUE) end
op(bc.Nop, function(b) end)
op(bc.LoadNil, function(b) b:Push(Nil()) end)
op(bc.LoadFalse, function(b) b:Push(False()) end)
op(bc.LoadTrue, function(b) b:Push(True()) end)
op(bc.LoadParam, function(b) b:Push(b:LoadParam(Arg(0))) end)
op(bc.StoreParam, function(b) b:StoreParam(Arg(0), b:Pop()) end)
op(bc.LoadLocal, function(b) b:Push(b:LoadLocal(Arg(0))) end)
op(bc.StoreLocal, function(b) b:StoreLocal(Arg(0), b:Pop()) end)
op(bc.LoadFree, function(b) b:Push(LoadFree(Arg(0))) end)
op(bc.LoadFreeBox, function(b) b:Push(b:Unbox(LoadFree(Arg(0)))) end)
op(bc.StoreFreeBox, function(b) b:SetBox(LoadFree(Arg(0)), b:Pop()) end)
op(bc.LoadParamBox, function(b)
	local v = b:Unbox(b:LoadParam(Arg(0)))
	b:Saw(v)
	b:Push(v)
end)
op(bc.StoreParamBox, function(b)
	local v = b:Pop()
	b:SetBox(b:LoadParam(Arg(0)), v)
end)
op(bc.BoxParam, function(b) b:StoreParam(Arg(0), b:Box(b:LoadParam(Arg(0)))) end)
op(bc.BoxLocal, function(b) b:StoreLocal(Arg(0), b:Box(Nil())) end)
op(bc.LoadLocalBox, function(b)
	local v = b:Unbox(b:LoadLocal(Arg(0)))
	b:Saw(v)
	b:Push(v)
end)
op(bc.StoreLocalBox, function(b)
	local v = b:Pop()
	b:SetBox(b:LoadLocal(Arg(0)), v)
end)
op(bc.LoadConst, function(b) b:Push(LoadConst(Arg(0))) end)
op(bc.LoadInt31, function(b) b:Push(I31(Arg(0))) end)
top(bc.LoadInt31, {}, function(b) b:PushN(Extend(Arg(0))) end)
op(bc.Pop, function(b) b:Pop() end)
op(bc.Dup, function(b) b:Push(b:Peek()) end)
op(bc.Swap, function(b)
	local y = b:Pop()
	local x = b:Pop()
	b:Push(y)
	b:Push(x)
end)
for _, t in ipairs{ I, F } do
	top(bc.LoadLocal, { l = t }, function(b) b:PushN(b:LoadLocalN(Arg(0), t)) end)
	top(bc.StoreLocal, { t }, function(b) b:StoreLocalN(Arg(0), b:PopN(t)) end)
	top(bc.LoadParam, { l = t }, function(b) b:PushN(b:LoadParamN(Arg(0), t)) end)
	top(bc.StoreParam, { t }, function(b) b:StoreParamN(Arg(0), b:PopN(t)) end)
	top(bc.LoadConst, { c = t }, function(b) b:PushN(ConstN(0, t)) end)
	-- a string, or another const that's true
	if t == F then
		top(bc.LoadConst, { c = 'str' }, function(b) b:Push(Known(LoadConst(Arg(0)), 'str')) end)
		top(bc.LoadConst, { c = Tru }, function(b) b:Push(Known(LoadConst(Arg(0)), Tru)) end)
	end
	top(bc.Pop, { t }, function(b) b:PopN(t) end)
end
op(bc.Syscall, function(b) b:Syscall() end)
op(bc.Jmp, function(b) b:SetPc(Arg(0)) end)
op(bc.Jif, function(b)
	b:If(Truthy(b:Pop()), function(b) b:SetPc(Arg(0)) end)
end)
op(bc.JifNot, function(b)
	b:IfNot(Truthy(b:Pop()), function(b) b:SetPc(Arg(0)) end)
end)
op(bc.JifOrPop, function(b)
	b:If(Truthy(b:Peek()),
		function(b) b:SetPc(Arg(0)) end,
		function(b) b:Pop() end)
end)
op(bc.JifNotOrPop, function(b)
	b:If(Truthy(b:Peek()),
		function(b) b:Pop() end,
		function(b) b:SetPc(Arg(0)) end)
end)
-- These tests of a value known to be truthy (an int, a float or another truthy one) or falsy always go the same way
local function popty(b, t)
	if t == I or t == F then
		return b:PopN(t)
	end
	return b:Pop()
end
for _, t in ipairs{ I, F, Tru } do
	top(bc.Jif, { t }, function(b)
		popty(b, t)
		b:SetPc(Arg(0))
	end)
	top(bc.JifNot, { t }, function(b) popty(b, t) end)
	top(bc.JifOrPop, { t }, function(b)
		if t == Tru then
			b:Peek()
		else
			b:PushN(b:PopN(t))
		end
		b:SetPc(Arg(0))
	end)
	top(bc.JifNotOrPop, { t }, function(b) popty(b, t) end)
end
top(bc.Jif, { Fal }, function(b) b:Pop() end)
top(bc.JifNot, { Fal }, function(b)
	b:Pop()
	b:SetPc(Arg(0))
end)
top(bc.JifOrPop, { Fal }, function(b) b:Pop() end)
top(bc.JifNotOrPop, { Fal }, function(b)
	b:Peek()
	b:SetPc(Arg(0))
end)
op(bc.LoadFunc, function(b) b:Push(b:MakeClosure(LoadConst(Arg(1)), Arg(0))) end)
op(bc.LoadVarg, function(b) b:VargPushN(Arg(0)) end)
op(bc.AppendVarg, function(b) b:AppendVarg(Arg(0)) end)
op(bc.VargCount, function(b) b:Push(b:IntObjFromInt(b:VargCount())) end)
op(bc.Append, function(b) b:AppendN(Arg(0)) end)
-- Pops a global's value, raising "global 'x' already defined" unless it's nil. Arg is x's const
op(bc.ErrNNil, function(b)
	local v = b:Pop()
	b:IfNot(ObjMetalessEq(v, Nil()), function(b) b:Error('defined', LoadConst(Arg(0))) end)
end)
op(bc.Call, function(b) b:CallChain('norm', false) end)
op(bc.CallVarg, function(b) b:CallChain('norm', true) end)
op(bc.AppendCall, function(b) b:CallChain('push', false) end)
op(bc.AppendCallVarg, function(b) b:CallChain('push', true) end)
op(bc.Return, function(b) b:Ret() end)
op(bc.ReturnVarg, function(b)
	b:VargPush()
	b:RetVarg()
end)
-- the compiler puts a Return after these, for when the function isn't a Lua one & gets a normal call
op(bc.ReturnCall, function(b) b:CallChain('norm', false, true) end)
op(bc.ReturnCallVarg, function(b) b:CallChain('norm', true, true) end)

-- Call metamethod h with args if there is one, else raise a kind error about the args
local function MetaOr(b, h, callty, kind, ...)
	local args = table.pack(...)
	b:If(Truthy(h),
		function(b) b:CallMeta(callty, h, table.unpack(args, 1, args.n)) end,
		function(b) b:Error(kind, table.unpack(args, 1, args.n)) end)
end
op(bc.Not, function(b)
	b:Push(Select(Truthy(b:Pop()), False(), True()))
end)

op(bc.Len, function(b)
	local a = b:Pop()
	b:Typeck({a}, {
		{types.str, function(b, s) b:Push(b:IntObjFromInt(LoadStrLen(s))) end},
		{types.tbl, function(b, t)
			local function len(b) b:Push(b:IntObjFromInt(b:LoadTblLen(t))) end
			-- a table without a metatable has no __len to look for
			b:If(Truthy(Meta(t)), function(b)
				local h = b:MetaGet(t, Str('__len'))
				b:If(Truthy(h), function(b) b:CallMeta('norm', h, a, a) end, len)
			end, len)
		end},
	}, function(b)
		local h = b:MetaGet(a, Str('__len'))
		b:If(Truthy(h), function(b) b:CallMeta('norm', h, a, a) end, function(b) b:Error('len', a) end)
	end)
end)
fastop(bc.Len, function(b)
	local a = b:Pop()
	b:Typeck({a}, {
		{types.str, function(b, s) b:Push(b:IntObjFromInt(LoadStrLen(s))) end},
		{types.tbl, function(b, t)
			b:If(Truthy(Meta(t)),
				function(b) b:Slow(a) end,
				function(b) b:Push(b:IntObjFromInt(b:LoadTblLen(t))) end)
		end},
	}, function(b) b:Slow(a) end)
end)

op(bc.Neg, function(b)
	local a = b:Pop()
	b:Typeck({a}, {
		{types.int, function(b, a) b:Push(NumObj(b, Negate(LoadInt(a)))) end},
		{types.float, function(b, a) b:Push(NumObj(b, Negate(LoadFlt(a)))) end},
	}, function(b)
		MetaOr(b, b:MetaGet(a, Str('__unm')), 'norm', 'arith', a, a)
	end)
end)
fastop(bc.Neg, function(b)
	local a = b:Pop()
	b:Typeck({a}, {
		{types.int, function(b, a) b:Push(NumObj(b, Negate(LoadInt(a)))) end},
		{types.float, function(b, a) b:Push(NumObj(b, Negate(LoadFlt(a)))) end},
	}, function(b) b:Slow(a) end)
end)
for _, t in ipairs{ I, F } do
	top(bc.Neg, { t }, function(b) b:PushN(Negate(b:PopN(t))) end)
end

-- Arg is the constructor's size, na | nh << 16, raised by eval to what tables made here grew to
op(bc.TblNew, function(b)
	local t = b:NewTbl(Arg(0))
	b:SawTbl(t)
	b:Push(t)
end)
-- Table stays on the stack, constructors keep adding to it
op(bc.TblAdd, function(b)
	local v = b:Pop()
	local k = b:Pop()
	-- always the table from TblNew
	local t = As(b:Peek(), 'tbl')
	b:If(BadKey(k),
		function(b) b:Error('badkey', k) end,
		function(b) b:TblSet(t, k, v) end)
end)
-- name = v in a constructor: the key is a const
op(bc.TblAddK, function(b)
	local v = b:Pop()
	local t = As(b:Peek(), 'tbl')
	b:TblSet(t, LoadConst(Arg(0)), v)
end)
op(bc.TblSet, function(b)
	local k = b:Pop()
	local t = b:Pop()
	local v = b:Pop()
	local function walk(b)
		local h = b:NewIdxWalk(t, k, v)
		b:If(Truthy(h), function(b) b:CallMeta('none', h, b:IdxSelf(), k, v) end)
	end
	-- non tables need a __newindex
	b:Typeck({t}, {
		{types.tbl, walk},
	}, function(b)
		b:If(Truthy(b:MetaGet(t, Str('__newindex'))), walk, function(b) b:Error('index', t, k) end)
	end)
end)
-- Idx of a table by an int key, its value guessed a float & given unboxed: jit.lua uses this in place of the
-- typed Idx { I, 'tbl' } when it guessed a float for the value (see vm.jitpieces)
local idxf = mkblock(function(b)
	local k = b:PopN(I)
	local t = As(b:Pop(), 'tbl')
	local x = b:IdxGetF(t, k)
	b:If(b:IdxFHit(), function(b) b:PushN(x) end, function(b)
		local v = b:IdxWalkI(t, k)
		local recv = b:IdxSelf()
		b:If(b:IdxCalls(),
			function(b) b:CallMeta('norm', v, recv, NumObj(b, k)) end,
			function(b) b:PushGuardF(v) end)
	end)
end)
-- t is a table & the value a float, both keys & value kept unboxed
top(bc.TblSet, { I, 'tbl', F }, function(b)
	local k = b:PopN(I)
	local t = As(b:Pop(), 'tbl')
	local v = b:PopN(F)
	local h = b:NewIdxWalkIF(t, k, v)
	b:If(Truthy(h), function(b) b:CallMeta('none', h, b:IdxSelf(), NumObj(b, k), NumObj(b, v)) end)
end)
-- t is a table: no check for __newindex on another type. An int key the JIT has as an i64
for _, kt in ipairs{ I, 'str', '*' } do
	top(bc.TblSet, { kt, 'tbl' }, function(b)
		local k = kt == I and b:PopN(I) or b:Pop()
		local t = As(b:Pop(), 'tbl')
		local v = b:Pop()
		local h
		if kt == I then
			h = b:NewIdxWalkI(t, k, v)
		elseif kt == 'str' then
			h = b:NewIdxWalkS(t, As(k, 'str'), v)
		else
			h = b:NewIdxWalk(t, k, v)
		end
		b:If(Truthy(h), function(b) b:CallMeta('none', h, b:IdxSelf(), kt == I and NumObj(b, k) or k, v) end)
	end)
end
-- int key the JIT has as an i64, boxed only for a metamethod or an error
top(bc.TblSet, { I }, function(b)
	local k = b:PopN(I)
	local t = b:Pop()
	local v = b:Pop()
	local function walk(b)
		local h = b:NewIdxWalkI(t, k, v)
		b:If(Truthy(h), function(b) b:CallMeta('none', h, b:IdxSelf(), NumObj(b, k), v) end)
	end
	b:Typeck({t}, {
		{types.tbl, walk},
	}, function(b)
		b:If(Truthy(b:MetaGet(t, Str('__newindex'))), walk, function(b) b:Error('index', t, NumObj(b, k)) end)
	end)
end)
-- string key
top(bc.TblSet, { 'str' }, function(b)
	local k = As(b:Pop(), 'str')
	local t = b:Pop()
	local v = b:Pop()
	local function walk(b)
		local h = b:NewIdxWalkS(t, k, v)
		b:If(Truthy(h), function(b) b:CallMeta('none', h, b:IdxSelf(), k, v) end)
	end
	b:Typeck({t}, {
		{types.tbl, walk},
	}, function(b)
		b:If(Truthy(b:MetaGet(t, Str('__newindex'))), walk, function(b) b:Error('index', t, k) end)
	end)
end)

-- What a compare does with its result c, an i32 flag. Compares push true or false.
-- The fused compare & jump ops (JifLt etc) sit right before a Jif or JifNot, which only runs
-- when a metamethod's result comes back. Otherwise they jump to its target or past it
local function PushBool(b, c)
	b:Push(Select(c, True(), False()))
end
local function JumpIf(b, c)
	b:If(c,
		function(b) b:SetPc(ArgAt(1)) end,
		function(b) b:SetPc(Add(Pc(), Int(5))) end)
end
local function JumpIfNot(b, c)
	b:If(c,
		function(b) b:SetPc(Add(Pc(), Int(5))) end,
		function(b) b:SetPc(ArgAt(1)) end)
end

local function eqop(code, res)
	op(code, function(b)
		local y = b:Pop() -- top of stack is right operand
		local x = b:Pop()
		b:If(ObjMetalessEq(x, y),
			function(b) res(b, Int(1)) end,
			function(b)
				b:If(And(IsTbl(x), IsTbl(y)),
					function(b)
						local h = b:BinMeta(x, y, Str('__eq'))
						b:If(Truthy(h),
							function(b) b:CallMeta('bool', h, x, y) end,
							function(b) res(b, Int(0)) end)
					end,
					function(b) res(b, Int(0)) end)
			end)
	end)
end
eqop(bc.CmpEq, PushBool)
eqop(bc.JifEq, JumpIf)
eqop(bc.JifNotEq, JumpIfNot)
-- an int & a float aren't compared here: as floats, big ints would compare equal to floats near them
for _, v in ipairs{ {bc.CmpEq, PushBool}, {bc.JifEq, JumpIf}, {bc.JifNotEq, JumpIfNot} } do
	for _, t in ipairs{ I, F } do
		top(v[1], { t, t }, function(b)
			local y = b:PopN(t)
			local x = b:PopN(t)
			v[2](b, Eq(x, y))
		end)
	end
	-- an int & any object, like a compare with an int constant. Only a float needs obj.eq, anything else isn't equal
	for _, intx in ipairs{ true, false } do
		top(v[1], intx and { '*', I } or { I, '*' }, function(b)
			local y, x
			if intx then
				y = b:Pop()
				x = b:PopN(I)
			else
				y = b:PopN(I)
				x = b:Pop()
			end
			local i, o = intx and x or y, intx and y or x
			b:Typeck({o}, {
				{types.int, function(b, o) v[2](b, Eq(i, LoadInt(o))) end},
				{types.float, function(b, o) v[2](b, ObjMetalessEq(NumObj(b, i), o)) end},
			}, function(b) v[2](b, Int(0)) end)
		end)
	end
end
-- x compared with a string k, either side: no __eq, as k isn't a table
for _, v in ipairs{ {bc.CmpEq, PushBool}, {bc.JifEq, JumpIf}, {bc.JifNotEq, JumpIfNot} } do
	for _, ktop in ipairs{ true, false } do
		top(v[1], ktop and { 'str', '*' } or { '*', 'str' }, function(b)
			local y = b:Pop()
			local x = b:Pop()
			if ktop then
				v[2](b, StrEq(x, As(y, 'str')))
			else
				v[2](b, StrEq(y, As(x, 'str')))
			end
		end)
	end
end

op(bc.IsNil, function(b) b:Push(Select(IsNull(b:Pop()), True(), False())) end)
op(bc.JifNil, function(b)
	b:If(IsNull(b:Pop()), function(b) b:SetPc(Arg(0)) end)
end)
op(bc.JifNotNil, function(b)
	b:IfNot(IsNull(b:Pop()), function(b) b:SetPc(Arg(0)) end)
end)
for _, t in ipairs{ I, F, Tru } do
	top(bc.Not, { t }, function(b)
		popty(b, t)
		b:Push(False())
	end)
end
top(bc.Not, { Fal }, function(b)
	b:Pop()
	b:Push(True())
end)
for _, t in ipairs{ I, F, NonNil } do
	top(bc.IsNil, { t }, function(b)
		popty(b, t)
		b:Push(False())
	end)
	top(bc.JifNil, { t }, function(b) popty(b, t) end)
	top(bc.JifNotNil, { t }, function(b)
		popty(b, t)
		b:SetPc(Arg(0))
	end)
end
top(bc.IsNil, { Nil1 }, function(b)
	b:Pop()
	b:Push(True())
end)
top(bc.JifNil, { Nil1 }, function(b)
	b:Pop()
	b:SetPc(Arg(0))
end)
top(bc.JifNotNil, { Nil1 }, function(b) b:Pop() end)

-- int x cmp float y, & float x cmp int y as y flipped cmp x. As floats, big ints would round
local function mixcmp(ord, x, y, xint)
	local flip = { lt = 'gt', le = 'ge', gt = 'lt', ge = 'le' }
	if xint then
		return CmpIF(x, y, ord)
	else
		return CmpIF(y, x, flip[ord])
	end
end
local function cmpop(code, cmp, metamethod, swap, res, ord)
	op(code, function(b)
		local y = b:Pop() -- top of stack is right operand
		local x = b:Pop()
		b:Typeck({x, y}, {
			{types.int, types.int, function(b, x, y)
				res(b, cmp(LoadInt(x), LoadInt(y)))
			end},
			{types.float, types.float, function(b, x, y)
				res(b, cmp(LoadFlt(x), LoadFlt(y)))
			end},
			{types.str, types.str, function(b, x, y)
				res(b, cmp(StrCmp(x, y), Int(0)))
			end},
			{types.int, types.float, function(b, x, y)
				res(b, mixcmp(ord, LoadInt(x), LoadFlt(y), true))
			end},
			{types.float, types.int, function(b, x, y)
				res(b, mixcmp(ord, LoadFlt(x), LoadInt(y), false))
			end},
		}, function(b)
			if swap then
				MetaOr(b, b:BinMeta(y, x, Str(metamethod)), 'bool', 'compare', y, x)
			else
				MetaOr(b, b:BinMeta(x, y, Str(metamethod)), 'bool', 'compare', x, y)
			end
		end)
	end)
	fastop(code, function(b)
		local y = b:Pop()
		local x = b:Pop()
		b:Typeck({x, y}, {
			{types.int, types.int, function(b, x, y)
				res(b, cmp(LoadInt(x), LoadInt(y)))
			end},
			{types.float, types.float, function(b, x, y)
				res(b, cmp(LoadFlt(x), LoadFlt(y)))
			end},
		}, function(b) b:Slow(x, y) end)
	end)
	for _, c in ipairs(numpairs) do
		local tx, ty = c[1], c[2]
		top(code, { ty, tx }, function(b)
			local y = b:PopN(ty)
			local x = b:PopN(tx)
			if tx ~= ty then
				res(b, mixcmp(ord, x, y, tx == I))
			else
				res(b, cmp(x, y))
			end
		end)
	end
end
for _, v in ipairs{ {'', PushBool}, {'Jif', JumpIf}, {'JifNot', JumpIfNot} } do
	local pre, res = v[1], v[2]
	cmpop(bc[pre == '' and 'CmpLe' or pre .. 'Le'], Le, '__le', false, res, 'le')
	cmpop(bc[pre == '' and 'CmpLt' or pre .. 'Lt'], Lt, '__lt', false, res, 'lt')
	cmpop(bc[pre == '' and 'CmpGe' or pre .. 'Ge'], Ge, '__le', true, res, 'ge')
	cmpop(bc[pre == '' and 'CmpGt' or pre .. 'Gt'], Gt, '__lt', true, res, 'gt')
end

-- zero is the error kind to raise for an int divided by 0, for // & %
local function binmathop(code, floatlogic, intlogic, metamethod, zero)
	-- push intlogic(x, y) using push, raising zero's error when y is 0
	local function intop(b, x, y, push)
		if zero then
			b:If(Eq(y, Int64(0)),
				function(b) b:Error(zero) end,
				function(b) push(b, intlogic(x, y)) end)
		else
			push(b, intlogic(x, y))
		end
	end
	op(code, function(b)
		local y = b:Pop() -- top of stack is right operand
		local x = b:Pop()
		b:Typeck({x, y}, {
			{types.int, types.int, function(b, x, y)
				intop(b, LoadInt(x), LoadInt(y), function(b, v) b:Push(NumObj(b, v)) end)
			end},
			{types.float, types.float, function(b, x, y)
				b:Push(NumObj(b, floatlogic(LoadFlt(x), LoadFlt(y))))
			end},
			{types.int, types.float, function(b, x, y)
				b:Push(NumObj(b, floatlogic(Int64Flt(LoadInt(x)), LoadFlt(y))))
			end},
			{types.float, types.int, function(b, x, y)
				b:Push(NumObj(b, floatlogic(LoadFlt(x), Int64Flt(LoadInt(y)))))
			end},
		}, function(b)
			MetaOr(b, b:BinMeta(x, y, Str(metamethod)), 'norm', 'arith', x, y)
		end)
	end)
	if not zero then
		fastop(code, function(b)
			local y = b:Pop()
			local x = b:Pop()
			b:Typeck({x, y}, {
				{types.int, types.int, function(b, x, y)
					b:Push(NumObj(b, intlogic(LoadInt(x), LoadInt(y))))
				end},
				{types.float, types.float, function(b, x, y)
					b:Push(NumObj(b, floatlogic(LoadFlt(x), LoadFlt(y))))
				end},
			}, function(b) b:Slow(x, y) end)
		end)
	end
	for _, c in ipairs(numpairs) do
		local tx, ty = c[1], c[2]
		top(code, { ty, tx }, function(b)
			local y = b:PopN(ty)
			local x = b:PopN(tx)
			if tx == I and ty == I then
				intop(b, x, y, function(b, v) b:PushN(v) end)
			else
				b:PushN(floatlogic(tx == I and Int64Flt(x) or x, ty == I and Int64Flt(y) or y))
			end
		end)
	end
	if zero then
		return
	end
	-- a number kept as an object (N) with another number. These come after the I & F pairs, as a version for N
	-- fits an I or an F too.
	-- val calls fn(b, v, isint) with x's value: an i64 for an int, else an f64
	local function val(b, x, t, fn)
		if t == I then
			fn(b, x, true)
		elseif t == F then
			fn(b, x, false)
		else
			b:Typeck({x}, {
				{types.float, function(b, x) fn(b, LoadFlt(x), false) end},
			}, function(b) fn(b, LoadInt(As(x, 'int')), true) end)
		end
	end
	local function f64(v, isint)
		return isint and Int64Flt(v) or v
	end
	-- Div & Pow give a float for ints too
	local fltres = intlogic ~= floatlogic
	for _, c in ipairs{ {N, F}, {F, N}, {N, I}, {I, N}, {N, N} } do
		local tx, ty = c[1], c[2]
		top(code, { ty, tx }, function(b)
			local y = ty == N and b:Pop() or b:PopN(ty)
			local x = tx == N and b:Pop() or b:PopN(tx)
			val(b, x, tx, function(b, x, xint)
				val(b, y, ty, function(b, y, yint)
					if tx == F or ty == F or fltres then
						b:PushN(floatlogic(f64(x, xint), f64(y, yint)))
					elseif xint and yint then
						b:Push(Known(NumObj(b, intlogic(x, y)), N))
					else
						b:Push(Known(NumObj(b, floatlogic(f64(x, xint), f64(y, yint))), N))
					end
				end)
			end)
		end)
	end
end
local function binmathop_mono(code, mop, metamethod)
	return binmathop(code, mop, mop, metamethod)
end
binmathop_mono(bc.Add, Add, '__add')
binmathop_mono(bc.Sub, Sub, '__sub')
binmathop_mono(bc.Mul, Mul, '__mul')
binmathop(bc.Div,
	Div,
	function(a, b)
		return Div(Int64Flt(a), Int64Flt(b))
	end,
	'__div')
binmathop(bc.IDiv, IDiv, IDiv, '__idiv', 'idivzero')
binmathop(bc.Pow,
	Pow,
	function(a, b)
		return Pow(Int64Flt(a), Int64Flt(b))
	end,
	'__pow')
binmathop(bc.Mod, Mod, Mod, '__mod', 'modzero')
-- Bitwise ops on ints, floats with an int value turn into ints. push(b, i64s...) runs once each float
-- in xs is checked, objs are the operands boxed for the error when one has no int value
local function bitints(b, xs, isf, objs, push)
	local function step(b, i, ints)
		if i > #xs then
			push(b, table.unpack(ints))
		elseif isf[i] then
			b:If(FltIsInt(xs[i]),
				function(b)
					ints[i] = Flt64Int(xs[i])
					step(b, i + 1, ints)
				end,
				function(b) b:Error('toint', table.unpack(objs(b))) end)
		else
			ints[i] = xs[i]
			step(b, i + 1, ints)
		end
	end
	step(b, 1, {})
end
local function binbitop(code, mop, metamethod)
	op(code, function(b)
		local y = b:Pop() -- top of stack is right operand
		local x = b:Pop()
		local function objs() return { x, y } end
		local function push(b, xi, yi) b:Push(NumObj(b, mop(xi, yi))) end
		b:Typeck({x, y}, {
			{types.int, types.int, function(b, x, y)
				b:Push(NumObj(b, mop(LoadInt(x), LoadInt(y))))
			end},
			{types.float, types.float, function(b, x, y)
				bitints(b, { LoadFlt(x), LoadFlt(y) }, { true, true }, objs, push)
			end},
			{types.int, types.float, function(b, x, y)
				bitints(b, { LoadInt(x), LoadFlt(y) }, { false, true }, objs, push)
			end},
			{types.float, types.int, function(b, x, y)
				bitints(b, { LoadFlt(x), LoadInt(y) }, { true, false }, objs, push)
			end},
		}, function(b)
			MetaOr(b, b:BinMeta(x, y, Str(metamethod)), 'norm', 'bitwise', x, y)
		end)
	end)
	for _, c in ipairs(numpairs) do
		local tx, ty = c[1], c[2]
		top(code, { ty, tx }, function(b)
			local y = b:PopN(ty)
			local x = b:PopN(tx)
			bitints(b, { x, y }, { tx == F, ty == F },
				function(b) return { NumObj(b, x), NumObj(b, y) } end,
				function(b, xi, yi) b:PushN(mop(xi, yi)) end)
		end)
	end
end
binbitop(bc.BAnd, BAnd, '__band')
binbitop(bc.BOr, BOr, '__bor')
binbitop(bc.BXor, BXor, '__bxor')
binbitop(bc.Shr, Shr, '__shr')
binbitop(bc.Shl, Shl, '__shl')
op(bc.BNot, function(b)
	local a = b:Pop()
	b:Typeck({a}, {
		{types.int, function(b, a)
			b:Push(NumObj(b, BXor(LoadInt(a), Int64(-1))))
		end},
		{types.float, function(b, a)
			bitints(b, { LoadFlt(a) }, { true }, function() return { a, a } end,
				function(b, ai) b:Push(NumObj(b, BXor(ai, Int64(-1)))) end)
		end},
	}, function(b)
		MetaOr(b, b:MetaGet(a, Str('__bnot')), 'norm', 'bitwise', a, a)
	end)
end)
for _, t in ipairs{ I, F } do
	top(bc.BNot, { t }, function(b)
		local a = b:PopN(t)
		bitints(b, { a }, { t == F }, function(b) return { NumObj(b, a), NumObj(b, a) } end,
			function(b, ai) b:PushN(BXor(ai, Int64(-1))) end)
	end)
end

op(bc.Concat, function(b)
	local y = b:Pop()
	local x = b:Pop()
	-- strings & numbers concat directly, numbers turn into strings first
	local function asstr(b, v)
		if out(v) == 'str' then
			return v
		end
		return b:ToString(v)
	end
	local cases = {}
	local strnum = {types.str, types.int, types.float}
	for _, tx in ipairs(strnum) do
		for _, ty in ipairs(strnum) do
			cases[#cases+1] = {tx, ty, function(b, x, y)
				b:Push(b:StrConcat(asstr(b, x), asstr(b, y)))
			end}
		end
	end
	b:Typeck({x, y}, cases, function(b)
		MetaOr(b, b:BinMeta(x, y, Str('__concat')), 'norm', 'concat', x, y)
	end)
end)
-- A string with a string or number: no metamethod. pat is y's type then x's, as y is on top
local strnum = { str = function(b, v) return As(v, 'str') end, [I] = function(b, v) return b:ToString(NumObj(b, v)) end }
strnum[F] = strnum[I]
for _, c in ipairs{ {'str', 'str'}, {'str', I}, {I, 'str'}, {'str', F}, {F, 'str'} } do
	top(bc.Concat, c, function(b)
		local y = c[1] == 'str' and b:Pop() or b:PopN(c[1])
		local x = c[2] == 'str' and b:Pop() or b:PopN(c[2])
		b:Push(b:StrConcat(strnum[c[2]](b, x), strnum[c[1]](b, y)))
	end)
end
-- ConcatN n, then n-1 Concats: a chain like a .. b .. c. When all n values are strings or numbers it joins them
-- & jumps past the Concats (to arg 1), else they do it pairwise, with metamethods & errors
op(bc.ConcatN, function(b)
	b:If(b:ConcatN(Arg(0)), function(b) b:SetPc(Arg(1)) end)
end)
-- ConcatN of n values, for JIT'd code: vm.jitpieces makes a piece of each n, so the values can stay in slots
local function concatn(n)
	return mkblock(function(b)
		local vs, ss = {}, {}
		for i = n, 1, -1 do
			vs[i] = b:Pop()
		end
		for i = 1, n do
			ss[i] = b:StrOf(vs[i])
		end
		local bad = IsNull(ss[1])
		for i = 2, n do
			bad = Or(bad, IsNull(ss[i]))
		end
		b:If(bad, function(b)
			for i = 1, n do
				b:Push(vs[i])
			end
		end, function(b)
			local strs = {}
			for i = 1, n do
				strs[i] = As(ss[i], 'str')
			end
			b:Push(Known(b:StrJoin(table.unpack(strs)), 'str'))
			b:SetPc(Arg(1))
		end)
	end)
end
-- Append of n values, for JIT'd code: vm.jitpieces makes a piece of each n, so the values & the table can stay in slots
local function appendk(n)
	return mkblock(function(b)
		local vs = {}
		for i = n, 1, -1 do
			vs[i] = b:Pop()
		end
		b:TblFill(As(b:Peek(), 'tbl'), table.unpack(vs))
	end)
end
-- x .. '' without pushing the ''
op(bc.ToStr, function(b)
	local x = b:Pop()
	b:Typeck({x}, {
		{types.str, function(b, s) b:Push(s) end},
		{types.int, function(b, n) b:Push(b:ToString(n)) end},
		{types.float, function(b, n) b:Push(b:ToString(n)) end},
	}, function(b)
		MetaOr(b, b:BinMeta(x, Str(''), Str('__concat')), 'norm', 'concat', x, Str(''))
	end)
end)
top(bc.ToStr, { 'str' }, function(b) b:Push(As(b:Pop(), 'str')) end)

-- Stack has init, limit & step. Arg 0 is the first of 3 locals for the loop's state, arg 1 the pc after the loop
-- ty is the type of the 3 locals when known: 'i64' or 'f64'
local function forprep(b, ty)
	local step = b:Pop()
	local limit = b:Pop()
	local init = b:Pop()
	local st = b:ForPrep(Arg(0), init, limit, step, ty)
	b:If(st, function(b)
		b:If(Eq(st, Int(1)),
			function(b) b:SetPc(Arg(1)) end,
			function(b) b:ForCoerce(init, limit, step) end)
	end)
end
op(bc.ForPrep, function(b) forprep(b) end)
-- int init & step make an int loop, a float in either a float loop. The limit doesn't matter
top(bc.ForPrep, { I, '*', I }, function(b) forprep(b, I) end)
for _, c in ipairs{ {F, F}, {F, I}, {I, F} } do
	top(bc.ForPrep, { c[1], '*', c[2] }, function(b) forprep(b, F) end)
end
-- Next step of the loop: locals n, n+1 & n+2 are the counter, the last value & step for ints,
-- or counter, limit & step for floats. Goes to the pc in arg 1 while the loop runs
op(bc.ForLoop, function(b)
	local i = b:LoadLocal(Arg(0))
	local lim = b:LoadLocal(Add(Arg(0), Int(1)))
	local step = b:LoadLocal(Add(Arg(0), Int(2)))
	b:Typeck({i}, {
		{types.int, function(b, i)
			b:IfNot(Eq(LoadInt(i), LoadInt(As(lim, 'int'))), function(b)
				b:StoreLocal(Arg(0), b:IntObjFromInt64(Add(LoadInt(i), LoadInt(As(step, 'int')))))
				b:SetPc(Arg(1))
			end)
		end},
		{types.float, function(b, i)
			local s = LoadFlt(As(step, 'float'))
			local l = LoadFlt(As(lim, 'float'))
			local n = b:FltObjFromFlt(Add(LoadFlt(i), s))
			b:If(Select(Lt(Flt64(0), s), Le(LoadFlt(n), l), Le(l, LoadFlt(n))), function(b)
				b:StoreLocal(Arg(0), n)
				b:SetPc(Arg(1))
			end)
		end},
	})
end)
top(bc.ForLoop, { l = I }, function(b)
	local i = b:LoadLocalN(Arg(0), I)
	local lim = b:LoadLocalN(Add(Arg(0), Int(1)), I)
	local step = b:LoadLocalN(Add(Arg(0), Int(2)), I)
	b:IfNot(Eq(i, lim), function(b)
		b:StoreLocalN(Arg(0), Add(i, step))
		b:SetPc(Arg(1))
	end)
end)
top(bc.ForLoop, { l = F }, function(b)
	local i = b:LoadLocalN(Arg(0), F)
	local l = b:LoadLocalN(Add(Arg(0), Int(1)), F)
	local s = b:LoadLocalN(Add(Arg(0), Int(2)), F)
	local n = Add(i, s)
	b:If(Select(Lt(Flt64(0), s), Le(n, l), Le(l, n)), function(b)
		b:StoreLocalN(Arg(0), n)
		b:SetPc(Arg(1))
	end)
end)

-- Arg 0 is the first of a generic for's 4 locals: the iterator, its state, the control value & the 2nd value.
-- When the iterator is next or ipairs' & the state is a table, it sets the last 2 & goes to the pc in arg 1.
-- Else the Call after it does the step
op(bc.ForIn, function(b)
	local f = b:LoadLocal(Arg(0))
	local s = b:LoadLocal(Add(Arg(0), Int(1)))
	local c = b:LoadLocal(Add(Arg(0), Int(2)))
	b:If(b:ForStep(f, s, c), function(b)
		b:StoreLocal(Add(Arg(0), Int(2)), b:ForKey())
		b:StoreLocal(Add(Arg(0), Int(3)), b:ForVal())
		b:SetPc(Arg(1))
	end)
end)

op(bc.Idx, function(b)
	local k = b:Pop()
	local t = b:Pop()
	-- only tables, vecs & values with an __index can be indexed
	b:IfNot(IsTblOrVec(t), function(b)
		b:IfNot(Truthy(b:MetaGet(t, Str('__index'))), function(b) b:Error('index', t, k) end)
	end)
	local v = b:IdxWalk(t, k)
	local recv = b:IdxSelf()
	b:If(b:IdxCalls(),
		function(b) b:CallMeta('norm', v, recv, k) end,
		function(b)
			b:SawIdx(v, t, k)
			b:Push(v)
		end)
end)
-- t is a table: no check that it can be indexed. An int key the JIT has as an i64
for _, kt in ipairs{ I, 'str', '*' } do
	top(bc.Idx, { kt, 'tbl' }, function(b)
		local k = kt == I and b:PopN(I) or b:Pop()
		local t = As(b:Pop(), 'tbl')
		local v
		if kt == I then
			v = b:IdxWalkI(t, k)
		elseif kt == 'str' then
			v = b:IdxWalkS(t, As(k, 'str'))
		else
			v = b:IdxWalk(t, k)
		end
		local recv = b:IdxSelf()
		b:If(b:IdxCalls(),
			function(b) b:CallMeta('norm', v, recv, kt == I and NumObj(b, k) or k) end,
			function(b) b:Push(v) end)
	end)
end
top(bc.Idx, { I }, function(b)
	local k = b:PopN(I)
	local t = b:Pop()
	b:IfNot(IsTblOrVec(t), function(b)
		b:IfNot(Truthy(b:MetaGet(t, Str('__index'))), function(b) b:Error('index', t, NumObj(b, k)) end)
	end)
	local v = b:IdxWalkI(t, k)
	local recv = b:IdxSelf()
	b:If(b:IdxCalls(),
		function(b) b:CallMeta('norm', v, recv, NumObj(b, k)) end,
		function(b) b:Push(v) end)
end)
top(bc.Idx, { 'str' }, function(b)
	local k = As(b:Pop(), 'str')
	local t = b:Pop()
	b:IfNot(IsTblOrVec(t), function(b)
		b:IfNot(Truthy(b:MetaGet(t, Str('__index'))), function(b) b:Error('index', t, k) end)
	end)
	local v = b:IdxWalkS(t, k)
	local recv = b:IdxSelf()
	b:If(b:IdxCalls(),
		function(b) b:CallMeta('norm', v, recv, k) end,
		function(b) b:Push(v) end)
end)

-- Builtins written in microcode: the common case of each, inlined by the JIT where a call is guessed to call it
-- (see jit.lua's guess & vm.jitpieces' dcall). Without op the wasm builtin (std.lua) does the rest.
-- With op the builtin's bytecode is that op then Return (see rt.lua), its args are its params, or with vparam
-- its 1 arg is a vararg. Where inlined code bails, the op calls the prelude's argfn instead (ArgErr).
-- body(b, A) ends each branch with A.ret(b, results) or A.bail(b), which makes the normal call instead.
-- A.num(b, x) is the number result x (an i32, i64 or f64) as an object, or as it is where the result stays unboxed.
-- A.arg(i) is arg i from 0, nil past the args, A.argc how many args, A.retc how many results the call keeps.
-- inline lists the arg counts a Call op can have to get the builtin inlined, rets the counts of results it keeps
-- (any when there's no rets).
-- varg: inlined at a CallVarg op with 1 fixed arg, A.nvarg & A.varg(i) read the caller's varargs.
--   Also at a ReturnCallVarg, where A.exact says the results it gives have to be all of them.
-- res: it always gives 1 result, so it can be inlined at a tail call. 'i64' or 'f64' when that's most likely an int
--   or float, else '*'. With 'i64' or 'f64' there's also a version giving that unboxed, its other results bail
-- name is the builtin's name in rt.lua & sys.lua
local builtins = {}
local function builtin(name, def)
	def.name = name
	builtins[#builtins+1] = def
end

-- Is s the string "#"
local function IsHash(s)
	return Select(Eq(LoadStrLen(s), Int(1)), Eq(StrByte(s, Int(0)), Int(string.byte('#'))), Int(0))
end

builtin('type', {
	res = '*',
	op = bc.BType,
	vparam = true,
	inline = { 1 },
	body = function(b, A)
		local v = A.arg(0)
		local function is(name)
			return function(b) A.ret(b, { Str(name) }) end
		end
		b:Typeck({v}, {
			{types.int, is('number')},
			{types.float, is('number')},
			{types.str, is('string')},
			{types.tbl, is('table')},
			{types.functy, is('function')},
			{types.single, function(b)
				b:If(ObjMetalessEq(v, Nil()), is('nil'), is('boolean'))
			end},
			{types.vec, is('userdata')},
			{types.udata, is('userdata')},
		}, is('thread'))
	end,
})
builtin('math_type', {
	res = '*',
	op = bc.BMathType,
	params = 1,
	inline = { 1 },
	body = function(b, A)
		b:Typeck({A.arg(0)}, {
			{types.int, function(b) A.ret(b, { Str('integer') }) end},
			{types.float, function(b) A.ret(b, { Str('float') }) end},
		}, function(b) A.ret(b, { Nil() }) end)
	end,
})
builtin('rawequal', {
	res = '*',
	op = bc.BRawequal,
	params = 2,
	inline = { 2 },
	body = function(b, A)
		A.ret(b, { Select(ObjMetalessEq(A.arg(0), A.arg(1)), True(), False()) })
	end,
})
builtin('rawlen', {
	res = I,
	op = bc.BRawlen,
	params = 1,
	inline = { 1 },
	body = function(b, A)
		b:Typeck({A.arg(0)}, {
			{types.str, function(b, s) A.ret(b, { A.num(b, LoadStrLen(s)) }) end},
			{types.tbl, function(b, t) A.ret(b, { A.num(b, b:LoadTblLen(t)) }) end},
		}, A.bail)
	end,
})
builtin('rawget', {
	res = '*',
	op = bc.BRawget,
	params = 2,
	inline = { 2 },
	body = function(b, A)
		local k = A.arg(1)
		b:Typeck({A.arg(0)}, {
			{types.tbl, function(b, t) A.ret(b, { b:TblGet(t, k) }) end},
		}, A.bail)
	end,
})
builtin('math_abs', {
	res = '*',
	op = bc.BMathAbs,
	params = 1,
	inline = { 1 },
	body = function(b, A)
		b:Typeck({A.arg(0)}, {
			{types.int, function(b, i)
				local x = LoadInt(i)
				A.ret(b, { b:IntObjFromInt64(Select(Lt(x, Int64(0)), Negate(x), x)) })
			end},
			{types.float, function(b, x) A.ret(b, { b:FltObjFromFlt(Abs(LoadFlt(x))) }) end},
		}, A.bail)
	end,
})
-- floor & ceil: an int stays as it is, a float rounds to an int when it fits, else stays a float
local function round(fn)
	return function(b, A)
		b:Typeck({A.arg(0)}, {
			{types.int, function(b, i) A.ret(b, { i }) end},
			{types.float, function(b, x)
				local r = fn(LoadFlt(x))
				b:If(FltFitsInt(r),
					function(b) A.ret(b, { A.num(b, Flt64Int(r)) }) end,
					function(b) A.ret(b, { A.num(b, r) }) end)
			end},
		}, A.bail)
	end
end
builtin('math_floor', { res = I, op = bc.BMathFloor, params = 1, inline = { 1 }, body = round(Floor) })
builtin('math_ceil', { res = I, op = bc.BMathCeil, params = 1, inline = { 1 }, body = round(Ceil) })
builtin('math_sqrt', {
	res = F,
	op = bc.BMathSqrt,
	params = 1,
	inline = { 1 },
	body = function(b, A)
		b:Typeck({A.arg(0)}, {
			{types.float, function(b, x) A.ret(b, { A.num(b, Sqrt(LoadFlt(x))) }) end},
			{types.int, function(b, i) A.ret(b, { A.num(b, Sqrt(Int64Flt(LoadInt(i)))) }) end},
		}, A.bail)
	end,
})
-- A number as an f64, for the math functions below: fn(b, x), or bail for anything else
local function numf64(b, A, v, fn)
	b:Typeck({v}, {
		{types.float, function(b, x) fn(b, LoadFlt(x)) end},
		{types.int, function(b, i) fn(b, Int64Flt(LoadInt(i))) end},
	}, A.bail)
end
-- math.sin(x) & co, x a number
local function mathfn(name, mop)
	builtin(name, {
		res = F,
		inline = { 1 },
		body = function(b, A)
			numf64(b, A, A.arg(0), function(b, x) A.ret(b, { A.num(b, mop(x)) }) end)
		end,
	})
end
mathfn('math_sin', Sin)
mathfn('math_cos', Cos)
mathfn('math_tan', Tan)
mathfn('math_asin', Asin)
mathfn('math_acos', Acos)
mathfn('math_exp', Exp)
-- math.log(x) & math.log(x, base), as the wasm builtin does it
builtin('math_log', {
	res = F,
	inline = { 1, 2 },
	body = function(b, A)
		numf64(b, A, A.arg(0), function(b, x)
			if A.argc == 1 then
				A.ret(b, { A.num(b, Log(x)) })
				return
			end
			numf64(b, A, A.arg(1), function(b, base) A.ret(b, { A.num(b, Div(Log(x), Log(base))) }) end)
		end)
	end,
})
-- math.atan(y) & math.atan(y, x)
builtin('math_atan', {
	res = F,
	inline = { 1, 2 },
	body = function(b, A)
		numf64(b, A, A.arg(0), function(b, y)
			if A.argc == 1 then
				A.ret(b, { A.num(b, Atan(y)) })
				return
			end
			numf64(b, A, A.arg(1), function(b, x) A.ret(b, { A.num(b, Atan2(y, x)) }) end)
		end)
	end,
})
-- math.max & math.min of 2 or 3 ints or 2 or 3 floats: the first arg no later one is above (max) or below (min).
-- A mix of ints & floats bails
local function minmax(name, ismax)
	builtin(name, {
		res = '*',
		inline = { 2, 3 },
		body = function(b, A)
			local args, ints, flts = {}, {}, {}
			for i = 1, A.argc do
				args[i] = A.arg(i - 1)
				ints[i] = types.int
				flts[i] = types.float
			end
			local function pick(load)
				return function(b, ...)
					local vs = { ... }
					local r, x = vs[1], load(vs[1])
					for i = 2, #vs do
						local y = load(vs[i])
						local up = ismax and Lt(x, y) or Lt(y, x)
						r = Select(up, vs[i], r)
						x = Select(up, y, x)
					end
					A.ret(b, { r })
				end
			end
			ints[#ints+1] = pick(LoadInt)
			flts[#flts+1] = pick(LoadFlt)
			b:Typeck(args, { ints, flts }, A.bail)
		end,
	})
end
minmax('math_max', true)
minmax('math_min', false)
builtin('setmetatable', {
	res = '*',
	op = bc.BSetmetatable,
	params = 2,
	inline = { 2 },
	body = function(b, A)
		b:Typeck({A.arg(0)}, {
			{types.tbl, function(b, t)
				b:If(b:SetMeta(t, A.arg(1)), function(b) A.ret(b, { t }) end, A.bail)
			end},
		}, A.bail)
	end,
})
-- assert(v, ...) of a true v
builtin('assert', {
	inline = { 1, 2, 3 },
	body = function(b, A)
		b:If(Truthy(A.arg(0)), function(b)
			local res = {}
			for r = 1, A.retc do
				res[r] = A.arg(r - 1)
			end
			A.ret(b, res)
		end, A.bail)
	end,
})
-- string.byte(s) & string.byte(s, i): one byte, i in 1..#s
builtin('string_byte', {
	res = I,
	inline = { 1, 2 },
	body = function(b, A)
		local function byte(b, s, i)
			b:If(And(Le(Int(1), i), Le(i, LoadStrLen(s))),
				function(b) A.ret(b, { A.num(b, StrByte(s, Sub(i, Int(1)))) }) end,
				A.bail)
		end
		if A.argc == 1 then
			b:Typeck({A.arg(0)}, {
				{types.str, function(b, s) byte(b, s, Int(1)) end},
			}, A.bail)
			return
		end
		b:Typeck({A.arg(0), A.arg(1)}, {
			{types.str, types.int, function(b, s, i) byte(b, s, LoadInt31(i)) end},
		}, A.bail)
	end,
})
-- string.char(c): c in 0..255
builtin('string_char', {
	res = '*',
	inline = { 1 },
	body = function(b, A)
		b:Typeck({A.arg(0)}, {
			{types.int, function(b, i)
				-- an int struct reads as -2^31 & bails
				local c = LoadInt31(i)
				b:If(And(Le(Int(0), c), Le(c, Int(255))),
					function(b) A.ret(b, { OneByte(c) }) end,
					A.bail)
			end},
		}, A.bail)
	end,
})
-- string.sub(s, i) & string.sub(s, i, j), i & j fitting an i31
builtin('string_sub', {
	res = '*',
	inline = { 2, 3 },
	body = function(b, A)
		local function sub(b, s, i, j)
			local n = LoadStrLen(s)
			-- negative counts from the end, then clamp to 1..n
			local i1 = Select(Lt(i, Int(0)), Add(Add(n, i), Int(1)), i)
			local j1 = Select(Lt(j, Int(0)), Add(Add(n, j), Int(1)), j)
			-- an int struct reads as -2^31 & bails
			b:If(And(Lt(Int(-0x80000000), i), Lt(Int(-0x80000000), j)),
				function(b) A.ret(b, { b:StrSub(s, Select(Lt(i1, Int(1)), Int(1), i1), Select(Lt(n, j1), n, j1)) }) end,
				A.bail)
		end
		if A.argc == 2 then
			b:Typeck({A.arg(0), A.arg(1)}, {
				{types.str, types.int, function(b, s, i) sub(b, s, LoadInt31(i), Int(-1)) end},
			}, A.bail)
			return
		end
		b:Typeck({A.arg(0), A.arg(1), A.arg(2)}, {
			{types.str, types.int, types.int, function(b, s, i, j) sub(b, s, LoadInt31(i), LoadInt31(j)) end},
		}, A.bail)
	end,
})
-- s, p & init of _smatch & _sfind, init nil or an int fitting an i31: fn(b, s, p, si) with si from 0 like
-- the prelude's posrelat, or just nil when init is past the end
local function findargs(b, A, fn)
	b:Typeck({A.arg(0), A.arg(1)}, {
		{types.str, types.str, function(b, s, p)
			local init = A.arg(2)
			b:If(IsNull(init), function(b) fn(b, s, p, Int(0)) end, function(b)
				b:Typeck({init}, {
					{types.int, function(b, i)
						local n = LoadStrLen(s)
						local x = LoadInt31(i)
						-- negative counts from the end, below 1 is 1. An int struct reads as -2^31 & bails
						local x1 = Select(Lt(x, Int(0)), Add(Add(n, x), Int(1)), x)
						local x2 = Select(Lt(x1, Int(1)), Int(1), x1)
						b:If(Lt(Int(-0x80000000), x), function(b)
							b:If(Lt(n, Sub(x2, Int(1))),
								function(b) A.ret(b, {}) end,
								function(b) fn(b, s, p, Sub(x2, Int(1))) end)
						end, A.bail)
					end},
				}, A.bail)
			end)
		end},
	}, A.bail)
end
-- The first n (1 or 2) captures of the last match, which has lv of them (1 or more), to fn(b, caps).
-- Bails when any of its captures is unfinished
local function matchcaps(b, A, lv, n, fn)
	b:If(b:MatchUnf(), A.bail, function(b)
		if n == 1 then
			return fn(b, { b:MatchCap(Int(0)) })
		end
		b:If(Eq(lv, Int(1)), function(b) fn(b, { b:MatchCap(Int(0)) }) end, function(b)
			fn(b, { b:MatchCap(Int(0)), b:MatchCap(Int(1)) })
		end)
	end)
end
-- The common cases of _luwa.smatch & _luwa.sfind (stdstr.lua), the same results. The rest bails to them
builtin('_smatch', {
	inline = { 3 },
	rets = { 3 },
	body = function(b, A)
		findargs(b, A, function(b, s, p, si)
			local r = b:StrFind(s, p, si, Int(-1))
			b:If(Lt(Int(0), r), function(b)
				local lv = b:MatchLevel()
				b:If(Eq(lv, Int(0)), function(b)
					A.ret(b, { b:StrSub(s, r, Sub(b:MatchEnd(), Int(1))) })
				end, function(b)
					matchcaps(b, A, lv, 2, function(b, c)
						b:If(Eq(lv, Int(1)), function(b) A.ret(b, { c[1] }) end, function(b)
							A.ret(b, { c[1], c[2], b:IntObjFromInt(lv) })
						end)
					end)
				end)
			end, function(b)
				b:If(Eq(r, Int(0)), function(b) A.ret(b, {}) end, A.bail)
			end)
		end)
	end,
})
builtin('_sfind', {
	inline = { 4 },
	rets = { 4 },
	body = function(b, A)
		findargs(b, A, function(b, s, p, si)
			local r = b:StrFind(s, p, si, Select(Truthy(A.arg(3)), Int(1), Int(0)))
			b:If(Lt(Int(0), r), function(b)
				local lv = b:MatchLevel()
				b:If(Eq(lv, Int(0)), function(b)
					A.ret(b, { b:IntObjFromInt(r), b:IntObjFromInt(Sub(b:MatchEnd(), Int(1))) })
				end, function(b)
					matchcaps(b, A, lv, 1, function(b, c)
						A.ret(b, { b:IntObjFromInt(r), b:IntObjFromInt(Sub(b:MatchEnd(), Int(1))), c[1], b:IntObjFromInt(lv) })
					end)
				end)
			end, function(b)
				b:If(Eq(r, Int(0)), function(b) A.ret(b, {}) end, A.bail)
			end)
		end)
	end,
})
-- _luwa.gsub(s, p, repl, maxn) with repl a string or table, maxn nil or fitting an i31, when it gives a string
builtin('_gsub', {
	inline = { 4 },
	rets = { 2 },
	body = function(b, A)
		local function body(b, s, p, repl)
			local function gsub(b, m)
				local r = b:StrGsub(s, p, repl, m)
				b:Typeck({r}, {
					{types.str, function(b, rs) A.ret(b, { rs, b:IntObjFromInt(b:GsubCount()) }) end},
				}, A.bail)
			end
			local maxn = A.arg(3)
			b:If(IsNull(maxn), function(b) gsub(b, Add(LoadStrLen(s), Int(1))) end, function(b)
				b:Typeck({maxn}, {
					{types.int, function(b, mx)
						-- an int struct reads as -2^31 & bails
						local m = LoadInt31(mx)
						b:If(Le(Int(0), m), function(b) gsub(b, m) end, A.bail)
					end},
				}, A.bail)
			end)
		end
		b:Typeck({A.arg(0), A.arg(1), A.arg(2)}, {
			{types.str, types.str, types.str, body},
			{types.str, types.str, types.tbl, body},
		}, A.bail)
	end,
})
-- _luwa.gsput(buf, used, s, from, to, v) with v a string, or without v, when the result isn't too big.
-- buf, s & v are strings, the ints fit an i31
builtin('_gsput', {
	inline = { 5, 6 },
	rets = { 1, 2 },
	body = function(b, A)
		b:Typeck({A.arg(0), A.arg(1), A.arg(2), A.arg(3), A.arg(4)}, {
			{types.str, types.int, types.str, types.int, types.int, function(b, buf, used, s, from, to)
				-- an int struct reads as -2^31 & bails
				local u, f0 = LoadInt31(used), Sub(LoadInt31(from), Int(1))
				local len = Sub(Sub(LoadInt31(to), Int(1)), f0)
				local function got(b, r, more)
					b:Typeck({r}, {
						{types.str, function(b, rs)
							A.ret(b, more and { rs, b:IntObjFromInt(b:GsUsed()) } or { rs })
						end},
					}, A.bail)
				end
				b:If(And(Le(Int(0), u), And(Le(Int(0), f0), Le(Int(0), len))), function(b)
					if A.argc == 5 then
						got(b, b:GsDone(buf, u, s, f0, len))
					else
						b:Typeck({A.arg(5)}, {
							{types.str, function(b, v) got(b, b:GsPut(buf, u, s, f0, len, v), true) end},
						}, A.bail)
					end
				end, A.bail)
			end},
		}, A.bail)
	end,
})
-- _luwa.match(s, p, si, pi, anchor, lastmatch) with ints fitting an i31, no error & no unfinished capture
builtin('_match', {
	inline = { 6 },
	rets = { 4 },
	body = function(b, A)
		b:Typeck({A.arg(0), A.arg(1), A.arg(2), A.arg(3), A.arg(4), A.arg(5)}, {
			{types.str, types.str, types.int, types.int, types.int, types.int, function(b, s, p, si, pi, anchor, last)
				-- an int struct reads as -2^31 & bails
				local si0, pi0 = Sub(LoadInt31(si), Int(1)), Sub(LoadInt31(pi), Int(1))
				local a = LoadInt31(anchor)
				b:If(And(And(Le(Int(0), si0), Le(si0, LoadStrLen(s))), And(Le(Int(0), pi0), Le(Int(0), a))), function(b)
					local r = b:StrMatch(s, p, si0, pi0, a, Sub(LoadInt31(last), Int(1)))
					b:If(Lt(Int(0), r), function(b)
						local lv = b:MatchLevel()
						local res = { b:IntObjFromInt(r), b:IntObjFromInt(b:MatchEnd()), b:IntObjFromInt(lv) }
						b:If(Eq(lv, Int(0)), function(b)
							res[4] = b:StrSub(s, r, Sub(b:MatchEnd(), Int(1)))
							A.ret(b, res)
						end, function(b)
							matchcaps(b, A, lv, 1, function(b, c)
								A.ret(b, { res[1], res[2], res[3], c[1] })
							end)
						end)
					end, function(b)
						b:If(Eq(r, Int(0)), function(b) A.ret(b, { b:IntObjFromInt(r) }) end, A.bail)
					end)
				end, A.bail)
			end},
		}, A.bail)
	end,
})
-- _luwa.gmstep(s, p, pos, last) with pos & last fitting an i31
builtin('_gmstep', {
	inline = { 4 },
	rets = { 4 },
	body = function(b, A)
		b:Typeck({A.arg(0), A.arg(1), A.arg(2), A.arg(3)}, {
			{types.str, types.str, types.int, types.int, function(b, s, p, pos, last)
				-- an int struct reads as -2^31 & bails
				local si = Sub(LoadInt31(pos), Int(1))
				b:If(Lt(LoadStrLen(s), si), function(b) A.ret(b, {}) end, function(b)
					b:If(Le(Int(0), si), function(b)
						local r = b:StrMatch(s, p, si, Int(0), Int(0), Sub(LoadInt31(last), Int(1)))
						b:If(Lt(Int(0), r), function(b)
							local lv = b:MatchLevel()
							local e = b:IntObjFromInt(b:MatchEnd())
							b:If(Eq(lv, Int(0)), function(b)
								A.ret(b, { e, b:StrSub(s, r, Sub(b:MatchEnd(), Int(1))) })
							end, function(b)
								matchcaps(b, A, lv, 2, function(b, c)
									b:If(Eq(lv, Int(1)), function(b) A.ret(b, { e, c[1] }) end, function(b)
										A.ret(b, { e, c[1], c[2], b:IntObjFromInt(lv) })
									end)
								end)
							end)
						end, function(b)
							b:If(Eq(r, Int(0)), function(b) A.ret(b, {}) end, A.bail)
						end)
					end, A.bail)
				end)
			end},
		}, A.bail)
	end,
})
builtin('debug_getmetatable', {
	res = '*',
	inline = { 1 },
	body = function(b, A)
		A.ret(b, { b:GetMeta(A.arg(0)) })
	end,
})
-- _luwa.capture(i, si, e) with ints fitting an i31
builtin('_capture', {
	res = '*',
	inline = { 3 },
	body = function(b, A)
		b:Typeck({A.arg(0), A.arg(1), A.arg(2)}, {
			{types.int, types.int, types.int, function(b, i, si, e)
				-- an int struct reads as -2^31 & bails
				local i0, s0, e0 = LoadInt31(i), LoadInt31(si), LoadInt31(e)
				b:If(And(And(Lt(Int(-0x80000000), i0), Lt(Int(-0x80000000), s0)), Lt(Int(-0x80000000), e0)),
					function(b) A.ret(b, { b:Capture(i0, s0, e0) }) end,
					A.bail)
			end},
		}, A.bail)
	end,
})
-- next(t) & next(t, k) of a table t & a k in it
builtin('next', {
	inline = { 1, 2 },
	body = function(b, A)
		b:Typeck({A.arg(0)}, {
			{types.tbl, function(b, t)
				local k = b:TblNext(t, A.arg(1))
				local v = b:NextVal()
				b:If(IsNull(k), function(b)
					b:If(IsNull(v), function(b) A.ret(b, {}) end, A.bail)
				end, function(b)
					A.ret(b, { k, v })
				end)
			end},
		}, A.bail)
	end,
})
-- table.unpack(t): t[1..#t], # being the raw length. Only for a table without a metatable
builtin('table_unpack', {
	inline = { 1 },
	body = function(b, A)
		b:Typeck({A.arg(0)}, {
			{types.tbl, function(b, t)
				b:If(Truthy(Meta(t)), A.bail, function(b)
					local n = b:LoadTblLen(t)
					local res = {}
					for r = 1, A.retc do
						res[r] = Select(Le(Int(r), n), TblGetI(t, Int64(r)), Nil())
					end
					A.ret(b, res)
				end)
			end},
		}, A.bail)
	end,
})
-- _luwa.tostr(v) of a string or number
builtin('_tostr', {
	res = '*',
	inline = { 1 },
	body = function(b, A)
		b:Typeck({A.arg(0)}, {
			{types.str, function(b, s) A.ret(b, { s }) end},
			{types.int, function(b, n) A.ret(b, { b:ToString(n) }) end},
			{types.float, function(b, n) A.ret(b, { b:ToString(n) }) end},
		}, A.bail)
	end,
})
-- _luwa.tonum(v) of a string or number
builtin('_tonum', {
	res = '*',
	inline = { 1 },
	body = function(b, A)
		b:Typeck({A.arg(0)}, {
			{types.str, function(b, s) A.ret(b, { b:StrNum(s) }) end},
			{types.int, function(b, n) A.ret(b, { n }) end},
			{types.float, function(b, n) A.ret(b, { n }) end},
		}, A.bail)
	end,
})
-- _luwa.strmap(s, op)
builtin('_strmap', {
	res = '*',
	inline = { 2 },
	body = function(b, A)
		b:Typeck({A.arg(0), A.arg(1)}, {
			{types.str, types.int, function(b, s, op) A.ret(b, { b:StrMap(s, LoadInt31(op)) }) end},
		}, A.bail)
	end,
})
-- _luwa.strrep(s, n, sep) with sep nil or a string & n fitting an i31
builtin('_strrep', {
	res = '*',
	inline = { 3 },
	body = function(b, A)
		b:Typeck({A.arg(0), A.arg(1)}, {
			{types.str, types.int, function(b, s, n)
				-- an int struct reads as -2^31 & bails
				local x = LoadInt31(n)
				b:If(Lt(Int(-0x80000000), x), function(b)
					local function rep(b, sep) A.ret(b, { b:StrRep(s, x, sep) }) end
					b:If(IsNull(A.arg(2)), function(b) rep(b, Nil()) end, function(b)
						b:Typeck({A.arg(2)}, { {types.str, rep} }, A.bail)
					end)
				end, A.bail)
			end},
		}, A.bail)
	end,
})
-- _luwa.concat(t, sep) with sep nil or a string, when it gives a string
builtin('_concat', {
	inline = { 4 },
	rets = { 1, 2 },
	body = function(b, A)
		b:Typeck({A.arg(0)}, {
			{types.tbl, function(b, t)
				local function concat(b, sep)
					local r = b:TblConcat(t, sep)
					b:If(IsNull(r), A.bail, function(b) A.ret(b, { r }) end)
				end
				b:If(Or(Truthy(Meta(t)), Eq(And(IsNull(A.arg(2)), IsNull(A.arg(3))), Int(0))), A.bail, function(b)
					b:If(IsNull(A.arg(1)), function(b) concat(b, Nil()) end, function(b)
						b:Typeck({A.arg(1)}, { {types.str, concat} }, A.bail)
					end)
				end)
			end},
		}, A.bail)
	end,
})
-- _luwa.tremove(t, pos) with pos nil or fitting an i31, when it gives true
builtin('_tremove', {
	inline = { 2 },
	rets = { 2 },
	body = function(b, A)
		b:Typeck({A.arg(0)}, {
			{types.tbl, function(b, t)
				local function remove(b, pos)
					b:If(b:TblRemove(t, pos), function(b) A.ret(b, { True(), b:Removed() }) end, A.bail)
				end
				b:If(Truthy(Meta(t)), A.bail, function(b)
					b:If(IsNull(A.arg(1)), function(b) remove(b, Int(0)) end, function(b)
						b:Typeck({A.arg(1)}, {
							{types.int, function(b, i)
								-- an int struct reads as -2^31 & bails
								local pos = LoadInt31(i)
								b:If(Lt(Int(0), pos), function(b) remove(b, pos) end, A.bail)
							end},
						}, A.bail)
					end)
				end)
			end},
		}, A.bail)
	end,
})
-- table.insert(t, v) on a table whose metatable, if any, has no __len & no __newindex: t[#t + 1] = v,
-- & table.insert(t, pos, v) on a table without a metatable, pos fitting an i31
builtin('table_insert', {
	inline = { 2, 3 },
	body = function(b, A)
		if A.argc == 3 then
			b:Typeck({A.arg(0), A.arg(1)}, {
				{types.tbl, types.int, function(b, t, i)
					b:If(Truthy(Meta(t)), A.bail, function(b)
						b:If(b:TblInsert(t, LoadInt31(i), A.arg(2)), function(b) A.ret(b, {}) end, A.bail)
					end)
				end},
			}, A.bail)
			return
		end
		b:Typeck({A.arg(0)}, {
			{types.tbl, function(b, t)
				local function append(b)
					b:TblSet(t, b:IntObjFromInt(Add(b:LoadTblLen(t), Int(1))), A.arg(1))
					A.ret(b, {})
				end
				b:If(Truthy(Meta(t)), function(b)
					b:If(Truthy(b:MetaGet(t, Str('__len'))), A.bail, function(b)
						b:If(Truthy(b:MetaGet(t, Str('__newindex'))), A.bail, append)
					end)
				end, append)
			end},
		}, A.bail)
	end,
})
-- select('#', ...) & select(i, ...) for i from 1
builtin('select', {
	varg = true,
	body = function(b, A)
		local n = A.arg(0)
		local nv = A.nvarg
		b:Typeck({n}, {
			{types.str, function(b, s)
				b:If(IsHash(s), function(b) A.ret(b, { b:IntObjFromInt(nv) }) end, A.bail)
			end},
			{types.int, function(b, i)
				-- how many results isn't known
				if A.exact then
					A.bail(b)
					return
				end
				local x = LoadInt31(i)
				b:If(Le(Int(1), x), function(b)
					local i0 = Sub(x, Int(1))
					local res = {}
					for r = 1, A.retc do
						local at = Add(i0, Int(r - 1))
						res[r] = Select(Lt(at, nv), A.varg(at), Nil())
					end
					A.ret(b, res)
				end, A.bail)
			end},
		}, A.bail)
	end,
})

-- The builtins with an op: args read once at the start, the 1 result pushed, a bad arg goes to ArgErr.
-- The JIT reads params by an index in the bytecode, so the op has a 4 byte arg of 0, where its params start
for _, bi in ipairs(builtins) do
	if bi.op then
		op(bi.op, function(b)
			local args = {}
			for i = 1, bi.params or 0 do
				args[i] = b:LoadParam(i == 1 and Arg(0) or Add(Arg(0), Int(i - 1)))
			end
			local A = {
				argc = bi.params,
				retc = 1,
				arg = function(i) return args[i + 1] or Nil() end,
				ret = function(b, res) b:Push(res[1] or Nil()) end,
				bail = function(b) b:ArgErr(table.unpack(args)) end,
				num = Box,
			}
			if not bi.vparam then
				bi.body(b, A)
				return
			end
			-- no arg at all is an error, unlike nil
			A.arg = function() return VargGet(Int(0)) end
			b:If(Eq(b:VargCount(), Int(0)), function(b) b:ArgErr() end, function(b) bi.body(b, A) end)
		end)
	end
end

-- The microcode of builtin bi inlined at a call of argc args keeping retc results, or with varg at a CallVarg.
-- With exact it has to give exactly retc results, else it bails (for a tail call, which returns them all).
-- With rep ('i64' or 'f64') it keeps 1 result, unboxed with SetOutN, & bails when that's another type.
-- With pad it sets only the first pad results, the inlining piece sets the rest nil.
-- Gives the block, its error if any, & the most results it gave at any A.ret
local function inline(bi, argc, retc, varg, exact, rep, pad)
	local most = 0
	local blk, err = mkblock(function(b)
		local A = {
			argc = not varg and argc or nil,
			retc = retc,
			exact = exact,
			arg = function(i) return i < argc and In(i + 1) or Nil() end,
			ret = function(b, res)
				for r in pairs(res) do
					most = math.max(most, r)
				end
				for r = 1, math.min(retc, pad or retc) do
					b:SetOut(r, res[r] or Nil())
				end
			end,
			bail = function(b) b:Bail() end,
			num = Box,
		}
		if rep then
			A.num = function(b, x)
				return out(x) == 'i32' and Extend(x) or x
			end
			A.ret = function(b, res)
				local v = res[1] or Nil()
				local t = out(v)
				-- the object type of rep
				local ot = rep == 'i64' and 'int' or 'float'
				local function set(b, x)
					b:SetOutN(rep == 'i64' and LoadInt(x) or LoadFlt(x))
				end
				if t == rep then
					b:SetOutN(v)
				elseif t == ot then
					set(b, v)
				elseif t == 'i64' or t == 'f64' or t == 'int' or t == 'float' then
					b:Bail()
				else
					b:Typeck({v}, { {types[ot], set} }, function(b) b:Bail() end)
				end
			end
		end
		if varg then
			A.nvarg = b:VargCount()
			A.varg = VargGet
		end
		bi.body(b, A)
	end)
	return blk, err, most
end

return {
	mops = mops,
	ops = ops,
	tops = tops,
	evalfast = evalfast,
	idxf = idxf,
	broken = broken,
	walk = walk,
	builtins = builtins,
	inline = inline,
	concatn = concatn,
	appendk = appendk,
}

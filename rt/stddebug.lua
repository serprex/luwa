local M = require 'make'
local func = M.func

local alloc = require 'alloc'
local types, R, typeof, tbl = alloc.types, alloc.R, alloc.typeof, alloc.tbl

local stack = require 'stack'
local tmppush = stack.tmppush

local frame = require 'frame'
local param, getmeta = frame.param, frame.getmeta

local debug_getmetatable = func(function(f)
	f:i32(0)
	f:call(param)
	f:call(getmeta)
	f:call(tmppush)
end)

-- debug.setmetatable(v, mt): a table's own metatable, or the one for v's type. mt must be a table or nil, else it raises
local debug_setmetatable = func(function(f)
	local ty = f:locals(i32)
	local t = f:locals(R.tbl)
	f:i32(1)
	f:call(param)
	f:call(typeof)
	f:i32(types.tbl)
	f:ne()
	f:i32(1)
	f:call(param)
	f:refisnull()
	f:eqz()
	f:band()
	f:iff(function()
		frame.raise(f)
	end)
	f:i32(0)
	f:call(param)
	f:call(typeof)
	f:tee(ty)
	f:i32(types.tbl)
	f:eq()
	f:iff(function()
		f:i32(0)
		f:call(param)
		f:refcast(R.tbl)
		f:tee(t)
		f:i32(1)
		f:call(param)
		f:refcast(R.tbl)
		f:structset(tbl, 'meta')
		require('_table').newepoch(f, t)
		f:i32(0)
		f:call(param)
		f:refcast(R.tbl)
		f:call(require('gc').gcreg)
		f:ret()
	end)
	f:load(ty)
	f:i32(types.udata)
	f:eq()
	f:iff(function()
		f:i32(0)
		f:call(param)
		f:refcast(alloc.R.udata)
		f:i32(1)
		f:call(param)
		f:refcast(R.tbl)
		f:structset(alloc.udata, 'meta')
		f:i32(0)
		f:call(param)
		f:refcast(alloc.R.udata)
		f:call(require('gc').gcreg)
		f:ret()
	end)
	-- other types share one metatable per type, numbers & booleans each count as one type
	local function settype(test, g)
		test()
		f:iff(function()
			f:i32(1)
			f:call(param)
			f:refcast(R.tbl)
			f:storeg(g)
			f:ret()
		end)
	end
	local function is(t)
		return function()
			f:load(ty)
			f:i32(t)
			f:eq()
		end
	end
	settype(is(types.str), ostrmt)
	settype(function()
		f:load(ty)
		f:i32(types.float)
		f:leu()
	end, onummt)
	settype(function()
		f:i32(0)
		f:call(param)
		f:refisnull()
	end, onilmt)
	settype(is(types.single), oboolmt)
	settype(is(types.functy), ofnmt)
	settype(is(types.coro), ocoromt)
	f:unreachable()
end)

return {
	debug_getmetatable = debug_getmetatable,
	debug_setmetatable = debug_setmetatable,
}

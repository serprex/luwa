local M = require 'make'
local func = M.func

local alloc = require 'alloc'
local newf64 = alloc.newf64

local stack = require 'stack'
local tmppush = stack.tmppush

local rt = require 'rt'

local util = require 'util'
local tonum, numf64 = util.tonum, util.numf64

local frame = require 'frame'
local param, vargc, varg = frame.param, frame.vargc, frame.varg

local types, typeof = alloc.types, alloc.typeof
local cmpifs = require('obj').cmpifs
local inti64 = util.inti64

-- Param i, raising unless it's a number, see frame.raise
local function numparam(f, i)
	local a = f:locals(V)
	f:i32(i)
	f:call(param)
	f:call(tonum)
	f:tee(a)
	f:refisnull()
	f:iff(function()
		frame.raise(f)
	end)
	f:load(a)
end

local function genmathmath(fn)
	return func(function(f)
		numparam(f, 0)
		f:call(numf64)
		f:call(fn)
		f:call(newf64)
		f:call(tmppush)
	end)
end

local math_sin = genmathmath(rt.sin)
local math_cos = genmathmath(rt.cos)
local math_tan = genmathmath(rt.tan)
local math_asin = genmathmath(rt.asin)
local math_acos = genmathmath(rt.acos)
local math_exp = genmathmath(rt.exp)

-- log(x, base): base is optional
local math_log = func(function(f)
	f:i32(1)
	f:call(param)
	f:refisnull()
	f:iff(f64, function()
		numparam(f, 0)
		f:call(numf64)
		f:call(rt.log)
	end, function()
		numparam(f, 0)
		f:call(numf64)
		f:call(rt.log)
		numparam(f, 1)
		f:call(numf64)
		f:call(rt.log)
		f:div()
	end)
	f:call(newf64)
	f:call(tmppush)
end)

-- atan(y, x): x is optional
local math_atan = func(function(f)
	f:i32(1)
	f:call(param)
	f:refisnull()
	f:iff(f64, function()
		numparam(f, 0)
		f:call(numf64)
		f:call(rt.atan)
	end, function()
		numparam(f, 0)
		f:call(numf64)
		numparam(f, 1)
		f:call(numf64)
		f:call(rt.atan2)
	end)
	f:call(newf64)
	f:call(tmppush)
end)

-- a < b for numbers a & b. An int & a float compare exactly
local numlt = func(V, V, i32, function(f, a, b)
	local ta, tb = f:locals(i32, 2)
	f:load(a)
	f:call(typeof)
	f:tee(ta)
	f:load(b)
	f:call(typeof)
	f:tee(tb)
	f:eq()
	f:iff(i32, function()
		f:load(ta)
		f:i32(types.int)
		f:eq()
		f:iff(i32, function()
			f:load(a)
			f:call(inti64)
			f:load(b)
			f:call(inti64)
			f:lts()
		end, function()
			f:load(a)
			f:call(numf64)
			f:load(b)
			f:call(numf64)
			f:lt()
		end)
	end, function()
		f:load(ta)
		f:i32(types.int)
		f:eq()
		f:iff(i32, function()
			f:load(a)
			f:call(inti64)
			f:load(b)
			f:call(numf64)
			f:call(cmpifs.lt)
		end, function()
			f:load(b)
			f:call(inti64)
			f:load(a)
			f:call(numf64)
			f:call(cmpifs.gt)
		end)
	end)
end)

-- math.max(...) & math.min(...) of numbers: the first arg no later one is above (max) or below (min).
-- No args or a non number goes to argerror, which runs the prelude's version
local function genminmax(ismax)
	return func(function(f)
		local n, i = f:locals(i32, 2)
		local x, v = f:locals(V, 2)
		local function numck(r)
			f:load(r)
			f:call(typeof)
			f:i32(types.float)
			f:gtu()
			f:iff(function()
				frame.raise(f)
			end)
		end
		f:call(vargc)
		f:tee(n)
		f:eqz()
		f:iff(function()
			frame.raise(f)
		end)
		f:i32(0)
		f:call(varg)
		f:store(x)
		numck(x)
		f:i32(1)
		f:store(i)
		f:block(function(done)
			f:loop(function(loop)
				f:load(i)
				f:load(n)
				f:geu()
				f:brif(done)
				f:load(i)
				f:call(varg)
				f:store(v)
				numck(v)
				if ismax then
					f:load(x)
					f:load(v)
				else
					f:load(v)
					f:load(x)
				end
				f:call(numlt)
				f:iff(function()
					f:load(v)
					f:store(x)
				end)
				f:load(i)
				f:i32(1)
				f:add()
				f:store(i)
				f:br(loop)
			end)
		end)
		f:load(x)
		f:call(tmppush)
	end)
end

return {
	math_asin = math_asin,
	math_acos = math_acos,
	math_atan = math_atan,
	math_exp = math_exp,
	math_sin = math_sin,
	math_cos = math_cos,
	math_tan = math_tan,
	math_log = math_log,
	math_max = genminmax(true),
	math_min = genminmax(false),
}

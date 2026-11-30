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
local param = frame.param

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

return {
	math_asin = math_asin,
	math_acos = math_acos,
	math_atan = math_atan,
	math_exp = math_exp,
	math_sin = math_sin,
	math_cos = math_cos,
	math_tan = math_tan,
	math_log = math_log,
}

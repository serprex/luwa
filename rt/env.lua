local M = require 'make'
local func = M.func

local alloc = require 'alloc'
local R, coro, newtbl, newcoro = alloc.R, alloc.coro, alloc.newtbl, alloc.newcoro

local stack = require 'stack'
local tmppush = stack.tmppush

local _table = require '_table'
local tblset = _table.tblset

local vm = require 'vm'
local rt = require 'rt'

-- Make the main coro & the static objects
local genesis = func(function(f)
	f:call(newcoro)
	f:storeg(oluastack)
	f:i32(64)
	f:call(alloc.newstack)
	f:storeg(gstack)
	f:loadg(oluastack)
	f:loadg(gstack)
	f:structset(coro, 'stack')
	-- the main coro is always running or normal
	f:loadg(oluastack)
	f:i32(alloc.corostate.live)
	f:structset(coro, 'state')
	f:call(rt.initstatics)
	-- the runtime's strings start the intern table, see _lex's gintern
	local gintern = require('_lex').intern
	f:call(newtbl)
	f:storeg(gintern)
	local i = f:locals(i32)
	local v = f:locals(V)
	f:loop(function(loop)
		f:loadg(rt.ostatics)
		f:load(i)
		f:arrayget(alloc.vals)
		f:tee(v)
		f:reftest(R.str)
		f:iff(function()
			f:loadg(gintern)
			f:load(v)
			f:load(v)
			f:call(tblset)
		end)
		f:load(i)
		f:i32(1)
		f:add()
		f:tee(i)
		f:i32(rt.nstatics)
		f:ltu()
		f:brif(loop)
	end)
	-- string.sub's one byte strings: the first 256 statics
	f:loadg(rt.ostatics)
	f:storeg(require('_string').onebyte)
	f:call(require('stdstr').initclasses)
end)

-- Sets up the prelude to run, returns _ENV. eval then runs the prelude
local initPrelude = func(R.tbl, function(f)
	local env, luwa, mod = f:locals(R.tbl, 3)
	-- t[k] = v for each pair k, v of globals
	local function addfun(t, ...)
		for i=1,select('#', ...),2 do
			local k, v = select(i, ...)
			f:load(t)
			f:loadg(k)
			f:loadg(v)
			f:call(tblset)
		end
	end

	local function addmod(name, ...)
		f:call(newtbl)
		f:store(mod)
		addfun(mod, ...)
		f:load(env)
		f:loadg(name)
		f:load(mod)
		f:call(tblset)
	end

	f:call(newtbl)
	f:store(env)
	-- _ENV is the prelude's upvalue 1, in a box like any captured local
	f:loadg(GF.prelude0)
	f:load(env)
	f:call(alloc.newbox)
	f:arraynewfixed(alloc.vals, 1)
	f:structset(alloc.functy, 'frees')

	-- _luwa is the prelude's ...
	f:call(newtbl)
	f:tee(luwa)
	f:call(tmppush)
	f:loadg(GF.prelude0)
	f:call(vm.init)

	addfun(env,
		GS.error, GF.error,
		GS.next, GF.next,
		GS.pcall, GF.pcall,
		GS.xpcall, GF.xpcall,
		GS.rawget, GF.rawget,
		GS.rawset, GF.rawset,
		GS.rawequal, GF.rawequal,
		GS.rawlen, GF.rawlen,
		GS.select, GF.select,
		GS.type, GF.type,
		GS.assert, GF.assert,
		GS.setmetatable, GF.setmetatable,
		GS._VERSION, GS[rt.Version])
	addfun(luwa,
		GS.lexgen, GF._lex,
		GS.tonum, GF._tonum,
		GS.fmod, GF._fmod,
		GS.compile, GF._compile,
		GS.fn_new, GF._fn_new,
		GS.fn_set_localc, GF._fn_set_localc,
		GS.fn_set_paramc, GF._fn_set_paramc,
		GS.fn_set_isdotdotdot, GF._fn_set_isdotdotdot,
		GS.fn_set_bc, GF._fn_set_bc,
		GS.fn_set_frees, GF._fn_set_frees,
		GS.fn_set_consts, GF._fn_set_consts,
		GS.fn_set_info, GF._fn_set_info,
		GS.fn_info, GF._fn_info,
		GS.frame, GF._frame,
		GS.seterrfns, GF._seterrfns,
		GS.vec_new, GF._vec_new,
		GS.random, GF._random,
		GS.objid, GF._objid,
		GS.upvalid, GF._upvalid,
		GS.upval, GF._upval,
		GS.fdepth, GF._fdepth,
		GS.slot, GF._slot,
		GS.reinterp, GF._reinterp,
		GS.host, GF._host,
		GS.strmap, GF._strmap,
		GS.strrep, GF._strrep,
		GS.concat, GF._concat,
		GS.match, GF._match,
		GS.capture, GF._capture,
		GS.captures, GF._captures,
		GS.fltdigits, GF._fltdigits,
		GS.fmtint, GF._fmtint,
		GS.findplain, GF._findplain,
		GS.tbclist, GF._tbclist,
		GS.gsub, GF._gsub,
		GS.find, GF._find,
		GS.corodetach, GF._corodetach,
		GS.coroexit, GF._coroexit,
		GS.cororeset, GF._cororeset,
		GS.clua, GF._clua,
		GS.fn_get, GF._fn_get,
		GS.gcsync, GF._gcsync,
		GS.gc, GF._gc,
		GS.gcfn, GF._gcfn,
		GS.gccount, GF._gccount,
		GS.tblnew, GF._tblnew,
		GS.udnew, GF._udnew,
		GS.hook, GF._hook,
		GS.smatch, GF._smatch,
		GS.sfind, GF._sfind,
		GS.gmstep, GF._gmstep,
		GS.gsput, GF._gsput,
		GS.tostr, GF._tostr,
		GS.sort, GF._sort,
		GS.tremove, GF._tremove,
		GS.dump, GF._dump)

	addmod(GS.coroutine,
		GS.create, GF.coro_create,
		GS.resume, GF.coro_resume,
		GS.yield, GF.coro_yield,
		GS.running, GF.coro_running,
		GS.status, GF.coro_status)
	addmod(GS.debug,
		GS.getmetatable, GF.debug_getmetatable,
		GS.setmetatable, GF.debug_setmetatable)
	addmod(GS.io)
	addmod(GS.math,
		GS.type, GF.math_type,
		GS.abs, GF.math_abs,
		GS.ceil, GF.math_ceil,
		GS.floor, GF.math_floor,
		GS.sqrt, GF.math_sqrt,
		GS.sin, GF.math_sin,
		GS.cos, GF.math_cos,
		GS.tan, GF.math_tan,
		GS.asin, GF.math_asin,
		GS.acos, GF.math_acos,
		GS.exp, GF.math_exp,
		GS.log, GF.math_log,
		GS.atan, GF.math_atan,
		GS.max, GF.math_max,
		GS.min, GF.math_min)
	addmod(GS.os)
	addmod(GS.package)
	addmod(GS.string,
		GS.byte, GF.string_byte,
		GS.char, GF.string_char,
		GS.sub, GF.string_sub,
		GS.format, GF.string_format)
	addmod(GS.table,
		GS.unpack, GF.table_unpack,
		GS.insert, GF.table_insert)
	addmod(GS.utf8)

	f:load(env)
end)

return {
	genesis = genesis,
	initPrelude = initPrelude,
}
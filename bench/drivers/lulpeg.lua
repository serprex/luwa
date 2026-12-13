-- match a Lua grammar over each file given, n times; run from bench/private/lulpeg
local lpeg = require("lulpeg")
local P, S, R, V, C, Ct = lpeg.P, lpeg.S, lpeg.R, lpeg.V, lpeg.C, lpeg.Ct
local loc = lpeg.locale()
local sp = (loc.space + P"--" * (1 - P"\n") ^ 0) ^ 0
local function K(w) return P(w) * -(loc.alnum + "_") * sp end
local function T(s) return P(s) * sp end
local kw = P"and" + "break" + "do" + "elseif" + "else" + "end" + "false" + "for" + "function" + "goto" + "if" + "in" + "local" + "nil" + "not" + "or" + "repeat" + "return" + "then" + "true" + "until" + "while"
local name = (loc.alpha + "_") * (loc.alnum + "_") ^ 0 - kw * -(loc.alnum + "_")
local Name = C(name) * sp
local num = (P"0x" * R("09", "af", "AF") ^ 1 + R"09" ^ 1 * (P"." * R"09" ^ 0) ^ -1 * (S"eE" * S"+-" ^ -1 * R"09" ^ 1) ^ -1) * sp
local str = (P'"' * (P"\\" * 1 + (1 - S'"\\\n')) ^ 0 * '"' + P"'" * (P"\\" * 1 + (1 - S"'\\\n")) ^ 0 * "'"
	+ P"[[" * (1 - P"]]") ^ 0 * "]]" + P"[=[" * (1 - P"]=]") ^ 0 * "]=]") * sp
local binop = T"+" + T"-" + T"*" + T"//" + T"/" + T"%" + T"^" + T".." + T"==" + T"~=" + T"<=" + T">=" + T"<<" + T">>" + T"<" + T">" + T"&" + T"|" + T"~" + K"and" + K"or"
local unop = T"-" + K"not" + T"#" + T"~"
local G = P{ "chunk",
	chunk = sp * Ct((V"stat" * T";" ^ -1) ^ 0 * (V"ret" * T";" ^ -1) ^ -1) * -1,
	block = (V"stat" * T";" ^ -1) ^ 0 * (V"ret" * T";" ^ -1) ^ -1,
	ret = K"return" * V"exps" ^ -1,
	stat = T";" + T"::" * Name * T"::" + K"break" + K"goto" * Name + K"do" * V"block" * K"end"
		+ K"while" * V"exp" * K"do" * V"block" * K"end" + K"repeat" * V"block" * K"until" * V"exp"
		+ K"if" * V"exp" * K"then" * V"block" * (K"elseif" * V"exp" * K"then" * V"block") ^ 0 * (K"else" * V"block") ^ -1 * K"end"
		+ K"for" * Name * T"=" * V"exp" * T"," * V"exp" * (T"," * V"exp") ^ -1 * K"do" * V"block" * K"end"
		+ K"for" * Name * (T"," * Name) ^ 0 * K"in" * V"exps" * K"do" * V"block" * K"end"
		+ K"function" * Name * (T"." * Name) ^ 0 * (T":" * Name) ^ -1 * V"body"
		+ K"local" * K"function" * Name * V"body"
		+ K"local" * Name * V"attr" * (T"," * Name * V"attr") ^ 0 * (T"=" * V"exps") ^ -1
		+ V"suffixed" * (T"," * V"suffixed") ^ 0 * T"=" * V"exps" + V"suffixed",
	attr = (T"<" * Name * T">") ^ -1,
	exps = V"exp" * (T"," * V"exp") ^ 0,
	exp = V"unary" * (binop * V"unary") ^ 0,
	unary = unop ^ 0 * V"simple",
	simple = K"nil" + K"false" + K"true" + num + str + T"..." + K"function" * V"body" + V"table" + V"suffixed",
	primary = Name + T"(" * V"exp" * T")",
	suffixed = V"primary" * (T"." * Name + T"[" * V"exp" * T"]" + T":" * Name * V"args" + V"args") ^ 0,
	args = T"(" * V"exps" ^ -1 * T")" + V"table" + str,
	table = T"{" * (V"field" * (S",;" * sp * V"field") ^ 0 * (S",;" * sp) ^ -1) ^ -1 * T"}",
	field = T"[" * V"exp" * T"]" * T"=" * V"exp" + Name * T"=" * V"exp" + V"exp",
	body = T"(" * ((Name * (T"," * Name) ^ 0 * (T"," * T"...") ^ -1) + T"...") ^ -1 * T")" * V"block" * K"end",
}
local n = tonumber(arg[1])
for i = 2, #arg do
	local f = assert(io.open(arg[i]))
	local src = f:read("a")
	f:close()
	local r
	for _ = 1, n do r = G:match(src) end
	print(arg[i], r and #r)
end

-- type check & compile each .tl file given n times, using teal/tl.lua; run from bench/private/teal
local tl = require("tl")
local n = tonumber(arg[1])
for i = 2, #arg do
	local f = assert(io.open(arg[i]))
	local src = f:read("a")
	f:close()
	local out, res
	for _ = 1, n do out, res = tl.gen(src, tl.new_env({})) end
	print(arg[i], out and #out, res and res.syntax_errors and #res.syntax_errors, res and res.type_errors and #res.type_errors)
end

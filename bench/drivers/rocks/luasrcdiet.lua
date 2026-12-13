-- minify each lua file given n times with all safe options on; run from bench/private/rocks/luasrcdiet
local diet = require("luasrcdiet")
local n = tonumber(arg[1])
for i = 2, #arg do
	local f = assert(io.open(arg[i]))
	local src = f:read("a")
	f:close()
	local out
	for _ = 1, n do out = diet.optimize(diet.MAXIMUM_OPTS, src) end
	print(arg[i], #src, #out)
end

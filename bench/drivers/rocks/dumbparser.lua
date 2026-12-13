-- tokenize, parse & write back each lua file given n times; run from bench/private/rocks/dumbparser
local parser = require("dumbParser")
local n = tonumber(arg[1])
for i = 2, #arg do
	local f = assert(io.open(arg[i]))
	local src = f:read("a")
	f:close()
	local tokens, ast, out
	for _ = 1, n do
		tokens = assert(parser.tokenize(src, arg[i]))
		ast = assert(parser.parse(tokens))
		out = assert(parser.toLua(ast))
	end
	-- the output must load as lua
	local again = assert(parser.tokenize(out))
	assert(assert(load(out, "=out")))
	print(arg[i], #tokens, #out, #again)
end

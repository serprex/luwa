-- compile each .fnl file given n times; run from bench/private/fennel
local fennel = dofile("bootstrap/fennel.lua")
local n = tonumber(arg[1])
for i = 2, #arg do
	local f = assert(io.open(arg[i]))
	local src = f:read("a")
	f:close()
	local out
	for _ = 1, n do
		local opts = {["compiler-env"] = _G, allowedGlobals = {}, useMetadata = false, filename = arg[i]}
		for k in pairs(_G) do table.insert(opts.allowedGlobals, k) end
		out = fennel.compileString(src, opts)
	end
	print(arg[i], #out)
end

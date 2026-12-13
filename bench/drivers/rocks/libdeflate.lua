-- compress & decompress each file given n times at levels 1, 5 & 9; run from bench/private/rocks/libdeflate
local LibDeflate = require("LibDeflate")
local n = tonumber(arg[1])
for i = 2, #arg do
	local f = assert(io.open(arg[i], "rb"))
	local src = f:read("a")
	f:close()
	for _, level in ipairs({1, 5, 9}) do
		local packed, back
		for _ = 1, n do
			packed = LibDeflate:CompressZlib(src, {level = level})
			back = LibDeflate:DecompressZlib(packed)
		end
		assert(back == src, "round trip failed")
		print(arg[i], level, #src, #packed, LibDeflate:Adler32(packed))
	end
end

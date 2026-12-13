-- Reads files from bench/euler/data
local dir = package.searchpath("data", package.path):match("^(.-)lib/data%.lua$")
return function(name)
	local f = assert(io.open(dir .. "data/" .. name))
	local s = f:read("a")
	f:close()
	return s
end

-- Reads a comma separated matrix from bench/euler/data
local data = require "data"
return function(name)
	local m = {}
	for line in data(name):gmatch("[^\r\n]+") do
		local r = {}
		for v in line:gmatch("%d+") do r[#r + 1] = tonumber(v) end
		m[#m + 1] = r
	end
	return m
end

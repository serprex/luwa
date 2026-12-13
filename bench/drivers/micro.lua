-- turn each lua 5.5 case in bench/private/micro/benchmark into a file in bench/private/drivers/micro/ for scripts/bench.js
-- iteration counts are picked so each case takes about 0.1s in the lua running this
-- run from bench/private: lua ../drivers/micro.lua, which scripts/setup-bench.js does
local src, dst = "micro/benchmark/", "drivers/micro/"
os.execute("mkdir -p " .. dst)

local function read(path)
	local f = io.open(path)
	if not f then return "" end
	local s = f:read("a")
	f:close()
	return s
end

for dir in io.popen("ls " .. src):lines() do
	local meta = dofile(src .. dir .. "/meta.lua")
	local setup = read(src .. dir .. "/setup.lua")
	local setup_local = read(src .. dir .. "/setup_local.lua")
	for id, case in ipairs(meta) do
		if not case.lua55 then
			local body = setup .. "\nreturn function(__n)\nlocal out\n" .. setup_local ..
				"\nfor __i = 1, __n do\n" .. read(src .. dir .. "/" .. id .. ".lua") .. "\nend\nreturn out\nend\n"
			local fn = assert(load(body))()
			local n = 1
			while true do
				local t = os.clock()
				fn(n)
				if os.clock() - t > 0.1 then break end
				n = n * 2
			end
			local f = assert(io.open(string.format("%s%s-%02d.lua", dst, dir, id), "w"))
			f:write("-- ", meta.name, ": ", case.id, "\n", "local f = (function()\n", body, "end)()\n",
				"local out = f(", n, ")\n",
				'print((type(out) == "table" or type(out) == "string" and #out > 80) and type(out) .. " " .. #out or type(out) == "function" and "function" or out)\n')
			f:close()
		end
	end
end

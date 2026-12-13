-- benchgame nbody/nbody.lua-4.lua with input 500000
local dir = arg[0]:match("^(.*)/") or "."
arg = { [0] = arg[0], "500000" }
dofile(dir .. "/../../private/benchgame/nbody/nbody.lua-4.lua")

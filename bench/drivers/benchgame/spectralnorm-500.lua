-- benchgame spectralnorm/spectralnorm.lua with input 500
local dir = arg[0]:match("^(.*)/") or "."
arg = { [0] = arg[0], "500" }
dofile(dir .. "/../../private/benchgame/spectralnorm/spectralnorm.lua")

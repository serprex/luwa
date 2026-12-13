-- benchgame mandelbrot/mandelbrot.lua-2.lua with input 1000
local dir = arg[0]:match("^(.*)/") or "."
arg = { [0] = arg[0], "1000" }
dofile(dir .. "/../../private/benchgame/mandelbrot/mandelbrot.lua-2.lua")

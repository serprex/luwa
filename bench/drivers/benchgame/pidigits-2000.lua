-- benchgame pidigits/pidigits.lua with input 2000
local dir = arg[0]:match("^(.*)/") or "."
package.path = dir .. "/lib/?.lua;" .. package.path
arg = { [0] = arg[0], "2000" }
dofile(dir .. "/../../private/benchgame/pidigits/pidigits.lua")

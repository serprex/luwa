-- benchgame binarytrees/binarytrees.lua-2.lua with input 16
local dir = arg[0]:match("^(.*)/") or "."
arg = { [0] = arg[0], "16" }
dofile(dir .. "/../../private/benchgame/binarytrees/binarytrees.lua-2.lua")

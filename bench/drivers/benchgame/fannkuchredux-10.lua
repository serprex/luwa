-- benchgame fannkuchredux/fannkuchredux.lua with input 10
local dir = arg[0]:match("^(.*)/") or "."
arg = { [0] = arg[0], "10" }
dofile(dir .. "/../../private/benchgame/fannkuchredux/fannkuchredux.lua")

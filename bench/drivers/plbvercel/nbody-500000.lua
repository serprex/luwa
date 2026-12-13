-- plbvercel nbody with input 500000, as the site runs it
local dir = arg[0]:match("^(.*)/") or "."
arg = { [0] = arg[0], "500000" }
dofile(dir .. "/../../private/plbvercel/nbody/4.lua")

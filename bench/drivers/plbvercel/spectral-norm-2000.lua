-- plbvercel spectral-norm with input 2000, as the site runs it
local dir = arg[0]:match("^(.*)/") or "."
arg = { [0] = arg[0], "2000" }
dofile(dir .. "/../../private/plbvercel/spectral-norm/1.lua")

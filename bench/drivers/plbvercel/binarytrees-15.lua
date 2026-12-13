-- plbvercel binarytrees with input 15, as the site runs it
local dir = arg[0]:match("^(.*)/") or "."
arg = { [0] = arg[0], "15" }
dofile(dir .. "/../../private/plbvercel/binarytrees/1.lua")

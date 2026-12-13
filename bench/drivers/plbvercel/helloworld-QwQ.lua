-- plbvercel helloworld with input QwQ, as the site runs it
local dir = arg[0]:match("^(.*)/") or "."
arg = { [0] = arg[0], "QwQ" }
dofile(dir .. "/../../private/plbvercel/helloworld/1.lua")

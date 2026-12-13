-- benchgame revcomp/revcomp.lua-2.lua, stdin from fasta-250000.txt
local dir = arg[0]:match("^(.*)/") or "."
io.input(dir .. "/../../private/benchgame/fasta-250000.txt")
arg = { [0] = arg[0] }
dofile(dir .. "/../../private/benchgame/revcomp/revcomp.lua-2.lua")

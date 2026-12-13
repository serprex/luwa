-- benchgame fasta/fasta.lua-2.lua with input 250000
local dir = arg[0]:match("^(.*)/") or "."
arg = { [0] = arg[0], "250000" }
dofile(dir .. "/../../private/benchgame/fasta/fasta.lua-2.lua")

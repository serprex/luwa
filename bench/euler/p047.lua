-- Project Euler 47: first of four consecutive numbers with four distinct prime factors each
local lim = 200000
local nf = {}
for i = 1, lim do nf[i] = 0 end
for i = 2, lim do
	if nf[i] == 0 then for j = i, lim, i do nf[j] = nf[j] + 1 end end
end
local run = 0
for i = 2, lim do
	if nf[i] == 4 then
		run = run + 1
		if run == 4 then print(i - 3) break end
	else
		run = 0
	end
end

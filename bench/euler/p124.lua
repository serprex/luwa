-- Project Euler 124: 10000th number sorted by radical up to 100000
local lim = 100000
local rad = {}
for i = 1, lim do rad[i] = 1 end
for p = 2, lim do
	if rad[p] == 1 then for j = p, lim, p do rad[j] = rad[j] * p end end
end
local idx = {}
for i = 1, lim do idx[i] = i end
table.sort(idx, function(a, b)
	if rad[a] ~= rad[b] then return rad[a] < rad[b] end
	return a < b
end)
print(idx[10000])

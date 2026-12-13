-- Project Euler 15: lattice paths through a 20x20 grid
local row = {}
for i = 0, 20 do row[i] = 1 end
for _ = 1, 20 do
	for i = 1, 20 do row[i] = row[i] + row[i - 1] end
end
print(row[20])

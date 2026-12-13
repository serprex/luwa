-- Project Euler 39: perimeter up to 1000 with the most right triangles
local count = {}
for p = 1, 1000 do count[p] = 0 end
for a = 1, 333 do
	for b = a, 500 do
		local c2 = a * a + b * b
		local c = math.floor(math.sqrt(c2) + 0.5)
		if a + b + c > 1000 then break end
		if c * c == c2 then count[a + b + c] = count[a + b + c] + 1 end
	end
end
local best, bestp = 0, 0
for p = 1, 1000 do if count[p] > best then best, bestp = count[p], p end end
print(bestp)

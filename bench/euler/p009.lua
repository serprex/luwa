-- Project Euler 9: product of the Pythagorean triplet with a + b + c = 1000
for a = 1, 332 do
	for b = a + 1, (1000 - a) // 2 do
		local c = 1000 - a - b
		if a * a + b * b == c * c then print(a * b * c) end
	end
end

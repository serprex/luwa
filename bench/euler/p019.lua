-- Project Euler 19: Sundays on the first of the month from 1901 to 2000
local mdays = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31}
-- 1 Jan 1900 was a Monday, day 0 is Sunday
local dow, count = 1, 0
for y = 1900, 2000 do
	for m = 1, 12 do
		if y > 1900 and dow == 0 then count = count + 1 end
		local d = mdays[m]
		if m == 2 and y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0) then d = 29 end
		dow = (dow + d) % 7
	end
end
print(count)

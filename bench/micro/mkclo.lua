-- 3e6 closures made in a for loop, each capturing the loop variable
local s = 0
for i = 1, 3e6 do
	local g = function() return i end
	s = s + g()
end
print(s)

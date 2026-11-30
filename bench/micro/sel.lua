-- select('#', ...) & select(i, ...) over 8 varargs
local function f(...)
	local s = 0
	for i = 1, select('#', ...) do s = s + select(i, ...) end
	return s
end
local t = 0
for k = 1, 1e6 do t = t + f(1, 2, 3, 4, 5, 6, 7, 8) end
print(t)

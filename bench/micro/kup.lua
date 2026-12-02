-- 2e7 calls of a function reading <const> upvalues: an int, a float & a table
local K <const> = 3
local H <const> = 0.5
local t <const> = { 7 }
local function f(x, i)
	return (x + i * K + t[1]) * H
end
local s = 0
for i = 1, 2e7 do
	s = f(s, i)
end
print(s)

-- string.char of 1 & 3 bytes
local s_char = string.char
local n = 0
for k = 1, 2e6 do
	local c = 97 + (k & 15)
	n = n + #s_char(c) + #s_char(c, 98, 99)
end
print(n)

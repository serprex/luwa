-- string.byte from a local, looked up in a set keyed by byte
local s_byte = string.byte
local set = { [97] = true, [98] = true, [99] = true, [100] = true, [101] = true }
local s = 'abcdefghij'
local n = 0
for k = 1, 2e6 do
	for i = 1, 10 do
		if set[s_byte(s, i)] then n = n + 1 end
	end
end
print(n)

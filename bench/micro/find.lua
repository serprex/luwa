-- 1e6 s:find of a plain string & of a pattern, & s:match with 2 captures
local s = 'key=value123, this is a string'
local n = 0
for i = 1, 1e6 do
	local k, v = s:match('(%w+)=(%w+)')
	n = n + s:find('is', 1, true) + s:find('i%a') + #k + #v
end
print(n)

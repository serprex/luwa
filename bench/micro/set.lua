-- 3e5 finds & matches with a [set], on a string where most bytes aren't in it or most are
local n = 0
for i = 1, 3e5 do
	n = n + ('some words & then <this> one'):find('[<>"]') + #('identifier_name42 = 1'):match('^[%a_][%w_]*')
end
print(n)

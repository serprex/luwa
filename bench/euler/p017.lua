-- Project Euler 17: letters used writing 1 to 1000 in British English words
local ones = {"one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
	"eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"}
local tens = {"", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"}
local function words(n)
	if n == 1000 then return "onethousand" end
	local s = ""
	if n >= 100 then
		s = ones[n // 100] .. "hundred"
		n = n % 100
		if n > 0 then s = s .. "and" end
	end
	if n >= 20 then
		s = s .. tens[n // 10]
		n = n % 10
	end
	if n > 0 then s = s .. ones[n] end
	return s
end
local total = 0
for i = 1, 1000 do total = total + #words(i) end
print(total)

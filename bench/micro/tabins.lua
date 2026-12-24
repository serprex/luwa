-- 2e6 table.insert at the front of a short table & table.remove from its front & end
local t = {1, 2, 3, 4, 5, 6}
local n = 0
for i = 1, 2e6 do
	table.insert(t, 1, i)
	table.insert(t, 1, i)
	n = n + table.remove(t, 3) + table.remove(t)
end
print(n, #t)

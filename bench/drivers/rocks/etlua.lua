-- compile a template once & render it 30n times; run from bench/private/rocks/etlua
local etlua = require("etlua")
local n = tonumber(arg[1])
local src = [[
<html><body><h1><%= title %></h1>
<% for i, row in ipairs(rows) do %>
<div class="<%= i % 2 == 0 and "even" or "odd" %>"><b><%= row.name %></b> <%- row.raw %>
<% for _, t in ipairs(row.tags) do %><span><%= t %></span><% end %>
<% if row.price > 50 then %><em>dear</em><% else %><i><%= ("%.2f"):format(row.price) %></i><% end %>
</div>
<% end %>
</body></html>
]]
local rows = {}
for i = 1, 400 do
	rows[i] = {name = "item <" .. i .. "> & co", raw = "<br/>", price = (i * 37) % 100 + 0.5, tags = {"x" .. i % 5, "y" .. i % 9, "z"}}
end
local tpl = assert(etlua.compile(src))
local out
for _ = 1, 30 * n do
	out = tpl({title = "Bench & co", rows = rows})
end
assert(out:find("item &lt;400&gt; &amp; co", 1, true))
local h = 0
for i = 1, #out do h = (h * 31 + out:byte(i)) % 0x7fffffff end
print(#out, h)

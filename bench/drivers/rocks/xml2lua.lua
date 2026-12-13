-- parse a generated xml document into a tree n times; run from bench/private/rocks/xml2lua
local xml2lua = require("xml2lua")
local tree = require("xmlhandler.tree")
local n = tonumber(arg[1])
local t = {'<?xml version="1.0"?>\n<catalog>'}
for i = 1, 3000 do
	t[#t + 1] = ('<book id="bk%d" lang="%s"><title>Book &amp; title %d</title><price>%d.%02d</price>'
		.. '<tags><tag>t%d</tag><tag>u%d</tag></tags><!-- note %d --><desc><![CDATA[a < b %d]]></desc></book>')
		:format(i, i % 2 == 0 and "en" or "fr", i, i % 50, i % 100, i % 13, i % 17, i, i)
end
t[#t + 1] = "</catalog>"
local src = table.concat(t, "\n")
local root
for _ = 1, n do
	local h = tree:new()
	xml2lua.parser(h):parse(src)
	root = h.root
end
local books = root.catalog.book
local sum = 0
for _, b in ipairs(books) do sum = sum + tonumber(b.price) * 100 + #b.tags.tag[2] end
assert(books[7].title == "Book & title 7" and books[7]._attr.lang == "fr")
print(#src, #books, sum, books[3000].desc)

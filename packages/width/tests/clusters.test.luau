--- Widths by grapheme cluster: each cluster takes the width `width` gives it alone, at most two columns.

const test = require("@std/test")

const width = require("@unicode-width")

const function columns(text: string): string
	const parts: { string } = {}
	for _, cluster in width.clusters(text) do
		table.insert(parts, `{cluster.index}:{cluster.width}`)
	end
	return table.concat(parts, " ")
end

test.suite("Clusters", function(suite)
	suite:case("agrees with width within a cluster", function(assert)
		assert.eq(width.clusterWidth(""), 0)
		assert.eq(width.clusterWidth("hello"), 5)
		assert.eq(width.clusterWidth("e\u{301}"), 1)
		assert.eq(width.clusterWidth("日本"), 4)
		assert.eq(width.clusterWidth("\u{1F469}\u{200D}\u{1F469}\u{200D}\u{1F467}"), 2)
		assert.eq(width.clusterWidth("\u{1F1EF}\u{1F1F5}"), 2)
		assert.eq(width.clusterWidth("\u{2764}\u{FE0F}"), 2)
		assert.eq(width.clusterWidth("a\r\nb"), 3)
	end)

	suite:case("takes at most two columns a cluster", function(assert)
		assert.eq(width.width("\u{17D8}"), 3)
		assert.eq(width.clusterWidth("\u{17D8}"), 2)
		assert.eq(width.width("\u{1100}\u{1100}\u{1161}"), 4)
		assert.eq(width.clusterWidth("\u{1100}\u{1100}\u{1161}"), 2)
	end)

	suite:case("does not join across clusters", function(assert)
		-- Alef ZWJ Lamed is one ligature in Rust's rules, but two grapheme clusters.
		assert.eq(width.width("\u{05D0}\u{200D}\u{05DC}"), 1)
		assert.eq(width.clusterWidth("\u{05D0}\u{200D}\u{05DC}"), 2)
		-- Three regional indicators: one flag and one lone indicator.
		assert.eq(width.clusterWidth("\u{1F1EF}\u{1F1F5}\u{1F1FA}"), 3)
	end)

	suite:case("ambiguous in CJK mode", function(assert)
		assert.eq(width.clusterWidth("\u{A1}"), 1)
		assert.eq(width.clusterWidthCjk("\u{A1}"), 2)
		assert.eq(width.clustersCjk("\u{A1}a")[1].width, 2)
	end)

	suite:case("gives each cluster its offset and width", function(assert)
		assert.eq(columns("a日e\u{301}\u{1F44B}\u{1F3FD}!"), "1:1 2:2 5:1 8:2 16:1")
		assert.eq(width.clusters("e\u{301}x")[1].segment, "e\u{301}")
	end)
end)

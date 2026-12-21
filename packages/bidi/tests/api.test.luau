--- The public API of unicode-bidi. Upgrading must not change it, so a failure here means a breaking change, not a test
--- to update.

const test = require("@std/test")

const bidi = require("@unicode-bidi")

-- `lute check` type-checks this file, so these fail it if an exported type disappears or changes shape.
const DIRECTION: bidi.Direction = "auto"
const VISUAL_RUN: bidi.VisualRun = { index = 1, finish = 1, level = 0 }
const PARAGRAPH: bidi.Paragraph = { index = 1, finish = 1, level = 0 }
const INFO: bidi.BidiInfo = bidi.analyze("a", DIRECTION)

const EXPORTS = {
	BidiClass = "table",
	analyze = "function",
	baseDirection = "function",
	bidiClass = "function",
	levelAt = "function",
	mirror = "function",
	visualOrder = "function",
	visualRuns = "function",
}

--- The Bidi_Class values, in the order of their numbers.
const CLASSES = {
	"L",
	"AL",
	"AN",
	"B",
	"BN",
	"CS",
	"EN",
	"ES",
	"ET",
	"FSI",
	"LRE",
	"LRI",
	"LRO",
	"NSM",
	"ON",
	"PDF",
	"PDI",
	"R",
	"RLE",
	"RLI",
	"RLO",
	"S",
	"WS",
}

--- Sorted `name: type` pairs, so that a difference shows in one line.
const function sortedPairs(types: { [string]: string }): string
	const parts: { string } = {}
	for key, kind in types do
		table.insert(parts, `{key}: {kind}`)
	end
	table.sort(parts)
	return table.concat(parts, ", ")
end

test.suite("PublicApi", function(suite)
	suite:case("exports the same names", function(assert)
		const types: { [string]: string } = {}
		for key, entry in bidi :: { [string]: unknown } do
			types[key] = typeof(entry)
		end
		assert.eq(sortedPairs(types), sortedPairs(EXPORTS))
	end)

	suite:case("is frozen", function(assert)
		assert.that(table.isfrozen(bidi))
		assert.that(table.isfrozen(bidi.BidiClass))
		assert.that(table.isfrozen(INFO))
		assert.that(table.isfrozen(INFO.paragraphs))
		assert.that(table.isfrozen(INFO.paragraphs[1]))
	end)

	suite:case("keeps every class value", function(assert)
		-- The checker cannot iterate a table type without an indexer, so read it as one.
		const byName = (bidi :: { [string]: unknown }).BidiClass :: { [string]: number }
		const actual: { string } = {}
		for name, value in byName do
			actual[value + 1] = name
		end
		assert.eq(table.concat(actual, ", "), table.concat(CLASSES, ", "))
	end)

	suite:case("returns values of the exported shapes", function(assert)
		assert.eq(INFO.text, "a")
		assert.eq(INFO.paragraphs[1].index, PARAGRAPH.index)
		assert.eq(INFO.paragraphs[1].finish, PARAGRAPH.finish)
		assert.eq(INFO.paragraphs[1].level, PARAGRAPH.level)
		const run = bidi.visualRuns(INFO, 1, 1)[1]
		assert.eq(run.index, VISUAL_RUN.index)
		assert.eq(run.finish, VISUAL_RUN.finish)
		assert.eq(run.level, VISUAL_RUN.level)
		assert.eq(bidi.visualOrder(INFO, 1, 1)[1], 1)
		assert.eq(bidi.levelAt(INFO, 1), 0)
	end)
end)

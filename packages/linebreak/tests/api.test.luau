--- The public API of unicode-linebreak. Upgrading must not change it, so a failure here means a breaking change, not a
--- test to update.

const test = require("@std/test")

const linebreak = require("@unicode-linebreak")

-- `lute check` type-checks this file, so these fail it if an exported type disappears or changes shape.
const LINE_BREAK: linebreak.LineBreak = { index = 2, isMandatory = true }
const LINE_SEGMENT: linebreak.LineSegment = { segment = "a", index = 1, isMandatory = true }

const EXPORTS = {
	LineBreakClass = "table",
	breaks = "function",
	lineBreakClass = "function",
	segments = "function",
	split = "function",
}

--- The Line_Break values, in the order of their numbers.
const CLASSES = {
	"XX",
	"AI",
	"AK",
	"AL",
	"AP",
	"AS",
	"B2",
	"BA",
	"BB",
	"BK",
	"CB",
	"CJ",
	"CL",
	"CM",
	"CP",
	"CR",
	"EB",
	"EM",
	"EX",
	"GL",
	"H2",
	"H3",
	"HH",
	"HL",
	"HY",
	"ID",
	"IN",
	"IS",
	"JL",
	"JT",
	"JV",
	"LF",
	"NL",
	"NS",
	"NU",
	"OP",
	"PO",
	"PR",
	"QU",
	"RI",
	"SA",
	"SG",
	"SP",
	"SY",
	"VF",
	"VI",
	"WJ",
	"ZW",
	"ZWJ",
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
		for key, entry in linebreak :: { [string]: unknown } do
			types[key] = typeof(entry)
		end
		assert.eq(sortedPairs(types), sortedPairs(EXPORTS))
	end)

	suite:case("is frozen", function(assert)
		assert.that(table.isfrozen(linebreak))
		assert.that(table.isfrozen(linebreak.LineBreakClass))
	end)

	suite:case("keeps every class value", function(assert)
		-- The checker cannot iterate a table type without an indexer, so read it as one.
		const byName = (linebreak :: { [string]: unknown }).LineBreakClass :: { [string]: number }
		const actual: { string } = {}
		for name, value in byName do
			actual[value + 1] = name
		end
		assert.eq(table.concat(actual, ", "), table.concat(CLASSES, ", "))
	end)

	suite:case("returns values of the exported shapes", function(assert)
		assert.eq(linebreak.breaks("a")[1].index, LINE_BREAK.index)
		assert.eq(linebreak.breaks("a")[1].isMandatory, LINE_BREAK.isMandatory)
		assert.eq(linebreak.segments("a")[1].segment, LINE_SEGMENT.segment)
		assert.eq(linebreak.segments("a")[1].isMandatory, LINE_SEGMENT.isMandatory)
	end)
end)

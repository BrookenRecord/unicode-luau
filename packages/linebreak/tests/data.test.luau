--- Checks the classes against LineBreak.txt for every code point. `properties.test.luau` checks the flags.

const test = require("@std/test")

const linebreak = require("@unicode-linebreak")
const testData = require("./test-data")
const unicodeData = require("./unicodeData")

--- The `@missing` lines give long value names.
const SHORT_NAMES: { [string]: string } = { Unknown = "XX", Ideographic = "ID", Prefix_Numeric = "PR" }

test.suite("LineBreakData", function(suite)
	suite:case("lineBreakClass", function(assert)
		const values = unicodeData.values("LineBreak.txt")
		const classes = linebreak.LineBreakClass :: { [string]: number }
		assert.eq(
			unicodeData.firstDifference(linebreak.lineBreakClass, function(codepoint)
				const value = values[codepoint]
				return classes[SHORT_NAMES[value] or value]
			end),
			nil
		)
	end)

	suite:case("every case of LineBreakTest.txt", function(assert)
		const total = string.match(unicodeData.read("auxiliary/LineBreakTest.txt"), "\n# Lines: (%d+)")
		assert.eq(#testData, tonumber(total))
	end)
end)

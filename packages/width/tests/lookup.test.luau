--- The width module keeps its own copy of the range-table lookup, so that Luau can inline it (see `src/width.luau`).
--- This test checks the copy and the ASCII table against unicode-core, for every code point.

const test = require("@std/test")

const unicodeCore = require("@unicode-core")

const widthData = require("@unicode-width/generated/width-data")
const widthModule = require("@unicode-width/width")

const MAX_CODEPOINT = 0x10FFFF

test.suite("LookupParity", function(suite)
	suite:case("kind", function(assert)
		const lookupCategory = unicodeCore.rangeTable.lookupCategory
		const ranges = widthData.rangeData
		for codepoint = 0, MAX_CODEPOINT do
			if widthModule.lookup(codepoint) ~= lookupCategory(ranges, codepoint) then
				assert.eq(string.format("U+%04X", codepoint), "agrees with unicode-core")
				return
			end
		end
	end)
end)

--- The normalization module keeps its own copy of the range-table lookup, so that Luau can inline it (see
--- `src/normalize.luau`). This test checks the copy and the ASCII table against unicode-core, for every code point.

const test = require("@std/test")

const unicodeCore = require("@unicode-core")

const normalizationData = require("@unicode-normalization/generated/normalization-data")
const normalize = require("@unicode-normalization/normalize")

const MAX_CODEPOINT = 0x10FFFF

test.suite("LookupParity", function(suite)
	suite:case("normalizationValue", function(assert)
		const lookupCategory = unicodeCore.rangeTable.lookupCategory
		const ranges = normalizationData.rangeData
		for codepoint = 0, MAX_CODEPOINT do
			if normalize.lookup(codepoint) ~= lookupCategory(ranges, codepoint) then
				assert.eq(string.format("U+%04X", codepoint), "agrees with unicode-core")
				return
			end
		end
	end)
end)

--- Segmentation keeps two small tables of its own instead of depending on unicode-properties, which would add every
--- property's data to it. These tests keep the copies in step with unicode-properties for every code point.

const test = require("@std/test")

const properties = require("@unicode-properties")
const rangeTable = require("@unicode-core").rangeTable

const emojiData = require("../src/generated/emoji-data")
const numericData = require("../src/generated/numeric-data")

const MAX_CODEPOINT = 0x10FFFF

const NUMERIC: { [string]: boolean } = { Nd = true, Nl = true, No = true }

test.suite("SegmentationDataMatchesProperties", function(suite)
	suite:case("numericIsGeneralCategoryN", function(assert)
		for codepoint = 0, MAX_CODEPOINT do
			const category = rangeTable.lookupCategoryWithAscii(numericData.asciiData, numericData.rangeData, codepoint)
			const isNumeric = category == numericData.categories.Numeric
			if isNumeric ~= (NUMERIC[properties.generalCategory(codepoint)] == true) then
				assert.eq(string.format("U+%04X", codepoint), "agrees with unicode-properties")
				return
			end
		end
	end)

	suite:case("extendedPictographicMatches", function(assert)
		for codepoint = 0, MAX_CODEPOINT do
			const category = rangeTable.lookupCategoryWithAscii(emojiData.asciiData, emojiData.rangeData, codepoint)
			const isPictographic = category == emojiData.categories.Extended_Pictographic
			if isPictographic ~= properties.isExtendedPictographic(codepoint) then
				assert.eq(string.format("U+%04X", codepoint), "agrees with unicode-properties")
				return
			end
		end
	end)
end)

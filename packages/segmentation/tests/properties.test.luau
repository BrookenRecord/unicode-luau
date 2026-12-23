--- Segmentation keeps two small tables of its own instead of depending on unicode-properties, which would add every
--- property's data to it. These tests keep the copies in step with unicode-properties for every code point.

const fs = require("@std/fs")
const test = require("@std/test")

const properties = require("@unicode-properties")
const rangeTable = require("@unicode-core").rangeTable
const segmenter = require("@unicode-segmentation")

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

	-- The grapheme segmenter relies on this for GB9c instead of a table of Indic_Conjunct_Break Extend.
	suite:case("indicConjunctBreakExtendIsExtendOrZwjExceptZwnj", function(assert)
		const listed: { [number]: boolean } = {}
		for line in string.gmatch(fs.readFileToString("unicode-data/DerivedCoreProperties.txt"), "[^\n]+") do
			const first, last, value = string.match(line, "^(%x+)%.?%.?(%x*)%s*; InCB; (%a+)")
			if value == "Extend" or value == "Linker" then
				const from = tonumber(first, 16) :: number
				for codepoint = from, tonumber(last, 16) or from do
					listed[codepoint] = true
				end
			end
		end
		const categories = segmenter.GraphemeCategory
		for codepoint = 0, MAX_CODEPOINT do
			const category = segmenter.graphemeCategory(codepoint)
			const extends = category == categories.Extend or category == categories.ZWJ
			if (listed[codepoint] == true) ~= (extends and codepoint ~= 0x200C) then
				assert.eq(string.format("U+%04X", codepoint), "agrees with DerivedCoreProperties.txt")
				return
			end
		end
	end)
end)

--- segmentation keeps its own copy of the range-table lookup, so that Luau can inline it (see `src/core.luau`). These
--- tests check the copy and the ASCII tables against unicode-core's lookup, for every code point.

const test = require("@std/test")

const unicodeCore = require("@unicode-core")

const alphabeticData = require("@unicode-segmentation/generated/alphabetic-data")
const core = require("@unicode-segmentation/core")
const emojiData = require("@unicode-segmentation/generated/emoji-data")
const graphemeData = require("@unicode-segmentation/generated/grapheme-data")
const incbData = require("@unicode-segmentation/generated/incb-data")
const numericData = require("@unicode-segmentation/generated/numeric-data")
const sentenceData = require("@unicode-segmentation/generated/sentence-data")
const wordData = require("@unicode-segmentation/generated/word-data")

const lookupCategory = unicodeCore.rangeTable.lookupCategory

const MAX_CODEPOINT = 0x10FFFF

type Data = { read rangeData: buffer }

--- Returns the first code point where `lookup` disagrees with core's lookup in `data`, or nil.
const function firstMismatch(data: Data, lookup: (codepoint: number) -> number): number?
	const ranges = data.rangeData
	for codepoint = 0, MAX_CODEPOINT do
		if lookup(codepoint) ~= lookupCategory(ranges, codepoint) then
			return codepoint
		end
	end
	return nil
end

const function is(category: number): (boolean) -> number
	return function(value: boolean): number
		return if value then category else 0
	end
end

test.suite("LookupParity", function(suite)
	suite:case("graphemeCategory", function(assert)
		assert.eq(firstMismatch(graphemeData, core.lookupGraphemeCategory), nil)
	end)

	suite:case("wordCategory", function(assert)
		assert.eq(firstMismatch(wordData, core.lookupWordCategory), nil)
	end)

	suite:case("sentenceCategory", function(assert)
		assert.eq(firstMismatch(sentenceData, core.lookupSentenceCategory), nil)
	end)

	suite:case("emoji", function(assert)
		assert.eq(
			firstMismatch(emojiData, function(codepoint)
				return core.lookupCategoryWithAscii(emojiData.asciiData, emojiData.rangeData, codepoint)
			end),
			nil
		)
	end)

	suite:case("alphabetic", function(assert)
		const toCategory = is(alphabeticData.categories.Alphabetic)
		assert.eq(
			firstMismatch(alphabeticData, function(codepoint)
				return toCategory(core.isAlphabetic(codepoint))
			end),
			nil
		)
	end)

	suite:case("numeric", function(assert)
		const toCategory = is(numericData.categories.Numeric)
		assert.eq(
			firstMismatch(numericData, function(codepoint)
				return toCategory(core.isNumeric(codepoint))
			end),
			nil
		)
	end)

	suite:case("indicConjunctBreak", function(assert)
		const categories = incbData.categories
		assert.eq(
			firstMismatch(incbData, function(codepoint)
				if core.isIndicConsonant(codepoint) then
					return categories.Consonant
				elseif core.isIndicLinker(codepoint) then
					return categories.Linker
				end
				return 0
			end),
			nil
		)
	end)
end)

--!optimize 2

--- The per-code-point lookups that the segmenters use.

const unicodeCore = require("@unicode-core")

const alphabeticData = require("./generated/alphabetic-data")
const graphemeData = require("./generated/grapheme-data")
const incbData = require("./generated/incb-data")
const numericData = require("./generated/numeric-data")
const sentenceData = require("./generated/sentence-data")
const wordData = require("./generated/word-data")

-- The table format is unicode-core's. The constants are repeated as literals so that Luau folds them into the code.
const BYTES_PER_RANGE = 8
const CODEPOINT_MASK = 0x1FFFFF
const CATEGORY_SHIFT = 21

const rangeTable = unicodeCore.rangeTable
assert(BYTES_PER_RANGE == rangeTable.BYTES_PER_RANGE, "unicode-core packs range tables differently")
assert(CODEPOINT_MASK == rangeTable.CODEPOINT_MASK, "unicode-core packs range tables differently")
assert(CATEGORY_SHIFT == rangeTable.CATEGORY_SHIFT, "unicode-core packs range tables differently")

--- A copy of `rangeTable.lookupCategory` and `rangeTable.lookupCategoryWithAscii`. Luau inlines functions only within
--- a module, and calling core's versions makes segmentation 5 to 20% slower. `tests/lookup.test.luau` checks that the
--- copies agree with core for every code point.
@native
const function lookupCategory(bufferData: buffer, codepoint: number): number
	const rangeCount = buffer.len(bufferData) // BYTES_PER_RANGE
	local low = 0
	local high = rangeCount - 1

	while low <= high do
		const mid = (low + high) // 2
		const offset = mid * BYTES_PER_RANGE
		const from = buffer.readu32(bufferData, offset)
		const toAndCategory = buffer.readu32(bufferData, offset + 4)
		const to = bit32.band(toAndCategory, CODEPOINT_MASK)

		if codepoint < from then
			high = mid - 1
		elseif codepoint > to then
			low = mid + 1
		else
			return bit32.rshift(toAndCategory, CATEGORY_SHIFT)
		end
	end

	return 0
end

@native
const function lookupCategoryWithAscii(asciiData: buffer, rangeData: buffer, codepoint: number): number
	if codepoint < 128 then
		return buffer.readu8(asciiData, codepoint)
	end

	return lookupCategory(rangeData, codepoint)
end

const GRAPHEME_ASCII = graphemeData.asciiData
const GRAPHEME_RANGES = graphemeData.rangeData

const INCB_ASCII = incbData.asciiData
const INCB_RANGES = incbData.rangeData
const INCB_CONSONANT = incbData.categories.Consonant
const INCB_LINKER = incbData.categories.Linker

const WORD_ASCII = wordData.asciiData
const WORD_RANGES = wordData.rangeData

const SENTENCE_ASCII = sentenceData.asciiData
const SENTENCE_RANGES = sentenceData.rangeData

const ALPHABETIC_ASCII = alphabeticData.asciiData
const ALPHABETIC_RANGES = alphabeticData.rangeData
const ALPHABETIC_CATEGORY = alphabeticData.categories.Alphabetic

const NUMERIC_ASCII = numericData.asciiData
const NUMERIC_RANGES = numericData.rangeData
const NUMERIC_CATEGORY = numericData.categories.Numeric

--- Looks up the grapheme break category for a codepoint.
@native
const function lookupGraphemeCategory(codepoint: number): number
	return lookupCategoryWithAscii(GRAPHEME_ASCII, GRAPHEME_RANGES, codepoint)
end

--- Looks up the word break category for a codepoint.
@native
const function lookupWordCategory(codepoint: number): number
	return lookupCategoryWithAscii(WORD_ASCII, WORD_RANGES, codepoint)
end

--- Looks up the sentence break category for a codepoint.
@native
const function lookupSentenceCategory(codepoint: number): number
	return lookupCategoryWithAscii(SENTENCE_ASCII, SENTENCE_RANGES, codepoint)
end

--- Returns true if the codepoint is Alphabetic (per DerivedCoreProperties).
@native
const function isAlphabetic(codepoint: number): boolean
	return lookupCategoryWithAscii(ALPHABETIC_ASCII, ALPHABETIC_RANGES, codepoint) == ALPHABETIC_CATEGORY
end

--- Returns true if the codepoint is General_Category N (Nd/Nl/No).
@native
const function isNumeric(codepoint: number): boolean
	return lookupCategoryWithAscii(NUMERIC_ASCII, NUMERIC_RANGES, codepoint) == NUMERIC_CATEGORY
end

--- Returns true if the codepoint is alphabetic or numeric.
@native
const function isAlphanumeric(codepoint: number): boolean
	return isAlphabetic(codepoint) or isNumeric(codepoint)
end

--- Returns true when a codepoint should mark a segment as word-like.
@native
const function isWordLikeCodepoint(codepoint: number): boolean
	return isAlphanumeric(codepoint)
end

--- Checks whether a codepoint is an InCB=Consonant for GB9c.
@native
const function isIndicConsonant(codepoint: number): boolean
	return lookupCategoryWithAscii(INCB_ASCII, INCB_RANGES, codepoint) == INCB_CONSONANT
end

--- Checks if a codepoint is an Indic linker/virama used in GB9c.
@native
const function isIndicLinker(codepoint: number): boolean
	return lookupCategoryWithAscii(INCB_ASCII, INCB_RANGES, codepoint) == INCB_LINKER
end

return table.freeze({
	lookupCategoryWithAscii = lookupCategoryWithAscii,
	isIndicConsonant = isIndicConsonant,
	isIndicLinker = isIndicLinker,
	lookupGraphemeCategory = lookupGraphemeCategory,
	lookupSentenceCategory = lookupSentenceCategory,
	lookupWordCategory = lookupWordCategory,
	isAlphanumeric = isAlphanumeric,
	isAlphabetic = isAlphabetic,
	isNumeric = isNumeric,
	isWordLikeCodepoint = isWordLikeCodepoint,
})

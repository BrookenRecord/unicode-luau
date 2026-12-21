--!optimize 2

--- The per-code-point lookups that the segmenters use.

local unicodeCore = require("@unicode-core")

local alphabeticData = require("./generated/alphabetic-data")
local graphemeData = require("./generated/grapheme-data")
local incbData = require("./generated/incb-data")
local numericData = require("./generated/numeric-data")
local sentenceData = require("./generated/sentence-data")
local wordData = require("./generated/word-data")

-- The table format is unicode-core's. The constants are repeated as literals so that Luau folds them into the code.
local BYTES_PER_RANGE = 8
local CODEPOINT_MASK = 0x1FFFFF
local CATEGORY_SHIFT = 21

local rangeTable = unicodeCore.rangeTable
assert(BYTES_PER_RANGE == rangeTable.BYTES_PER_RANGE, "unicode-core packs range tables differently")
assert(CODEPOINT_MASK == rangeTable.CODEPOINT_MASK, "unicode-core packs range tables differently")
assert(CATEGORY_SHIFT == rangeTable.CATEGORY_SHIFT, "unicode-core packs range tables differently")

--- A copy of `rangeTable.lookupCategory` and `rangeTable.lookupCategoryWithAscii`. Luau inlines functions only within
--- a module, and calling core's versions makes segmentation 5 to 20% slower. `tests/lookup.test.luau` checks that the
--- copies agree with core for every code point.
@native
local function lookupCategory(bufferData: buffer, codepoint: number): number
	local rangeCount = buffer.len(bufferData) // BYTES_PER_RANGE
	local low = 0
	local high = rangeCount - 1

	while low <= high do
		local mid = (low + high) // 2
		local offset = mid * BYTES_PER_RANGE
		local from = buffer.readu32(bufferData, offset)
		local toAndCategory = buffer.readu32(bufferData, offset + 4)
		local to = bit32.band(toAndCategory, CODEPOINT_MASK)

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
local function lookupCategoryWithAscii(asciiData: buffer, rangeData: buffer, codepoint: number): number
	if codepoint < 128 then
		return buffer.readu8(asciiData, codepoint)
	end

	return lookupCategory(rangeData, codepoint)
end

local GRAPHEME_ASCII = graphemeData.asciiData
local GRAPHEME_RANGES = graphemeData.rangeData

local INCB_ASCII = incbData.asciiData
local INCB_RANGES = incbData.rangeData
local INCB_CONSONANT = incbData.categories.Consonant
local INCB_LINKER = incbData.categories.Linker

local WORD_ASCII = wordData.asciiData
local WORD_RANGES = wordData.rangeData

local SENTENCE_ASCII = sentenceData.asciiData
local SENTENCE_RANGES = sentenceData.rangeData

local ALPHABETIC_ASCII = alphabeticData.asciiData
local ALPHABETIC_RANGES = alphabeticData.rangeData
local ALPHABETIC_CATEGORY = alphabeticData.categories.Alphabetic

local NUMERIC_ASCII = numericData.asciiData
local NUMERIC_RANGES = numericData.rangeData
local NUMERIC_CATEGORY = numericData.categories.Numeric

--- Looks up the grapheme break category for a codepoint.
@native
local function lookupGraphemeCategory(codepoint: number): number
	return lookupCategoryWithAscii(GRAPHEME_ASCII, GRAPHEME_RANGES, codepoint)
end

--- Looks up the word break category for a codepoint.
@native
local function lookupWordCategory(codepoint: number): number
	return lookupCategoryWithAscii(WORD_ASCII, WORD_RANGES, codepoint)
end

--- Looks up the sentence break category for a codepoint.
@native
local function lookupSentenceCategory(codepoint: number): number
	return lookupCategoryWithAscii(SENTENCE_ASCII, SENTENCE_RANGES, codepoint)
end

--- Returns true if the codepoint is Alphabetic (per DerivedCoreProperties).
@native
local function isAlphabetic(codepoint: number): boolean
	return lookupCategoryWithAscii(ALPHABETIC_ASCII, ALPHABETIC_RANGES, codepoint) == ALPHABETIC_CATEGORY
end

--- Returns true if the codepoint is General_Category N (Nd/Nl/No).
@native
local function isNumeric(codepoint: number): boolean
	return lookupCategoryWithAscii(NUMERIC_ASCII, NUMERIC_RANGES, codepoint) == NUMERIC_CATEGORY
end

--- Returns true if the codepoint is alphabetic or numeric.
@native
local function isAlphanumeric(codepoint: number): boolean
	return isAlphabetic(codepoint) or isNumeric(codepoint)
end

--- Returns true when a codepoint should mark a segment as word-like.
@native
local function isWordLikeCodepoint(codepoint: number): boolean
	return isAlphanumeric(codepoint)
end

--- Checks whether a codepoint is an InCB=Consonant for GB9c.
@native
local function isIndicConsonant(codepoint: number): boolean
	return lookupCategoryWithAscii(INCB_ASCII, INCB_RANGES, codepoint) == INCB_CONSONANT
end

--- Checks if a codepoint is an Indic linker/virama used in GB9c.
@native
local function isIndicLinker(codepoint: number): boolean
	return lookupCategoryWithAscii(INCB_ASCII, INCB_RANGES, codepoint) == INCB_LINKER
end

return {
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
}

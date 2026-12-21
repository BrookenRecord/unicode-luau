--!native
--!optimize 2

local unicodeCore = require("@unicode-core")

local alphabeticData = require("./generated/alphabetic-data")
local graphemeData = require("./generated/grapheme-data")
local incbData = require("./generated/incb-data")
local numericData = require("./generated/numeric-data")
local sentenceData = require("./generated/sentence-data")
local wordData = require("./generated/word-data")

local lookupCategoryWithAscii = unicodeCore.rangeTable.lookupCategoryWithAscii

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
local function lookupGraphemeCategory(codepoint: number): number
	return lookupCategoryWithAscii(GRAPHEME_ASCII, GRAPHEME_RANGES, codepoint)
end

--- Looks up the word break category for a codepoint.
local function lookupWordCategory(codepoint: number): number
	return lookupCategoryWithAscii(WORD_ASCII, WORD_RANGES, codepoint)
end

--- Looks up the sentence break category for a codepoint.
local function lookupSentenceCategory(codepoint: number): number
	return lookupCategoryWithAscii(SENTENCE_ASCII, SENTENCE_RANGES, codepoint)
end

--- Returns true if the codepoint is Alphabetic (per DerivedCoreProperties).
local function isAlphabetic(codepoint: number): boolean
	return lookupCategoryWithAscii(ALPHABETIC_ASCII, ALPHABETIC_RANGES, codepoint) == ALPHABETIC_CATEGORY
end

--- Returns true if the codepoint is General_Category N (Nd/Nl/No).
local function isNumeric(codepoint: number): boolean
	return lookupCategoryWithAscii(NUMERIC_ASCII, NUMERIC_RANGES, codepoint) == NUMERIC_CATEGORY
end

--- Returns true if the codepoint is alphabetic or numeric.
local function isAlphanumeric(codepoint: number): boolean
	return isAlphabetic(codepoint) or isNumeric(codepoint)
end

--- Returns true when a codepoint should mark a segment as word-like.
local function isWordLikeCodepoint(codepoint: number): boolean
	return isAlphanumeric(codepoint)
end

--- Checks whether a codepoint is an InCB=Consonant for GB9c.
local function isIndicConsonant(codepoint: number): boolean
	return lookupCategoryWithAscii(INCB_ASCII, INCB_RANGES, codepoint) == INCB_CONSONANT
end

--- Checks if a codepoint is an Indic linker/virama used in GB9c.
local function isIndicLinker(codepoint: number): boolean
	return lookupCategoryWithAscii(INCB_ASCII, INCB_RANGES, codepoint) == INCB_LINKER
end

return {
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

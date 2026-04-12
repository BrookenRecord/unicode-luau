--!native
--!optimize 2

export type Range = {
	from: number,
	to: number,
	category: number,
}

local alphabeticData = require("./generated/alphabetic-data")
local graphemeData = require("./generated/grapheme-data")
local incbData = require("./generated/incb-data")
local numericData = require("./generated/numeric-data")
local wordData = require("./generated/word-data")

local BYTES_PER_RANGE = 8
local CODEPOINT_MASK = 0x1FFFFF
local CATEGORY_SHIFT = 21

local GRAPHEME_ASCII = graphemeData.asciiData
local GRAPHEME_RANGES = graphemeData.rangeData

local INCB_ASCII = incbData.asciiData
local INCB_RANGES = incbData.rangeData
local INCB_CONSONANT = incbData.categories.Consonant

local WORD_ASCII = wordData.asciiData
local WORD_RANGES = wordData.rangeData

local ALPHABETIC_ASCII = alphabeticData.asciiData
local ALPHABETIC_RANGES = alphabeticData.rangeData
local ALPHABETIC_CATEGORY = alphabeticData.categories.Alphabetic

local NUMERIC_ASCII = numericData.asciiData
local NUMERIC_RANGES = numericData.rangeData
local NUMERIC_CATEGORY = numericData.categories.Numeric

local INDIC_LINKERS = table.freeze({
	[0x094D] = true, -- Devanagari Sign Virama
	[0x09CD] = true, -- Bengali Sign Virama
	[0x0A4D] = true, -- Gurmukhi Sign Virama
	[0x0ACD] = true, -- Gujarati Sign Virama
	[0x0B4D] = true, -- Oriya Sign Virama
	[0x0C4D] = true, -- Telugu Sign Virama
	[0x0D4D] = true, -- Malayalam Sign Virama
	[0x1039] = true, -- Myanmar Sign Virama
	[0x17D2] = true, -- Khmer Sign Coeng
	[0x1A60] = true, -- Tai Tham Sign Sakot
	[0x1B44] = true, -- Balinese Adeg Adeg
	[0x1BAB] = true, -- Sundanese Sign Virama
	[0xA9C0] = true, -- Javanese Pangkon
	[0xAAF6] = true, -- Meetei Mayek Virama
	[0x10A3F] = true, -- Kharoshthi Virama
	[0x11133] = true, -- Chakma Virama
	[0x113D0] = true, -- Tulu-Tigalari Conjoiner
	[0x1193E] = true, -- Dives Akuru Virama
	[0x11A47] = true, -- Zanabazar Square Subjoiner
	[0x11A99] = true, -- Soyombo Subjoiner
	[0x11F42] = true, -- Kawi Conjoiner
})

--- Sorts ranges in ascending order for deterministic packing.
local function sortRanges(ranges: { Range })
	table.sort(ranges, function(a, b)
		if a.from == b.from then
			if a.to == b.to then
				return a.category < b.category
			end

			return a.to < b.to
		end

		return a.from < b.from
	end)
end

--- Packs ranges into an 8-byte-per-range buffer: [from u32, to|category u32].
local function packRanges(ranges: { Range }): buffer
	sortRanges(ranges)

	local out = buffer.create(#ranges * BYTES_PER_RANGE)
	for index, range in ranges do
		local offset = (index - 1) * BYTES_PER_RANGE
		local to = bit32.band(range.to, CODEPOINT_MASK)
		local toAndCategory = bit32.bor(to, bit32.lshift(range.category, CATEGORY_SHIFT))

		buffer.writeu32(out, offset, range.from)
		buffer.writeu32(out, offset + 4, toAndCategory)
	end

	return out
end

--- Reads a packed range tuple from the buffer at 1-based index.
local function readRange(bufferData: buffer, index: number): (number, number, number)
	local offset = (index - 1) * BYTES_PER_RANGE
	local from = buffer.readu32(bufferData, offset)
	local toAndCategory = buffer.readu32(bufferData, offset + 4)
	local to = bit32.band(toAndCategory, CODEPOINT_MASK)
	local category = bit32.rshift(toAndCategory, CATEGORY_SHIFT)

	return from, to, category
end

--- Binary-searches the packed range buffer and returns the category for a codepoint.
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

--- Fast lookup using ASCII table (codepoints < 128), otherwise binary search.
local function lookupCategoryWithAscii(asciiData: buffer, rangeData: buffer, codepoint: number): number
	if codepoint < 128 then
		return buffer.readu8(asciiData, codepoint)
	end

	return lookupCategory(rangeData, codepoint)
end

--- Builds a 128-byte ASCII lookup table from packed ranges.
local function buildAsciiTable(bufferData: buffer, defaultCategory: number?): buffer
	local ascii = buffer.create(128)
	local fallback = defaultCategory or 0

	for codepoint = 0, 127 do
		local category = lookupCategory(bufferData, codepoint)
		if category == 0 then
			category = fallback
		end
		buffer.writeu8(ascii, codepoint, category)
	end

	return ascii
end

--- Returns true when ranges are sorted by start/end for validation.
local function rangesAreSorted(ranges: { Range }): boolean
	local lastFrom = -1
	local lastTo = -1

	for _, range in ranges do
		if range.from < lastFrom then
			return false
		end

		if range.from == lastFrom and range.to < lastTo then
			return false
		end

		lastFrom = range.from
		lastTo = range.to
	end

	return true
end

--- Looks up the grapheme break category for a codepoint.
local function lookupGraphemeCategory(codepoint: number): number
	return lookupCategoryWithAscii(GRAPHEME_ASCII, GRAPHEME_RANGES, codepoint)
end

--- Looks up the word break category for a codepoint.
local function lookupWordCategory(codepoint: number): number
	return lookupCategoryWithAscii(WORD_ASCII, WORD_RANGES, codepoint)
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
	return INDIC_LINKERS[codepoint] == true
end

return {
	BYTES_PER_RANGE = BYTES_PER_RANGE,
	CODEPOINT_MASK = CODEPOINT_MASK,
	CATEGORY_SHIFT = CATEGORY_SHIFT,

	buildAsciiTable = buildAsciiTable,
	isIndicConsonant = isIndicConsonant,
	isIndicLinker = isIndicLinker,
	lookupCategory = lookupCategory,
	lookupCategoryWithAscii = lookupCategoryWithAscii,
	lookupGraphemeCategory = lookupGraphemeCategory,
	lookupWordCategory = lookupWordCategory,
	isAlphanumeric = isAlphanumeric,
	packRanges = packRanges,
	rangesAreSorted = rangesAreSorted,
	readRange = readRange,
	isAlphabetic = isAlphabetic,
	isNumeric = isNumeric,
	isWordLikeCodepoint = isWordLikeCodepoint,
	sortRanges = sortRanges,
}

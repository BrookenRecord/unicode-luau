--!optimize 2

local core = require("./core")
local emojiData = require("./generated/emoji-data")
local types = require("./types")
local wordData = require("./generated/word-data")

type WordSegment = types.WordSegment

local lookupCategoryWithAscii = core.lookupCategoryWithAscii

local categories = wordData.categories
local WC_ANY = categories.Any
local WC_ALETTER = categories.ALetter
local WC_CR = categories.CR
local WC_DOUBLE_QUOTE = categories.Double_Quote
local WC_EXTEND = categories.Extend
local WC_EXTENDNUMLET = categories.ExtendNumLet
local WC_FORMAT = categories.Format
local WC_HEBREW_LETTER = categories.Hebrew_Letter
local WC_KATAKANA = categories.Katakana
local WC_LF = categories.LF
local WC_MIDLETTER = categories.MidLetter
local WC_MIDNUM = categories.MidNum
local WC_MIDNUMLET = categories.MidNumLet
local WC_NEWLINE = categories.Newline
local WC_NUMERIC = categories.Numeric
local WC_REGIONAL_INDICATOR = categories.Regional_Indicator
local WC_SINGLE_QUOTE = categories.Single_Quote
local WC_WSEGSPACE = categories.WSegSpace
local WC_ZWJ = categories.ZWJ

local EMOJI_ASCII = emojiData.asciiData
local EMOJI_RANGES = emojiData.rangeData
local EMOJI_EXTENDED = emojiData.categories.Extended_Pictographic

local STATE_START = 0
local STATE_LETTER = 1
local STATE_HLETTER = 2
local STATE_NUMERIC = 3
local STATE_KATAKANA = 4
local STATE_EXTENDNUMLET = 5
local STATE_REGIONAL_HALF = 6
local STATE_REGIONAL_FULL = 7
local STATE_FORMAT = 8
local STATE_ZWJ = 9
local STATE_EMOJI = 10
local STATE_WSEGSPACE = 11

local FORMAT_ACCEPT_NONE = 0
local FORMAT_REQUIRE_LETTER = 1
local FORMAT_REQUIRE_HLETTER = 2
local FORMAT_ACCEPT_QLETTER = 3
local FORMAT_REQUIRE_NUMERIC = 4

local function isAscii(input: string): boolean
	return input:find("[\128-\255]") == nil
end

@native
local function isAsciiDigit(byte: number): boolean
	return byte >= 0x30 and byte <= 0x39
end

@native
local function isAsciiAlpha(byte: number): boolean
	return (byte >= 0x41 and byte <= 0x5A) or (byte >= 0x61 and byte <= 0x7A)
end

@native
local function isAsciiAlnum(byte: number): boolean
	return isAsciiDigit(byte) or isAsciiAlpha(byte)
end

@native
local function isAsciiCore(byte: number): boolean
	return isAsciiAlnum(byte) or byte == 0x5F
end

@native
local function isAsciiInfix(byte: number, prev: number, next: number): boolean
	if (byte == 0x2E or byte == 0x2C or byte == 0x3B or byte == 0x27) and isAsciiDigit(prev) and isAsciiDigit(next) then
		return true
	end
	if (byte == 0x27 or byte == 0x2E or byte == 0x3A) and isAsciiAlpha(prev) and isAsciiAlpha(next) then
		return true
	end
	return false
end

@native
local function nextByteIndex(input: string, index: number): number
	local nextIndex = utf8.offset(input, 2, index)
	if nextIndex == nil then
		return #input + 1
	end
	return nextIndex
end

@native
local function peekCategory(input: string, index: number): number?
	if index > #input then
		return nil
	end
	local codepoint = utf8.codepoint(input, index)
	return core.lookupWordCategory(codepoint)
end

@native
local function isExtendedPictographic(codepoint: number): boolean
	return lookupCategoryWithAscii(EMOJI_ASCII, EMOJI_RANGES, codepoint) == EMOJI_EXTENDED
end

@native
local function segmentAscii(input: string): { WordSegment }
	local segments = {}
	local length = #input
	local index = 1

	while index <= length do
		local byte = string.byte(input, index)
		if byte == 0x20 then
			local start = index
			repeat
				index += 1
			until index > length or string.byte(input, index) ~= 0x20

			table.insert(segments, {
				segment = string.sub(input, start, index - 1),
				index = start,
				isWordLike = false,
			})
		elseif isAsciiCore(byte) then
			local start = index
			local wordLike = isAsciiAlnum(byte)
			local i = index + 1

			while i <= length do
				local current = string.byte(input, i)
				if isAsciiCore(current) then
					if isAsciiAlnum(current) then
						wordLike = true
					end
					i += 1
				elseif
					i + 1 <= length and isAsciiInfix(current, string.byte(input, i - 1), string.byte(input, i + 1))
				then
					i += 1
				else
					break
				end
			end

			table.insert(segments, {
				segment = string.sub(input, start, i - 1),
				index = start,
				isWordLike = wordLike,
			})
			index = i
		elseif byte == 0x0D and index < length and string.byte(input, index + 1) == 0x0A then
			table.insert(segments, {
				segment = string.sub(input, index, index + 1),
				index = index,
				isWordLike = false,
			})
			index += 2
		else
			table.insert(segments, {
				segment = string.sub(input, index, index),
				index = index,
				isWordLike = isAsciiAlnum(byte),
			})
			index += 1
		end
	end

	return segments
end

--- Segments text into word boundaries using the Unicode path (test-only).
@native
local function segmentUnicode(input: string): { WordSegment }
	if input == "" then
		return {}
	end

	local segments = {}
	local length = #input
	local index = 1

	while index <= length do
		local segmentStart = index
		local segmentWordLike = false
		local state = STATE_START
		local formatType = FORMAT_ACCEPT_NONE
		local cat = WC_ANY
		local saveIndex = index
		local saveCat = WC_ANY
		local skippedFormatExtend = false
		local segmentEnd = length
		local nextStart = length + 1
		local segmentDone = false

		while index <= length do
			local currIndex = index
			local nextIndex = nextByteIndex(input, index)
			local currLen = nextIndex - currIndex
			local codepoint = utf8.codepoint(input, index)
			local wordLike = core.isWordLikeCodepoint(codepoint)
			local prevZwj = cat == WC_ZWJ
			cat = core.lookupWordCategory(codepoint)

			local takeCurrent = true
			local boundary = false
			local breakBefore = false
			local idx = currIndex

			if state ~= STATE_START and (cat == WC_EXTEND or cat == WC_FORMAT or cat == WC_ZWJ) then
				skippedFormatExtend = true
				index = nextIndex
				continue
			end

			if prevZwj and isExtendedPictographic(codepoint) then
				state = STATE_EMOJI
				index = nextIndex
				continue
			end

			if state == STATE_START then
				if cat == WC_CR then
					local nextCat = peekCategory(input, nextIndex)
					if nextCat == WC_LF then
						idx = nextIndex
					end
					boundary = true
				elseif cat == WC_ALETTER then
					state = STATE_LETTER
				elseif cat == WC_HEBREW_LETTER then
					state = STATE_HLETTER
				elseif cat == WC_NUMERIC then
					state = STATE_NUMERIC
				elseif cat == WC_KATAKANA then
					state = STATE_KATAKANA
				elseif cat == WC_EXTENDNUMLET then
					state = STATE_EXTENDNUMLET
				elseif cat == WC_REGIONAL_INDICATOR then
					state = STATE_REGIONAL_HALF
				elseif cat == WC_LF or cat == WC_NEWLINE then
					boundary = true
				elseif cat == WC_ZWJ then
					state = STATE_ZWJ
				elseif cat == WC_WSEGSPACE then
					state = STATE_WSEGSPACE
				else
					local peekCatValue = peekCategory(input, nextIndex)
					if peekCatValue == WC_FORMAT or peekCatValue == WC_EXTEND or peekCatValue == WC_ZWJ then
						state = STATE_FORMAT
						formatType = FORMAT_ACCEPT_NONE
						index = nextIndex
						continue
					end
					boundary = true
				end
			elseif state == STATE_WSEGSPACE then
				if cat == WC_WSEGSPACE and not skippedFormatExtend then
					state = STATE_WSEGSPACE
				else
					breakBefore = true
				end
			elseif state == STATE_LETTER or state == STATE_HLETTER then
				if cat == WC_ALETTER then
					state = STATE_LETTER
				elseif cat == WC_HEBREW_LETTER then
					state = STATE_HLETTER
				elseif cat == WC_NUMERIC then
					state = STATE_NUMERIC
				elseif cat == WC_EXTENDNUMLET then
					state = STATE_EXTENDNUMLET
				elseif state == STATE_HLETTER and cat == WC_DOUBLE_QUOTE then
					saveIndex = currIndex
					saveCat = cat
					state = STATE_FORMAT
					formatType = FORMAT_REQUIRE_HLETTER
				elseif state == STATE_HLETTER and cat == WC_SINGLE_QUOTE then
					state = STATE_FORMAT
					formatType = FORMAT_ACCEPT_QLETTER
				elseif cat == WC_MIDLETTER or cat == WC_MIDNUMLET or cat == WC_SINGLE_QUOTE then
					saveIndex = currIndex
					saveCat = cat
					state = STATE_FORMAT
					formatType = FORMAT_REQUIRE_LETTER
				else
					breakBefore = true
				end
			elseif state == STATE_NUMERIC then
				if cat == WC_NUMERIC then
					state = STATE_NUMERIC
				elseif cat == WC_ALETTER then
					state = STATE_LETTER
				elseif cat == WC_HEBREW_LETTER then
					state = STATE_HLETTER
				elseif cat == WC_EXTENDNUMLET then
					state = STATE_EXTENDNUMLET
				elseif cat == WC_MIDNUM or cat == WC_MIDNUMLET or cat == WC_SINGLE_QUOTE then
					saveIndex = currIndex
					saveCat = cat
					state = STATE_FORMAT
					formatType = FORMAT_REQUIRE_NUMERIC
				else
					breakBefore = true
				end
			elseif state == STATE_KATAKANA then
				if cat == WC_KATAKANA then
					state = STATE_KATAKANA
				elseif cat == WC_EXTENDNUMLET then
					state = STATE_EXTENDNUMLET
				else
					breakBefore = true
				end
			elseif state == STATE_EXTENDNUMLET then
				if cat == WC_EXTENDNUMLET then
					state = STATE_EXTENDNUMLET
				elseif cat == WC_ALETTER then
					state = STATE_LETTER
				elseif cat == WC_HEBREW_LETTER then
					state = STATE_HLETTER
				elseif cat == WC_NUMERIC then
					state = STATE_NUMERIC
				elseif cat == WC_KATAKANA then
					state = STATE_KATAKANA
				else
					breakBefore = true
				end
			elseif
				state == STATE_ZWJ
				or state == STATE_REGIONAL_FULL
				or state == STATE_EMOJI
				or (state == STATE_REGIONAL_HALF and cat ~= WC_REGIONAL_INDICATOR)
			then
				breakBefore = true
			elseif state == STATE_REGIONAL_HALF and cat == WC_REGIONAL_INDICATOR then
				state = STATE_REGIONAL_FULL
			elseif state == STATE_FORMAT then
				if formatType == FORMAT_REQUIRE_NUMERIC and cat == WC_NUMERIC then
					state = STATE_NUMERIC
				elseif
					(formatType == FORMAT_REQUIRE_LETTER or formatType == FORMAT_ACCEPT_QLETTER)
					and cat == WC_ALETTER
				then
					state = STATE_LETTER
				elseif
					cat == WC_HEBREW_LETTER
					and (
						formatType == FORMAT_REQUIRE_LETTER
						or formatType == FORMAT_ACCEPT_QLETTER
						or formatType == FORMAT_REQUIRE_HLETTER
					)
				then
					state = STATE_HLETTER
				elseif formatType == FORMAT_ACCEPT_NONE or formatType == FORMAT_ACCEPT_QLETTER then
					breakBefore = true
				else
					boundary = true
				end
			end

			if breakBefore then
				takeCurrent = false
				boundary = true
			end

			if boundary then
				if
					state == STATE_FORMAT
					and (
						formatType == FORMAT_REQUIRE_LETTER
						or formatType == FORMAT_REQUIRE_HLETTER
						or formatType == FORMAT_REQUIRE_NUMERIC
					)
				then
					idx = saveIndex
					cat = saveCat
					takeCurrent = false
				end

				if takeCurrent then
					if wordLike then
						segmentWordLike = true
					end
					idx = idx + currLen
				end

				segmentEnd = idx - 1
				nextStart = idx
				segmentDone = true
				break
			end

			if wordLike then
				segmentWordLike = true
			end
			index = nextIndex
		end

		if not segmentDone then
			if
				state == STATE_FORMAT
				and (
					formatType == FORMAT_REQUIRE_LETTER
					or formatType == FORMAT_REQUIRE_HLETTER
					or formatType == FORMAT_REQUIRE_NUMERIC
				)
			then
				segmentEnd = saveIndex - 1
				nextStart = saveIndex
			else
				segmentEnd = length
				nextStart = length + 1
			end
		end

		table.insert(segments, {
			segment = string.sub(input, segmentStart, segmentEnd),
			index = segmentStart,
			isWordLike = segmentWordLike,
		})

		index = nextStart
	end

	return segments
end

--- Segments text into word boundaries with word-like metadata.
local function segment(input: string): { WordSegment }
	if input == "" then
		return {}
	end
	if isAscii(input) then
		return segmentAscii(input)
	end
	return segmentUnicode(input)
end

--- Splits text into word boundary segments.
local function split(input: string): { string }
	local segments = segment(input)
	local output = table.create(#segments)

	for idx, entry in segments do
		output[idx] = entry.segment
	end

	return output
end

--- Counts the number of word boundary segments in text.
local function count(input: string): number
	return #segment(input)
end

return {
	wordSegments = segment,
	wordSegmentsUnicode = segmentUnicode,
	splitWords = split,
	countWords = count,
}

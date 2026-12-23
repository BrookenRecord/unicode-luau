--!optimize 2

const core = require("./core")
const emojiData = require("./generated/emoji-data")
const types = require("./types")
const wordData = require("./generated/word-data")

type WordSegment = types.WordSegment

const lookupCategoryWithAscii = core.lookupCategoryWithAscii

const categories = wordData.categories
const WC_ANY = categories.Any
const WC_ALETTER = categories.ALetter
const WC_CR = categories.CR
const WC_DOUBLE_QUOTE = categories.Double_Quote
const WC_EXTEND = categories.Extend
const WC_EXTENDNUMLET = categories.ExtendNumLet
const WC_FORMAT = categories.Format
const WC_HEBREW_LETTER = categories.Hebrew_Letter
const WC_KATAKANA = categories.Katakana
const WC_LF = categories.LF
const WC_MIDLETTER = categories.MidLetter
const WC_MIDNUM = categories.MidNum
const WC_MIDNUMLET = categories.MidNumLet
const WC_NEWLINE = categories.Newline
const WC_NUMERIC = categories.Numeric
const WC_REGIONAL_INDICATOR = categories.Regional_Indicator
const WC_SINGLE_QUOTE = categories.Single_Quote
const WC_WSEGSPACE = categories.WSegSpace
const WC_ZWJ = categories.ZWJ

const EMOJI_ASCII = emojiData.asciiData
const EMOJI_RANGES = emojiData.rangeData
const EMOJI_EXTENDED = emojiData.categories.Extended_Pictographic

const STATE_START = 0
const STATE_LETTER = 1
const STATE_HLETTER = 2
const STATE_NUMERIC = 3
const STATE_KATAKANA = 4
const STATE_EXTENDNUMLET = 5
const STATE_REGIONAL_HALF = 6
const STATE_REGIONAL_FULL = 7
const STATE_FORMAT = 8
const STATE_ZWJ = 9
const STATE_EMOJI = 10
const STATE_WSEGSPACE = 11

const FORMAT_ACCEPT_NONE = 0
const FORMAT_REQUIRE_LETTER = 1
const FORMAT_REQUIRE_HLETTER = 2
const FORMAT_ACCEPT_QLETTER = 3
const FORMAT_REQUIRE_NUMERIC = 4

const function isAscii(input: string): boolean
	return input:find("[\128-\255]") == nil
end

@native
const function isAsciiDigit(byte: number): boolean
	return byte >= 0x30 and byte <= 0x39
end

@native
const function isAsciiAlpha(byte: number): boolean
	return (byte >= 0x41 and byte <= 0x5A) or (byte >= 0x61 and byte <= 0x7A)
end

@native
const function isAsciiAlnum(byte: number): boolean
	return isAsciiDigit(byte) or isAsciiAlpha(byte)
end

@native
const function isAsciiCore(byte: number): boolean
	return isAsciiAlnum(byte) or byte == 0x5F
end

@native
const function isAsciiInfix(byte: number, prev: number, next: number): boolean
	if (byte == 0x2E or byte == 0x2C or byte == 0x3B or byte == 0x27) and isAsciiDigit(prev) and isAsciiDigit(next) then
		return true
	end
	if (byte == 0x27 or byte == 0x2E or byte == 0x3A) and isAsciiAlpha(prev) and isAsciiAlpha(next) then
		return true
	end
	return false
end

@native
const function nextByteIndex(input: string, index: number): number
	const nextIndex = utf8.offset(input, 2, index)
	if nextIndex == nil then
		return #input + 1
	end
	return nextIndex
end

@native
const function peekCategory(input: string, index: number): number?
	if index > #input then
		return nil
	end
	const codepoint = utf8.codepoint(input, index)
	return core.lookupWordCategory(codepoint)
end

@native
const function isExtendedPictographic(codepoint: number): boolean
	return lookupCategoryWithAscii(EMOJI_ASCII, EMOJI_RANGES, codepoint) == EMOJI_EXTENDED
end

@native
const function segmentAscii(input: string): { WordSegment }
	const segments = {}
	const length = #input
	local index = 1

	while index <= length do
		const byte = string.byte(input, index)
		if byte == 0x20 then
			const start = index
			repeat
				index += 1
			until index > length or string.byte(input, index) ~= 0x20

			table.insert(segments, {
				segment = string.sub(input, start, index - 1),
				index = start,
				isWordLike = false,
			})
		elseif isAsciiCore(byte) then
			const start = index
			local wordLike = isAsciiAlnum(byte)
			local i = index + 1

			while i <= length do
				const current = string.byte(input, i)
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
const function segmentUnicode(input: string): { WordSegment }
	if input == "" then
		return {}
	end
	-- The loop skips from one character to the next, which would step over stray continuation bytes.
	if utf8.len(input) == nil then
		error("invalid UTF-8 code", 3)
	end

	const segments = {}
	const length = #input
	local index = 1

	while index <= length do
		const segmentStart = index
		local segmentWordLike = false
		local state = STATE_START
		local formatType = FORMAT_ACCEPT_NONE
		local cat = WC_ANY
		local saveIndex = index
		local saveCat = WC_ANY
		-- Whether what is before `saveIndex` is word-like.
		local saveWordLike = false
		local skippedFormatExtend = false
		local segmentEnd = length
		local nextStart = length + 1
		local segmentDone = false

		while index <= length do
			const currIndex = index
			const nextIndex = nextByteIndex(input, index)
			const currLen = nextIndex - currIndex
			const codepoint = utf8.codepoint(input, index)
			const wordLike = core.isWordLikeCodepoint(codepoint)
			const prevZwj = cat == WC_ZWJ
			cat = core.lookupWordCategory(codepoint)

			local takeCurrent = true
			local boundary = false
			local breakBefore = false
			local idx = currIndex

			if state ~= STATE_START and (cat == WC_EXTEND or cat == WC_FORMAT or cat == WC_ZWJ) then
				skippedFormatExtend = true
				segmentWordLike = segmentWordLike or wordLike
				index = nextIndex
				continue
			end

			if prevZwj and isExtendedPictographic(codepoint) then
				-- WB3c: ZWJ × Extended_Pictographic. Some of these are letters, and the later rules treat them as such.
				const isLetter = cat == WC_ALETTER
				if
					state == STATE_FORMAT
					and (
						formatType == FORMAT_REQUIRE_HLETTER
						or formatType == FORMAT_REQUIRE_NUMERIC
						or (formatType == FORMAT_REQUIRE_LETTER and not isLetter)
					)
				then
					-- WB6, WB7b and WB12 look past the ZWJ and do not find what they need, so the break is before the
					-- punctuation.
					boundary = true
				else
					state = if isLetter then STATE_LETTER else STATE_EMOJI
				end
			elseif state == STATE_START then
				if cat == WC_CR then
					const nextCat = peekCategory(input, nextIndex)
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
					const peekCatValue = peekCategory(input, nextIndex)
					if peekCatValue == WC_FORMAT or peekCatValue == WC_EXTEND or peekCatValue == WC_ZWJ then
						state = STATE_FORMAT
						formatType = FORMAT_ACCEPT_NONE
						segmentWordLike = wordLike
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
					saveWordLike = segmentWordLike
					state = STATE_FORMAT
					formatType = FORMAT_REQUIRE_HLETTER
				elseif state == STATE_HLETTER and cat == WC_SINGLE_QUOTE then
					state = STATE_FORMAT
					formatType = FORMAT_ACCEPT_QLETTER
				elseif cat == WC_MIDLETTER or cat == WC_MIDNUMLET or cat == WC_SINGLE_QUOTE then
					saveIndex = currIndex
					saveCat = cat
					saveWordLike = segmentWordLike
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
					saveWordLike = segmentWordLike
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
					segmentWordLike = saveWordLike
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
				segmentWordLike = saveWordLike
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
const function segment(input: string): { WordSegment }
	if input == "" then
		return {}
	end
	if isAscii(input) then
		return segmentAscii(input)
	end
	return segmentUnicode(input)
end

--- Splits text into word boundary segments.
const function split(input: string): { string }
	const segments = segment(input)
	const output = table.create<<string>>(#segments)

	for idx, entry in segments do
		output[idx] = entry.segment
	end

	return output
end

--- Counts the number of word boundary segments in text.
const function count(input: string): number
	return #segment(input)
end

return table.freeze({
	wordSegments = segment,
	wordSegmentsUnicode = segmentUnicode,
	splitWords = split,
	countWords = count,
})

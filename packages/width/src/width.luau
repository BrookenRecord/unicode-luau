--!optimize 2

--- The width of code points and of strings, by the rules of Rust's unicode-width crate, version 0.2.2, but for the
--- differences that `README.md` lists.
---
--- A string's width is not only the sum of its code points' widths: an emoji sequence, a flag or a ligature takes the
--- width of one character. A small state machine reads the string from its end, and each code point adds a width,
--- possibly 0 or negative, given the state that the code points to its right left. See `states.luau`.

const statesModule = require("./states")
const widthData = require("./generated/width-data")

const BYTES_PER_RANGE = 8
const CODEPOINT_MASK = 0x1FFFFF
const CATEGORY_SHIFT = 21

const RANGE_DATA = widthData.rangeData
const RANGE_COUNT = buffer.len(RANGE_DATA) // BYTES_PER_RANGE
const ASCII_DATA = widthData.asciiData

const WIDTHS = widthData.widths
const INFOS = widthData.infos
const WIDTHS_CJK = widthData.widthsCjk
const INFOS_CJK = widthData.infosCjk
const FLAGS = widthData.flags

const states = statesModule.states
const DEFAULT = states.DEFAULT
const LINE_FEED = states.LINE_FEED
const EMOJI_MODIFIER = states.EMOJI_MODIFIER
const VS16_EMOJI_MODIFIER = states.VS16_EMOJI_MODIFIER
const REGIONAL_INDICATOR = states.REGIONAL_INDICATOR
const SEVERAL_REGIONAL_INDICATOR = states.SEVERAL_REGIONAL_INDICATOR
const EMOJI_PRESENTATION = states.EMOJI_PRESENTATION
const ZWJ_EMOJI_PRESENTATION = states.ZWJ_EMOJI_PRESENTATION
const VS16_ZWJ_EMOJI_PRESENTATION = states.VS16_ZWJ_EMOJI_PRESENTATION
const KEYCAP_ZWJ_EMOJI_PRESENTATION = states.KEYCAP_ZWJ_EMOJI_PRESENTATION
const REGIONAL_INDICATOR_ZWJ_PRESENTATION = states.REGIONAL_INDICATOR_ZWJ_PRESENTATION
const EVEN_REGIONAL_INDICATOR_ZWJ_PRESENTATION = states.EVEN_REGIONAL_INDICATOR_ZWJ_PRESENTATION
const ODD_REGIONAL_INDICATOR_ZWJ_PRESENTATION = states.ODD_REGIONAL_INDICATOR_ZWJ_PRESENTATION
const TAG_END = states.TAG_END_ZWJ_EMOJI_PRESENTATION
const TAG_D1 = states.TAG_D1_END_ZWJ_EMOJI_PRESENTATION
const TAG_D2 = states.TAG_D2_END_ZWJ_EMOJI_PRESENTATION
const TAG_D3 = states.TAG_D3_END_ZWJ_EMOJI_PRESENTATION
const TAG_A1 = states.TAG_A1_END_ZWJ_EMOJI_PRESENTATION
const TAG_A2 = states.TAG_A2_END_ZWJ_EMOJI_PRESENTATION
const TAG_A3 = states.TAG_A3_END_ZWJ_EMOJI_PRESENTATION
const TAG_A4 = states.TAG_A4_END_ZWJ_EMOJI_PRESENTATION
const TAG_A5 = states.TAG_A5_END_ZWJ_EMOJI_PRESENTATION
const TAG_A6 = states.TAG_A6_END_ZWJ_EMOJI_PRESENTATION
const KIRAT_RAI_VOWEL_SIGN_E = states.KIRAT_RAI_VOWEL_SIGN_E
const KIRAT_RAI_VOWEL_SIGN_AI = states.KIRAT_RAI_VOWEL_SIGN_AI
const JOINING_GROUP_ALEF = states.JOINING_GROUP_ALEF
const COMBINING_LONG_SOLIDUS_OVERLAY = states.COMBINING_LONG_SOLIDUS_OVERLAY
const SOLIDUS_OVERLAY_ALEF = states.SOLIDUS_OVERLAY_ALEF
const ZWJ_HEBREW_LETTER_LAMED = states.ZWJ_HEBREW_LETTER_LAMED
const ZWJ_BUGINESE_LETTER_YA = states.ZWJ_BUGINESE_LETTER_YA
const BUGINESE_VOWEL_SIGN_I_ZWJ_LETTER_YA = states.BUGINESE_VOWEL_SIGN_I_ZWJ_LETTER_YA
const TIFINAGH_CONSONANT = states.TIFINAGH_CONSONANT
const ZWJ_TIFINAGH_CONSONANT = states.ZWJ_TIFINAGH_CONSONANT
const TIFINAGH_JOINER_CONSONANT = states.TIFINAGH_JOINER_CONSONANT
const LISU_TONE_LETTER_MYA_NA_JEU = states.LISU_TONE_LETTER_MYA_NA_JEU
const ZWJ_OLD_TURKIC_LETTER_ORKHON_I = states.ZWJ_OLD_TURKIC_LETTER_ORKHON_I
const KHMER_COENG_ELIGIBLE_LETTER = states.KHMER_COENG_ELIGIBLE_LETTER

-- The bits of a state (see `states.luau`).
const VS16_BIT = 0x8000
const VS15_BIT = 0x4000
const PRESENTATION_TRANSPARENT_BIT = 0x2000
const ZWJ_SEQUENCE_BIT = 0x1000
const LIGATURE_BIT = 0x0800
const LIGATURE_ZWJ_BIT = 0x0400
const VS1_2_3_BIT = 0x0200

const flags = statesModule.flags
const EMOJI_PRESENTATION_SEQUENCE = flags.EMOJI_PRESENTATION_SEQUENCE
const TEXT_PRESENTATION_SEQUENCE = flags.TEXT_PRESENTATION_SEQUENCE
const ZWJ_ELEMENT = flags.ZWJ_ELEMENT
const EMOJI_MODIFIER_BASE = flags.EMOJI_MODIFIER_BASE
const JOINING_GROUP_LAM = flags.JOINING_GROUP_LAM
const TRANSPARENT_ZERO_WIDTH = flags.TRANSPARENT_ZERO_WIDTH
const LIGATURE_TRANSPARENT = flags.LIGATURE_TRANSPARENT
const SOLIDUS_TRANSPARENT = flags.SOLIDUS_TRANSPARENT

const ZWJ = 0x200D
const VS15 = 0xFE0E
const VS16 = 0xFE0F

--- The kind of a code point in the width table. A copy of unicode-core's range-table lookup, so that Luau can inline
--- it into the loop below; `tests/lookup.test.luau` checks that the two agree.
@native
const function lookup(codepoint: number): number
	if codepoint < 128 then
		return buffer.readu8(ASCII_DATA, codepoint)
	end
	local low = 0
	local high = RANGE_COUNT - 1
	while low <= high do
		const mid = (low + high) // 2
		const offset = mid * BYTES_PER_RANGE
		if codepoint < buffer.readu32(RANGE_DATA, offset) then
			high = mid - 1
		else
			const toAndCategory = buffer.readu32(RANGE_DATA, offset + 4)
			if codepoint > bit32.band(toAndCategory, CODEPOINT_MASK) then
				low = mid + 1
			else
				return bit32.rshift(toAndCategory, CATEGORY_SHIFT)
			end
		end
	end
	return 0
end

@native
const function hasFlag(codepoint: number, flag: number): boolean
	return bit32.btest(FLAGS[lookup(codepoint) + 1], flag)
end

--- A code point's width on its own: nil for the C0 and C1 controls and DEL.
@native
const function codepointWidth(codepoint: number, cjk: boolean): number?
	if codepoint < 0x7F then
		return if codepoint >= 0x20 then 1 else nil
	elseif codepoint < 0xA0 then
		return nil
	end
	return (if cjk then WIDTHS_CJK else WIDTHS)[lookup(codepoint) + 1]
end

const function isRegionalIndicator(codepoint: number): boolean
	return codepoint >= 0x1F1E6 and codepoint <= 0x1F1FF
end

const function isTifinaghConsonant(codepoint: number): boolean
	return (codepoint >= 0x2D31 and codepoint <= 0x2D65) or codepoint == 0x2D6F
end

const function isTagLetter(codepoint: number): boolean
	return codepoint >= 0xE0061 and codepoint <= 0xE007A
end

const function isTagDigit(codepoint: number): boolean
	return codepoint >= 0xE0030 and codepoint <= 0xE0039
end

-- unicode-width writes `state | VS16 & !VS15 & !VS1_2_3`. In Rust `&` binds tighter than `|`, so this sets the bit and
-- clears nothing; the same holds for the other two selectors.
const function setEmojiPresentation(state: number): number
	if
		bit32.btest(state, PRESENTATION_TRANSPARENT_BIT)
		or bit32.band(state, VS16_BIT + ZWJ_SEQUENCE_BIT) == ZWJ_SEQUENCE_BIT
	then
		return bit32.bor(state, VS16_BIT)
	end
	return VS16_BIT
end

const function unsetEmojiPresentation(state: number): number
	if bit32.btest(state, PRESENTATION_TRANSPARENT_BIT) then
		return bit32.band(state, bit32.bnot(VS16_BIT))
	end
	return DEFAULT
end

const function setTextPresentation(state: number): number
	if bit32.btest(state, PRESENTATION_TRANSPARENT_BIT) then
		return bit32.bor(state, VS15_BIT)
	end
	return VS15_BIT
end

const function setVs123(state: number): number
	if bit32.btest(state, PRESENTATION_TRANSPARENT_BIT) then
		return bit32.bor(state, VS1_2_3_BIT)
	end
	return VS1_2_3_BIT
end

--- What a code point above U+00A0 adds to the width, and the state it leaves, when the code points after it left the
--- state `nextState`, which is not DEFAULT. Returns nil when no sequence rule applies and the table decides.
@native
const function sequenceWidth(codepoint: number, nextState: number, cjk: boolean): (number?, number)
	local state = nextState
	if codepoint == VS16 then
		return 0, if state == EMOJI_MODIFIER then VS16_EMOJI_MODIFIER else setEmojiPresentation(state)
	elseif codepoint == VS15 then
		return 0, setTextPresentation(state)
	end
	if cjk then
		if codepoint == 0xFE00 or codepoint == 0xFE02 then
			return 0, setVs123(state)
		end
	else
		if codepoint == 0xFE01 then
			return 0, setVs123(state)
		end
	end
	if not cjk and bit32.btest(state, VS15_BIT) then
		if hasFlag(codepoint, TEXT_PRESENTATION_SEQUENCE) then
			return 1, DEFAULT
		elseif hasFlag(codepoint, ZWJ_ELEMENT) then
			-- Still wide, but no part of a ZWJ sequence (UTS #51, section 2.7.1).
			return WIDTHS[lookup(codepoint) + 1], DEFAULT
		end
		state = bit32.band(state, bit32.bnot(VS15_BIT))
	elseif bit32.btest(state, VS1_2_3_BIT) then
		-- Quotation marks with a variation selector: VS1 or VS3 picks the narrow form in CJK text, VS2 the wide one
		-- elsewhere.
		if codepoint == 0x2018 or codepoint == 0x2019 or codepoint == 0x201C or codepoint == 0x201D then
			return if cjk then 1 else 2, DEFAULT
		end
		state = bit32.band(state, bit32.bnot(VS1_2_3_BIT))
	end
	if bit32.btest(state, LIGATURE_BIT) then
		if codepoint == ZWJ then
			return 0, bit32.bor(state, LIGATURE_ZWJ_BIT)
		elseif hasFlag(codepoint, LIGATURE_TRANSPARENT) then
			return 0, state
		end
	end

	-- U+0338 COMBINING LONG SOLIDUS OVERLAY makes `<`, `=` and `>` wide in CJK mode; the caller handles those.
	if cjk then
		if state == COMBINING_LONG_SOLIDUS_OVERLAY and hasFlag(codepoint, SOLIDUS_TRANSPARENT) then
			return WIDTHS_CJK[lookup(codepoint) + 1], COMBINING_LONG_SOLIDUS_OVERLAY
		end
		if state == JOINING_GROUP_ALEF and codepoint == 0x0338 then
			return 0, SOLIDUS_OVERLAY_ALEF
		end
	end
	-- Arabic Lam-Alef ligature.
	if
		(state == JOINING_GROUP_ALEF or (cjk and state == SOLIDUS_OVERLAY_ALEF))
		and hasFlag(codepoint, JOINING_GROUP_LAM)
	then
		return 0, DEFAULT
	end
	if state == JOINING_GROUP_ALEF and hasFlag(codepoint, TRANSPARENT_ZERO_WIDTH) then
		return 0, JOINING_GROUP_ALEF
	end
	-- Hebrew Alef-ZWJ-Lamed ligature.
	if state == ZWJ_HEBREW_LETTER_LAMED and codepoint == 0x05D0 then
		return 0, DEFAULT
	end
	-- Khmer coeng signs: a subscript consonant takes no column of its own.
	if state == KHMER_COENG_ELIGIBLE_LETTER and codepoint == 0x17D2 then
		return -1, DEFAULT
	end
	-- Buginese <a, -i> ZWJ ya ligature.
	if state == ZWJ_BUGINESE_LETTER_YA and codepoint == 0x1A17 then
		return 0, BUGINESE_VOWEL_SIGN_I_ZWJ_LETTER_YA
	end
	if state == BUGINESE_VOWEL_SIGN_I_ZWJ_LETTER_YA and codepoint == 0x1A15 then
		return 0, DEFAULT
	end
	-- Tifinagh bi-consonants.
	if (state == TIFINAGH_CONSONANT or state == ZWJ_TIFINAGH_CONSONANT) and codepoint == 0x2D7F then
		return 1, TIFINAGH_JOINER_CONSONANT
	end
	if state == ZWJ_TIFINAGH_CONSONANT and isTifinaghConsonant(codepoint) then
		return 0, DEFAULT
	end
	if state == TIFINAGH_JOINER_CONSONANT and isTifinaghConsonant(codepoint) then
		return -1, DEFAULT
	end
	-- Lisu tone letter combinations.
	if state == LISU_TONE_LETTER_MYA_NA_JEU and codepoint >= 0xA4F8 and codepoint <= 0xA4FB then
		return 0, DEFAULT
	end
	-- Old Turkic Orkhon Ec-ZWJ-Orkhon I ligature.
	if state == ZWJ_OLD_TURKIC_LETTER_ORKHON_I and codepoint == 0x10C32 then
		return 0, DEFAULT
	end
	-- An emoji modifier joins its base.
	if state == EMOJI_MODIFIER and hasFlag(codepoint, EMOJI_MODIFIER_BASE) then
		return 0, EMOJI_PRESENTATION
	end
	-- Regional indicators: each is one column, so a flag is two.
	if (state == REGIONAL_INDICATOR or state == SEVERAL_REGIONAL_INDICATOR) and isRegionalIndicator(codepoint) then
		return 1, SEVERAL_REGIONAL_INDICATOR
	end
	-- ZWJ emoji sequences: the emoji before a ZWJ adds nothing.
	if
		codepoint == ZWJ
		and (
			state == EMOJI_PRESENTATION
			or state == SEVERAL_REGIONAL_INDICATOR
			or state == EVEN_REGIONAL_INDICATOR_ZWJ_PRESENTATION
			or state == ODD_REGIONAL_INDICATOR_ZWJ_PRESENTATION
			or state == EMOJI_MODIFIER
		)
	then
		return 0, ZWJ_EMOJI_PRESENTATION
	end
	if state == ZWJ_EMOJI_PRESENTATION and codepoint == 0x20E3 then
		return 0, KEYCAP_ZWJ_EMOJI_PRESENTATION
	end
	if state == VS16_ZWJ_EMOJI_PRESENTATION and hasFlag(codepoint, EMOJI_PRESENTATION_SEQUENCE) then
		return 0, EMOJI_PRESENTATION
	end
	-- unicode-width also joins a keycap base, 0-9, # or *, to a VS16 KEYCAP ZWJ sequence here. Those are ASCII, which
	-- never reaches this function, so the rule never applies and is left out.
	if isRegionalIndicator(codepoint) then
		if state == ZWJ_EMOJI_PRESENTATION then
			return 1, REGIONAL_INDICATOR_ZWJ_PRESENTATION
		end
		if state == REGIONAL_INDICATOR_ZWJ_PRESENTATION or state == ODD_REGIONAL_INDICATOR_ZWJ_PRESENTATION then
			return -1, EVEN_REGIONAL_INDICATOR_ZWJ_PRESENTATION
		end
		if state == EVEN_REGIONAL_INDICATOR_ZWJ_PRESENTATION then
			return 3, ODD_REGIONAL_INDICATOR_ZWJ_PRESENTATION
		end
	end
	if state == ZWJ_EMOJI_PRESENTATION then
		if codepoint >= 0x1F3FB and codepoint <= 0x1F3FF then
			return 0, EMOJI_MODIFIER
		end
		if codepoint == 0xE007F then
			return 0, TAG_END
		end
	end
	-- Tag sequences after a ZWJ, read from their end: up to six letters or three digits, then U+1F3F4 WAVING BLACK FLAG.
	if isTagLetter(codepoint) then
		if state == TAG_END then
			return 0, TAG_A1
		elseif state == TAG_A1 then
			return 0, TAG_A2
		elseif state == TAG_A2 then
			return 0, TAG_A3
		elseif state == TAG_A3 then
			return 0, TAG_A4
		elseif state == TAG_A4 then
			return 0, TAG_A5
		elseif state == TAG_A5 then
			return 0, TAG_A6
		end
	end
	if isTagDigit(codepoint) then
		if state == TAG_END or state == TAG_A1 or state == TAG_A2 or state == TAG_A3 or state == TAG_A4 then
			return 0, TAG_D1
		elseif state == TAG_D1 then
			return 0, TAG_D2
		elseif state == TAG_D2 then
			return 0, TAG_D3
		end
	end
	if
		codepoint == 0x1F3F4
		and (state == TAG_A3 or state == TAG_A4 or state == TAG_A5 or state == TAG_A6 or state == TAG_D3)
	then
		return 0, EMOJI_PRESENTATION
	end
	if state == ZWJ_EMOJI_PRESENTATION and INFOS[lookup(codepoint) + 1] == EMOJI_PRESENTATION then
		return 0, EMOJI_PRESENTATION
	end
	-- Kirat Rai vowel signs, which have canonically equivalent compositions.
	if state == KIRAT_RAI_VOWEL_SIGN_E then
		if codepoint == 0x16D63 or codepoint == 0x16D69 then
			return 0, DEFAULT
		elseif codepoint == 0x16D67 then
			return 0, KIRAT_RAI_VOWEL_SIGN_AI
		elseif codepoint == 0x16D68 then
			return 1, KIRAT_RAI_VOWEL_SIGN_E
		end
	elseif state == KIRAT_RAI_VOWEL_SIGN_AI and codepoint == 0x16D63 then
		return 0, DEFAULT
	end
	return nil, state
end

--- What a code point adds to the width of a string, and the state it leaves for the code point before it.
@native
const function step(codepoint: number, nextState: number, cjk: boolean): (number, number)
	local state = nextState
	-- An emoji presentation sequence: a base followed by VS16.
	if bit32.btest(state, VS16_BIT) then
		if state == VS16_EMOJI_MODIFIER and hasFlag(codepoint, EMOJI_MODIFIER_BASE) then
			-- UTS #51, section 2.4: the selector is ignored, and the modifier joins its base.
			return 0, EMOJI_PRESENTATION
		elseif hasFlag(codepoint, EMOJI_PRESENTATION_SEQUENCE) then
			return if bit32.band(state, 0xB000) == 0x9000 then 0 else 2, EMOJI_PRESENTATION
		end
		state = unsetEmojiPresentation(state)
	end
	-- VS15 does not make an emoji narrow in CJK text, but it breaks a ZWJ sequence there too (UTS #51, section 2.7.1).
	if cjk and bit32.btest(state, VS15_BIT) then
		if hasFlag(codepoint, ZWJ_ELEMENT) then
			return WIDTHS_CJK[lookup(codepoint) + 1], DEFAULT
		end
		state = bit32.band(state, bit32.bnot(VS15_BIT))
	end
	if
		cjk
		and (state == COMBINING_LONG_SOLIDUS_OVERLAY or state == SOLIDUS_OVERLAY_ALEF)
		and (codepoint == 0x3C or codepoint == 0x3D or codepoint == 0x3E)
	then
		return 2, DEFAULT
	end
	-- In a string, controls count one column each, and CR LF counts one.
	if codepoint <= 0xA0 then
		if codepoint == 0x0A then
			return 1, LINE_FEED
		elseif codepoint == 0x0D and state == LINE_FEED then
			return 0, DEFAULT
		end
		return 1, DEFAULT
	end
	if state ~= DEFAULT then
		const width, after = sequenceWidth(codepoint, state, cjk)
		if width then
			return width, after
		end
	end
	const kind = lookup(codepoint) + 1
	if cjk then
		return WIDTHS_CJK[kind], INFOS_CJK[kind]
	end
	return WIDTHS[kind], INFOS[kind]
end

--- The width of the bytes `first` to `last` of `text`, which must be valid UTF-8 that starts and ends there.
@native
const function rangeWidth(text: string, first: number, last: number, cjk: boolean): number
	local total = 0
	local state = DEFAULT
	local position = last
	while position >= first do
		local start = position
		local byte = string.byte(text, start)
		local codepoint = byte
		if byte >= 0x80 then
			while byte < 0xC0 do
				start -= 1
				byte = string.byte(text, start)
			end
			if byte < 0xE0 then
				codepoint = bit32.bor(bit32.lshift(byte - 0xC0, 6), string.byte(text, start + 1) - 0x80)
			elseif byte < 0xF0 then
				const second, third = string.byte(text, start + 1, start + 2)
				codepoint = bit32.bor(bit32.lshift(byte - 0xE0, 12), bit32.lshift(second - 0x80, 6), third - 0x80)
			else
				const second, third, fourth = string.byte(text, start + 1, start + 3)
				codepoint = bit32.bor(
					bit32.lshift(byte - 0xF0, 18),
					bit32.lshift(second - 0x80, 12),
					bit32.lshift(third - 0x80, 6),
					fourth - 0x80
				)
			end
		end
		position = start - 1
		const width, after = step(codepoint, state, cjk)
		total += width
		state = after
	end
	return total
end

const function checkUtf8(text: string)
	const length, invalidAt = utf8.len(text)
	if length == nil then
		error(`invalid UTF-8 at byte {invalidAt}`, 3)
	end
end

--- The width of a string.
@native
const function stringWidth(text: string, cjk: boolean): number
	const length = #text
	const codepoints, invalidAt = utf8.len(text)
	if codepoints == nil then
		error(`invalid UTF-8 at byte {invalidAt}`, 3)
	end
	-- ASCII: one column a byte, except that CR LF is one.
	if codepoints == length then
		local position = string.find(text, "\r\n", 1, true)
		if position == nil then
			return length
		end
		local crlfCount = 0
		while position do
			crlfCount += 1
			position = string.find(text, "\r\n", position + 2, true)
		end
		return length - crlfCount
	end
	return rangeWidth(text, 1, length, cjk)
end

return table.freeze({
	lookup = lookup,
	codepointWidth = codepointWidth,
	stringWidth = stringWidth,
	rangeWidth = rangeWidth,
	checkUtf8 = checkUtf8,
})

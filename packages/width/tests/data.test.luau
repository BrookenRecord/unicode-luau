--- Every column of the width table against the Unicode files, for every code point, through a reading of the files that
--- shares nothing with the generator.

const test = require("@std/test")

const rangeTable = require("@unicode-core").rangeTable
const states = require("@unicode-width/states")
const unicodeData = require("./unicodeData")
const width = require("@unicode-width")
const widthData = require("@unicode-width/generated/width-data")

const core = unicodeData.values("DerivedCoreProperties.txt", "Default_Ignorable_Code_Point")
const graphemeExtend = unicodeData.values("DerivedCoreProperties.txt", "Grapheme_Extend")
const syllable = unicodeData.values("HangulSyllableType.txt")
const graphemeBreak = unicodeData.values("auxiliary/GraphemeBreakProperty.txt")
const concatenationMark = unicodeData.values("PropList.txt", "Prepended_Concatenation_Mark")
const regionalIndicator = unicodeData.values("PropList.txt", "Regional_Indicator")
const generalCategory = unicodeData.values("extracted/DerivedGeneralCategory.txt")
const combiningClass = unicodeData.values("extracted/DerivedCombiningClass.txt")
const eastAsianWidth = unicodeData.values("EastAsianWidth.txt")
const lineBreak = unicodeData.values("LineBreak.txt")
const joiningGroup = unicodeData.values("extracted/DerivedJoiningGroup.txt")
const joiningType = unicodeData.values("extracted/DerivedJoiningType.txt")
const emoji = unicodeData.values("emoji/emoji-data.txt", "Emoji")
const emojiPresentation = unicodeData.values("emoji/emoji-data.txt", "Emoji_Presentation")
const emojiModifier = unicodeData.values("emoji/emoji-data.txt", "Emoji_Modifier")
const emojiModifierBase = unicodeData.values("emoji/emoji-data.txt", "Emoji_Modifier_Base")

--- The canonical decomposition of each code point that has one.
const decompositions: { [number]: { number } } = {}
for _, line in unicodeData.lines("UnicodeData.txt") do
	const fields = string.split(line.text, ";")
	if fields[6] ~= "" and string.sub(fields[6], 1, 1) ~= "<" then
		const parts: { number } = {}
		for part in string.gmatch(fields[6], "%x+") do
			table.insert(parts, tonumber(part, 16) or 0)
		end
		decompositions[tonumber(fields[1], 16) or 0] = parts
	end
end

--- The code points that start a variation sequence with `selector`.
const function variationBases(selector: string): { [number]: boolean }
	const bases: { [number]: boolean } = {}
	for _, line in unicodeData.lines("emoji/emoji-variation-sequences.txt") do
		if const base = string.match(line.text, `^(%x+) {selector}%s*;`) then
			bases[tonumber(base, 16) or 0] = true
		end
	end
	return bases
end

const emojiStyle, textStyle = variationBases("FE0F"), variationBases("FE0E")

const function has(values: { [number]: string }, codepoint: number, value: string): boolean
	return values[codepoint] == value
end

--- Code points whose width the rules name: the prepended marks without a column of their own, U+A8FA DEVANAGARI CARET,
--- and those that stay visible although their properties would hide them.
const NAMED_ZERO: { [number]: boolean } =
	{ [0x605] = true, [0x70F] = true, [0x890] = true, [0x891] = true, [0x8E2] = true, [0xA8FA] = true }
const NAMED_VISIBLE: { [number]: boolean } = { [0x115F] = true, [0x2D7F] = true, [0xFF9E] = true, [0xFF9F] = true }

const function isZero(codepoint: number): boolean
	if NAMED_VISIBLE[codepoint] then
		return false
	end
	return NAMED_ZERO[codepoint] == true
		or has(core, codepoint, "Default_Ignorable_Code_Point")
		or has(graphemeExtend, codepoint, "Grapheme_Extend")
		or has(syllable, codepoint, "V")
		or has(syllable, codepoint, "T")
		or (
			has(graphemeBreak, codepoint, "Prepend")
			and not has(concatenationMark, codepoint, "Prepended_Concatenation_Mark")
		)
end

const function isAmbiguous(codepoint: number): boolean
	-- U+0387 GREEK ANO TELEIA is canonically equivalent to U+00B7 MIDDLE DOT.
	if codepoint == 0x387 then
		return true
	end
	const parts = decompositions[codepoint]
	if parts and #parts == 2 and parts[2] == 0x338 and isAmbiguous(parts[1]) then
		return true
	end
	const category = generalCategory[codepoint]
	if string.sub(category, 1, 1) == "L" or category == "Sk" then
		return false
	end
	return has(eastAsianWidth, codepoint, "A") or has(lineBreak, codepoint, "AI")
end

const function expectedWidth(codepoint: number, cjk: boolean): number?
	if has(generalCategory, codepoint, "Cc") then
		return nil
	elseif codepoint == 0x17D8 then
		return 3
	elseif has(regionalIndicator, codepoint, "Regional_Indicator") then
		return 1
	elseif
		codepoint == 0x17A4
		or has(emojiPresentation, codepoint, "Emoji_Presentation")
		or has(emojiModifier, codepoint, "Emoji_Modifier")
	then
		return 2
	elseif isZero(codepoint) then
		return 0
	elseif has(eastAsianWidth, codepoint, "W") or has(eastAsianWidth, codepoint, "F") then
		return 2
	end
	return if cjk and isAmbiguous(codepoint) then 2 else 1
end

--- Default ignorable marks, and ZWJ.
const function isLigatureTransparent(codepoint: number): boolean
	return codepoint == 0x200D
		or (
			has(core, codepoint, "Default_Ignorable_Code_Point")
			and string.sub(generalCategory[codepoint], 1, 1) == "M"
		)
end

--- A mark that does not interact with U+0338, or a code point that decomposes to only such marks.
const function isSolidusTransparent(codepoint: number): boolean
	if isLigatureTransparent(codepoint) or (tonumber(combiningClass[codepoint]) or 0) > 1 then
		return true
	end
	const parts = decompositions[codepoint]
	if parts == nil then
		return false
	end
	for _, part in parts do
		if not isSolidusTransparent(part) then
			return false
		end
	end
	return true
end

const EXPECTED_FLAGS: { [string]: (codepoint: number) -> boolean } = {
	EMOJI_PRESENTATION_SEQUENCE = function(codepoint)
		return emojiStyle[codepoint] == true
	end,
	TEXT_PRESENTATION_SEQUENCE = function(codepoint)
		return textStyle[codepoint] == true
			and has(emojiPresentation, codepoint, "Emoji_Presentation")
			and not (codepoint >= 0x1F200 and codepoint <= 0x1F2FF)
	end,
	EMOJI_MODIFIER_BASE = function(codepoint)
		return has(emojiModifierBase, codepoint, "Emoji_Modifier_Base")
	end,
	JOINING_GROUP_LAM = function(codepoint)
		return has(joiningGroup, codepoint, "Lam")
	end,
	TRANSPARENT_ZERO_WIDTH = function(codepoint)
		return has(joiningType, codepoint, "T") and expectedWidth(codepoint, false) == 0
	end,
	LIGATURE_TRANSPARENT = isLigatureTransparent,
	SOLIDUS_TRANSPARENT = isSolidusTransparent,
	ZWJ_ELEMENT = function(codepoint)
		return has(emoji, codepoint, "Emoji")
			and not has(emojiModifier, codepoint, "Emoji_Modifier")
			and not has(regionalIndicator, codepoint, "Regional_Indicator")
	end,
}

--- The kind of a code point, an index into the arrays of `width-data.luau`.
const function kindOf(codepoint: number): number
	return rangeTable.lookupCategory(widthData.rangeData, codepoint) + 1
end

test.suite("WidthData", function(suite)
	suite:case("codepointWidth", function(assert)
		for _, cjk in { false, true } do
			const lookup = if cjk then width.codepointWidthCjk else width.codepointWidth
			const difference = unicodeData.firstDifference(lookup, function(codepoint)
				return expectedWidth(codepoint, cjk)
			end)
			assert.eq(difference, nil)
		end
	end)

	const bits: { [string]: number } = states.flags :: { [string]: number }
	for name, bit in bits do
		const expected = EXPECTED_FLAGS[name] or error(`no expectation for the flag {name}`)
		suite:case(name, function(assert)
			const difference = unicodeData.firstDifference(function(codepoint)
				return bit32.btest(widthData.flags[kindOf(codepoint)], bit)
			end, expected)
			assert.eq(difference, nil)
		end)
	end

	-- The Arabic letters that join a lam before them, by the state that they start.
	suite:case("alef", function(assert)
		for _, infos in { widthData.infos, widthData.infosCjk } do
			const difference = unicodeData.firstDifference(function(codepoint)
				return infos[kindOf(codepoint)] == states.states.JOINING_GROUP_ALEF
			end, function(codepoint)
				return has(joiningGroup, codepoint, "Alef")
			end)
			assert.eq(difference, nil)
		end
	end)
end)

test.suite("LetterRanges", function(suite)
	const LIMIT = 0x10FFFF

	const function isSurrogate(codepoint: number): boolean
		return codepoint >= 0xD800 and codepoint <= 0xDFFF
	end

	--- The code points that take no column of their own between `before` and `after`, as ranges.
	const function joining(before: string, after: string): string
		const alone = width.width(before .. after)
		const found: { string } = {}
		local from: number? = nil
		for codepoint = 0xA1, LIMIT + 1 do
			const joins = codepoint <= LIMIT
				and not isSurrogate(codepoint)
				and (width.codepointWidth(codepoint) or 1) > 0
				and width.width(before .. utf8.char(codepoint) .. after) <= alone
			if joins and from == nil then
				from = codepoint
			elseif not joins and from then
				table.insert(found, string.format("%04X-%04X", from, codepoint - 1))
				from = nil
			end
		end
		return table.concat(found, " ")
	end

	-- The ranges of the crate's rules. The fuzzer sweeps every code point through both.
	suite:case("lisuTones", function(assert)
		assert.eq(joining("", "\u{A4FC}"), "A4F8-A4FB")
		assert.eq(joining("", "\u{A4FD}"), "A4F8-A4FB")
	end)

	suite:case("tifinaghConsonants", function(assert)
		assert.eq(joining("", "\u{200D}\u{2D31}"), "2D31-2D65 2D6F-2D6F")
	end)
end)

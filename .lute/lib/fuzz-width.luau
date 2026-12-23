--- The width fuzzer, compared with Rust's unicode-width crate (`fuzz/width-rust`), whose rules the package follows but
--- for the differences that `packages/width/README.md` lists. `forReference` has those.
---
--- The results are the text's width, its width in CJK mode, and the width of each code point as `width/cjk`, separated by
--- spaces, with `-` for a control character. The width of code points on their own is that of the code points sent to
--- the crate; `packages/width/tests/data.test.luau` has the others.

const config = require("./config")
const fs = require("@std/fs")
const inputs = require("./fuzz-inputs")
const width = require("@unicode-width")

--- Texts that the rules single out, written out so that every run includes them.
const CORPUS = {
	"",
	"a\r\nb\r\r\n\n\t\0\u{7F}\u{85}\u{A0}",
	"\u{1F469}\u{200D}\u{1F469}\u{200D}\u{1F467}\u{200D}\u{1F466} \u{1F44B}\u{1F3FD} \u{1F468}\u{1F3FB}\u{200D}\u{1F4BB}",
	"\u{1F1EF}\u{1F1F5}\u{1F1FA}\u{1F1F8}\u{1F1E6} \u{1F1E6}\u{200D}\u{1F1E7}\u{1F1E8}\u{200D}\u{1F1E9}",
	"1\u{FE0F}\u{20E3} #\u{FE0F}\u{20E3} \u{2764}\u{FE0F} \u{231A}\u{FE0E} \u{1F1E6}\u{FE0E} \u{1F202}\u{FE0E}",
	"\u{1F3F4}\u{E0067}\u{E0062}\u{E0073}\u{E0063}\u{E0074}\u{E007F} \u{1F3F4}\u{E0075}\u{E0073}\u{E0031}\u{E0032}\u{E0033}\u{E007F}\u{200D}\u{1F308}",
	"\u{0644}\u{0627} \u{0644}\u{064B}\u{0627} \u{05D0}\u{200D}\u{05DC} \u{1780}\u{17D2}\u{1780}",
	"\u{1A10}\u{200D}\u{1A17}\u{1A15} \u{2D31}\u{2D7F}\u{2D31} \u{2D31}\u{200D}\u{2D31} \u{A4FC}\u{A4F8}",
	"\u{10C03}\u{200D}\u{10C32} \u{16D63}\u{16D67}\u{16D67} \u{16D68}\u{16D68}",
	"<\u{0338} =\u{0301}\u{0338} \u{0627}\u{0338}\u{0644} \u{2018}\u{FE00} \u{2019}\u{FE01} \u{201C}\u{FE02}",
	"\u{261D}\u{FE0F}\u{1F3FB} \u{1F469}\u{200D}\u{1F4BB}\u{FE0E} \u{1F469}\u{200D}\u{1F21A}\u{FE0E} \u{FF76}\u{FF9E} =\u{1011B}\u{338}",
	"\u{1100}\u{1161}\u{11A8} \u{115F}\u{1160} \u{0915}\u{094D}\u{0937} \u{17A4} \u{17D8} \u{A1} \u{3000}",
}

--- Code points that the state machine names, and some of each width.
const EXTRAS = {
	0x000A,
	0x000D,
	0x0023,
	0x0031,
	0x003C,
	0x003D,
	0x0041,
	0x00A1,
	0x0301,
	0x0338,
	0x034F,
	0x05D0,
	0x05DC,
	0x0627,
	0x0644,
	0x064B,
	0x1780,
	0x17D2,
	0x1A10,
	0x1A15,
	0x1A17,
	0x200D,
	0x2018,
	0x201C,
	0x20E3,
	0x231A,
	0x261D,
	0x2764,
	0x2D31,
	0x2D7F,
	0x4E00,
	0xA4F8,
	0xA4FC,
	0xFE00,
	0xFE01,
	0xFE02,
	0xFE0E,
	0xFE0F,
	0xFF76,
	0xFF9E,
	0x1011B,
	0x10C03,
	0x10C32,
	0x16D63,
	0x16D67,
	0x16D68,
	0x16D69,
	0x1F1E6,
	0x1F1E7,
	0x1F21A,
	0x1F3F4,
	0x1F3FB,
	0x1F468,
	0x1F600,
	0xE0030,
	0xE0061,
	0xE007F,
}

--- Around the code point: what the state machine joins with the code points on either side of it.
const CONTEXTS = {
	{ "a", "a" },
	{ "", "\u{FE0F}" },
	{ "", "\u{FE0E}" },
	{ "", "\u{1F3FB}" },
	{ "", "\u{FE0F}\u{1F3FB}" },
	{ "\u{1F469}\u{200D}", "\u{FE0E}" },
	{ "=", "\u{0338}" },
	{ "\u{1F469}\u{200D}", "\u{200D}\u{1F469}" },
	{ "", "\u{0338}" },
	{ "\u{0644}", "\u{0627}" },
	{ "", "\u{0627}" },
	{ "\u{0644}", "" },
	{ "\u{1F1E6}", "\u{1F1E6}" },
	{ "\u{5D0}\u{200D}", "\u{200D}\u{5DC}" },
	{ "\u{17D2}", "\u{2D7F}\u{2D31}" },
	{ "\u{A4F8}", "" },
	{ "", "\u{A4FC}" },
	{ "", "\u{200D}\u{2D31}" },
}

--- The code points that start a sequence with `selector` in `emoji-variation-sequences.txt`.
const function variationBases(selector: string): { [number]: boolean }
	const bases: { [number]: boolean } = {}
	const data = fs.readFileToString(`{config.UNICODE_DATA_DIR}/emoji/emoji-variation-sequences.txt`)
	for base in string.gmatch(data, `(%x+) {selector} *;`) do
		bases[tonumber(base, 16) or 0] = true
	end
	return bases
end

--- The crate's script reads decompositions with a regular expression that also matches the numeric value of these.
const NUMBERS_READ_AS_DECOMPOSITIONS = {
	[0x1011B] = true,
	[0x1016B] = true,
	[0x102F5] = true,
	[0x109D4] = true,
	[0x10E74] = true,
	[0x1EC85] = true,
	[0x1ED15] = true,
}

--- Returns the text for which the crate gives the widths that the package should give for `text`. The crate itself stays
--- as it is, and its answer is compared in full. The differences:
---
--- - One VS16 between an emoji modifier base and a modifier does not count (UTS #51, section 2.4). It is left out.
--- - VS15 on an element of an emoji ZWJ sequence breaks the sequence (UTS #51, section 2.7.1). The ZWJ is left out.
--- - The numbers above have no decomposition. U+1011C is a number that the crate does not misread.
--- - U+FF9E and U+FF9F take a column, as U+FF71 HALFWIDTH KATAKANA LETTER A does.
const function newForReference(): (text: string) -> string
	const modifierBase = inputs.readValues("emoji/emoji-data.txt", "Emoji_Modifier_Base")
	const modifier = inputs.readValues("emoji/emoji-data.txt", "Emoji_Modifier")
	const emoji = inputs.readValues("emoji/emoji-data.txt", "Emoji")
	const regionalIndicator = inputs.readValues("PropList.txt", "Regional_Indicator")
	const function isElement(codepoint: number?): boolean
		return codepoint ~= nil
			and emoji[codepoint] == "Emoji"
			and modifier[codepoint] ~= "Emoji_Modifier"
			and regionalIndicator[codepoint] ~= "Regional_Indicator"
	end
	return function(text: string): string
		if not string.find(text, "[\xEF\xF0]") then
			return text
		end
		const from: { number } = {}
		for _, codepoint in utf8.codes(text) do
			table.insert(from, codepoint)
		end
		const to: { number } = {}
		for index, codepoint in from do
			const before, after = from[index - 1], from[index + 1]
			if
				codepoint == 0xFE0F
				and modifierBase[before] == "Emoji_Modifier_Base"
				and modifier[after] == "Emoji_Modifier"
			then
				continue
			end
			if codepoint == 0xFE0E and isElement(before) then
				-- `to` ends with the base, and any ZWJ before it.
				const base = table.remove(to) :: number
				while to[#to] == 0x200D do
					table.remove(to)
				end
				table.insert(to, base)
			end
			if codepoint == 0xFF9E or codepoint == 0xFF9F then
				table.insert(to, 0xFF71)
			else
				table.insert(to, if NUMBERS_READ_AS_DECOMPOSITIONS[codepoint] then 0x1011C else codepoint)
			end
		end
		return utf8.char(table.unpack(to))
	end
end

const forReference = newForReference()

--- The properties that decide the width of a code point and what it does to its neighbors.
const function kinds(): (codepoint: number) -> string
	const eastAsianWidth = inputs.readValues("EastAsianWidth.txt")
	const lineBreak = inputs.readValues("LineBreak.txt")
	const generalCategory = inputs.readValues("extracted/DerivedGeneralCategory.txt")
	const combiningClass = inputs.readValues("extracted/DerivedCombiningClass.txt")
	const syllable = inputs.readValues("HangulSyllableType.txt")
	const grapheme = inputs.readValues("auxiliary/GraphemeBreakProperty.txt")
	const joiningGroup = inputs.readValues("extracted/DerivedJoiningGroup.txt")
	const joiningType = inputs.readValues("extracted/DerivedJoiningType.txt")
	const binary: { { [number]: string } } = {}
	for _, property in { "Default_Ignorable_Code_Point", "Grapheme_Extend" } do
		table.insert(binary, inputs.readValues("DerivedCoreProperties.txt", property))
	end
	for _, property in { "Emoji_Presentation", "Emoji_Modifier", "Emoji_Modifier_Base" } do
		table.insert(binary, inputs.readValues("emoji/emoji-data.txt", property))
	end
	for _, property in { "Prepended_Concatenation_Mark", "Regional_Indicator" } do
		table.insert(binary, inputs.readValues("PropList.txt", property))
	end
	const emojiStyle, textStyle = variationBases("FE0F"), variationBases("FE0E")
	const NARROW_WHEN_AMBIGUOUS = { Lu = true, Ll = true, Lt = true, Lm = true, Lo = true, Sk = true }
	const WIDE = { W = true, F = true }
	return function(codepoint: number): string
		const parts: { string } = {}
		const function add(condition: boolean, name: string)
			if condition then
				table.insert(parts, name)
			end
		end
		const width, category, class =
			eastAsianWidth[codepoint], generalCategory[codepoint], tonumber(combiningClass[codepoint]) or 0
		add(WIDE[width] == true, "wide")
		add(width == "A" or lineBreak[codepoint] == "AI", "ambiguous")
		add(NARROW_WHEN_AMBIGUOUS[category] == true, "letter")
		add(category == "Cc", "control")
		add(string.sub(category, 1, 1) == "M", "mark")
		add(class > 0, if class > 1 then "reordered" else "overlay")
		add(syllable[codepoint] == "V" or syllable[codepoint] == "T", "jamo")
		add(grapheme[codepoint] == "Prepend", "prepend")
		add(joiningGroup[codepoint] == "Alef", "alef")
		add(joiningGroup[codepoint] == "Lam", "lam")
		add(joiningType[codepoint] == "T", "transparent")
		add(emojiStyle[codepoint] == true, "emoji style")
		add(textStyle[codepoint] == true, "text style")
		for _, values in binary do
			if const value = values[codepoint] then
				add(value ~= "No", value)
			end
		end
		return table.concat(parts, " ")
	end
end

const function source(): inputs.Source
	const kindOf = kinds()
	return {
		corpus = CORPUS,
		kindOf = kindOf,
		pool = inputs.representatives(kindOf, EXTRAS),
		sweep = inputs.inContexts(CONTEXTS, "\n"),
	}
end

const function codepointWidth(value: number?): string
	return if value == nil then "-" else tostring(value)
end

const function describe(text: string): { string }
	const parts: { string } = {}
	for _, codepoint in utf8.codes(forReference(text)) do
		const narrow = codepointWidth(width.codepointWidth(codepoint))
		table.insert(parts, `{narrow}/{codepointWidth(width.codepointWidthCjk(codepoint))}`)
	end
	return { tostring(width.width(text)), tostring(width.widthCjk(text)), table.concat(parts, " ") }
end

return table.freeze({
	source = source,
	describe = describe,
	forReference = forReference,
})

--- Writes the data of the width package: `packages/width/src/generated/width-data.luau`.
---
--- The rules are those of Rust's unicode-width crate, version 0.2.2 (its `scripts/unicode.py`), but for the differences
--- that `packages/width/README.md` lists. Each code point gets a width and a state for the string machine outside CJK mode and in
--- it, and a set of flags (see `packages/width/src/states.luau`). Each distinct combination of these is a kind; the
--- range table maps code points to kinds, and small arrays map kinds to the rest. Kind 0 is the default: one column,
--- no state, no flags.

const fs = require("@std/fs")
const parseUcd = require("./parse-ucd")
const ucdValues = require("./ucd-values")
const widthStates = require("@unicode-width/states")

export type Reader = (relativePath: string) -> string

const MAX_CODEPOINT = ucdValues.MAX_CODEPOINT

const states = widthStates.states
const flags = widthStates.flags

--- Decomposition_Type and Decomposition_Mapping in UnicodeData.txt.
const DECOMPOSITION_FIELD = 6

--- East_Asian_Width, resolved as unicode-width resolves it.
const NARROW = 1
const WIDE = 2
const AMBIGUOUS = 3

--- Calls `action` for every code point that the file gives `value` in its first field. Like unicode-width, this ignores
--- `@missing` lines.
const function forEach(file: parseUcd.File, value: string, action: (codepoint: number) -> ())
	for _, entry in file.entries do
		if entry.fields[1] == value then
			for codepoint = entry.from, entry.to do
				action(codepoint)
			end
		end
	end
end

--- A set of code points, at index `codepoint + 1`.
const function newSet(): { boolean }
	return table.create(MAX_CODEPOINT + 1, false)
end

const function setOf(file: parseUcd.File, value: string): { boolean }
	const set = newSet()
	forEach(file, value, function(codepoint)
		set[codepoint + 1] = true
	end)
	return set
end

--- The fields of each line of UnicodeData.txt, split at semicolons.
const function unicodeDataLines(data: string): { { string } }
	const lines: { { string } } = {}
	for line in string.gmatch(data, "[^\n]+") do
		const fields: { string } = {}
		for field in string.gmatch(`{line};`, "([^;]*);") do
			table.insert(fields, field)
		end
		table.insert(lines, fields)
	end
	return lines
end

--- The code points that start a variation sequence with `selector` of the given style in emoji-variation-sequences.txt.
const function variationSequenceStarts(data: string, selector: string, style: string): { boolean }
	const set = newSet()
	for line in string.gmatch(data, "[^\n]+") do
		const base = string.match(line, `^(%x+)%s+{selector}%s*;%s*{style}`)
		if base then
			set[(tonumber(base, 16) :: number) + 1] = true
		end
	end
	return set
end

type Mode = {
	widths: { number },
	infos: { number },
}

--- Writes the data module into `generatedDirectory` and returns its path.
const function generate(read: Reader, generatedDirectory: string): string
	const derivedCore = parseUcd.parse(read("DerivedCoreProperties.txt"))
	const generalCategory = parseUcd.parse(read("extracted/DerivedGeneralCategory.txt"))
	const emojiData = parseUcd.parse(read("emoji/emoji-data.txt"))
	const propList = parseUcd.parse(read("PropList.txt"))
	const joiningGroup = parseUcd.parse(read("extracted/DerivedJoiningGroup.txt"))
	const unicodeData = unicodeDataLines(read("UnicodeData.txt"))

	-- East_Asian_Width. Code points the file does not list are narrow.
	const eastAsian = table.create(MAX_CODEPOINT + 1, NARROW)
	const EAST_ASIAN_CODES: { [string]: number } =
		{ N = NARROW, Na = NARROW, H = NARROW, W = WIDE, F = WIDE, A = AMBIGUOUS }
	for _, entry in parseUcd.parse(read("EastAsianWidth.txt")).entries do
		const width = EAST_ASIAN_CODES[entry.fields[1]]
		if width == nil then
			error(`EastAsianWidth.txt gives the unknown value {entry.fields[1]}`, 0)
		end
		ucdValues.fill(eastAsian, entry.from, entry.to, width)
	end
	-- Line_Break=AI is ambiguous.
	forEach(parseUcd.parse(read("LineBreak.txt")), "AI", function(codepoint)
		eastAsian[codepoint + 1] = AMBIGUOUS
	end)
	-- Ambiguous letters and modifier symbols are narrow.
	for _, category in { "Lu", "Ll", "Lt", "Lm", "Lo", "Sk" } do
		forEach(generalCategory, category, function(codepoint)
			if eastAsian[codepoint + 1] == AMBIGUOUS then
				eastAsian[codepoint + 1] = NARROW
			end
		end)
	end
	-- GREEK ANO TELEIA is canonically equivalent to U+00B7 MIDDLE DOT.
	eastAsian[0x0387 + 1] = AMBIGUOUS
	-- A symbol with a stroke is as ambiguous as the symbol it decomposes to.
	for _, fields in unicodeData do
		if const digits = string.match(fields[DECOMPOSITION_FIELD], "^(%x+) 0338$") then
			const base = tonumber(digits, 16) :: number
			if eastAsian[base + 1] == AMBIGUOUS then
				eastAsian[(tonumber(fields[1], 16) :: number) + 1] = AMBIGUOUS
			end
		end
	end

	-- Zero width: Default_Ignorable_Code_Point, Grapheme_Extend, Hangul vowel and trailing jamo, and Prepend except
	-- Prepended_Concatenation_Mark.
	const zero = setOf(derivedCore, "Default_Ignorable_Code_Point")
	forEach(derivedCore, "Grapheme_Extend", function(codepoint)
		zero[codepoint + 1] = true
	end)
	const hangul = parseUcd.parse(read("HangulSyllableType.txt"))
	for _, value in { "V", "T" } do
		forEach(hangul, value, function(codepoint)
			zero[codepoint + 1] = true
		end)
	end
	-- Prepended_Concatenation_Marks that are zero width: the Syriac abbreviation mark and some Arabic ones.
	for _, codepoint in { 0x070F, 0x0605, 0x0890, 0x0891, 0x08E2 } do
		zero[codepoint + 1] = true
	end
	const prepend = setOf(parseUcd.parse(read("auxiliary/GraphemeBreakProperty.txt")), "Prepend")
	forEach(propList, "Prepended_Concatenation_Mark", function(codepoint)
		prepend[codepoint + 1] = false
	end)
	for codepoint = 0, MAX_CODEPOINT do
		if prepend[codepoint + 1] then
			zero[codepoint + 1] = true
		end
	end
	-- HANGUL CHOSEONG FILLER combines with vowel and trailing jamo into a wide syllable.
	zero[0x115F + 1] = false
	-- TIFINAGH CONSONANT JOINER is invisible only between two consonants.
	zero[0x2D7F + 1] = false
	-- HALFWIDTH KATAKANA VOICED SOUND MARK and its semi-voiced companion have a column of their own. They are in
	-- Grapheme_Extend, but are letters of East_Asian_Width H, which stands for one half-width column (UAX #11).
	zero[0xFF9E + 1] = false
	zero[0xFF9F + 1] = false
	-- DEVANAGARI CARET.
	zero[0xA8FA + 1] = true

	-- The width and state of each code point, outside CJK mode and in it.
	const narrow: Mode = { widths = table.create(MAX_CODEPOINT + 1, 1), infos = table.create(MAX_CODEPOINT + 1, 0) }
	const cjk: Mode = { widths = table.create(MAX_CODEPOINT + 1, 1), infos = table.create(MAX_CODEPOINT + 1, 0) }
	for codepoint = 0, MAX_CODEPOINT do
		const index = codepoint + 1
		if zero[index] then
			narrow.widths[index] = 0
			cjk.widths[index] = 0
		else
			const width = eastAsian[index]
			narrow.widths[index] = if width == WIDE then 2 else 1
			cjk.widths[index] = if width == NARROW then 1 else 2
		end
	end

	const function assign(mode: Mode, codepoint: number, width: number, info: number)
		mode.widths[codepoint + 1] = width
		mode.infos[codepoint + 1] = info
	end
	const function assignBoth(codepoint: number, width: number, info: number)
		assign(narrow, codepoint, width, info)
		assign(cjk, codepoint, width, info)
	end
	const function assignRange(from: number, to: number, width: number, info: number)
		for codepoint = from, to do
			assignBoth(codepoint, width, info)
		end
	end

	-- In this order: later assignments win, as in unicode-width.
	assignBoth(0x000A, 1, states.LINE_FEED)
	assignBoth(0x05DC, 1, states.HEBREW_LETTER_LAMED)
	forEach(joiningGroup, "Alef", function(codepoint)
		assignBoth(codepoint, 1, states.JOINING_GROUP_ALEF)
	end)
	const KHMER = states.KHMER_COENG_ELIGIBLE_LETTER
	assignRange(0x1780, 0x1782, 1, KHMER)
	assignRange(0x1784, 0x1787, 1, KHMER)
	assignRange(0x1789, 0x178C, 1, KHMER)
	assignRange(0x178E, 0x1793, 1, KHMER)
	assignRange(0x1795, 0x1798, 1, KHMER)
	assignRange(0x179B, 0x179D, 1, KHMER)
	for _, codepoint in { 0x17A0, 0x17A2, 0x17A7, 0x17AB, 0x17AC, 0x17AF } do
		assignBoth(codepoint, 1, KHMER)
	end
	assignBoth(0x17A4, 2, states.DEFAULT)
	assignBoth(0x17D8, 3, states.DEFAULT)
	assignBoth(0x1A10, 1, states.BUGINESE_LETTER_YA)
	assignRange(0x2D31, 0x2D65, 1, states.TIFINAGH_CONSONANT)
	assignBoth(0x2D6F, 1, states.TIFINAGH_CONSONANT)
	assignBoth(0xA4FC, 1, states.LISU_TONE_LETTER_MYA_NA_JEU)
	assignBoth(0xA4FD, 1, states.LISU_TONE_LETTER_MYA_NA_JEU)
	assignBoth(0xFE0F, 0, states.VARIATION_SELECTOR_16)
	assignBoth(0x10C03, 1, states.OLD_TURKIC_LETTER_ORKHON_I)
	assignBoth(0x16D67, 1, states.KIRAT_RAI_VOWEL_SIGN_E)
	assignBoth(0x16D68, 1, states.KIRAT_RAI_VOWEL_SIGN_AI)
	forEach(emojiData, "Emoji_Presentation", function(codepoint)
		assignBoth(codepoint, 2, states.EMOJI_PRESENTATION)
	end)
	forEach(emojiData, "Emoji_Modifier", function(codepoint)
		assignBoth(codepoint, 2, states.EMOJI_MODIFIER)
	end)
	forEach(propList, "Regional_Indicator", function(codepoint)
		assignBoth(codepoint, 1, states.REGIONAL_INDICATOR)
	end)
	-- CJK mode only.
	assign(cjk, 0x0338, 0, states.COMBINING_LONG_SOLIDUS_OVERLAY)
	assign(cjk, 0xFE00, 0, states.VARIATION_SELECTOR_1_2_OR_3)
	assign(cjk, 0xFE02, 0, states.VARIATION_SELECTOR_1_2_OR_3)
	assignBoth(0xFE0E, 0, states.VARIATION_SELECTOR_15)
	-- Outside CJK mode only.
	assign(narrow, 0xFE01, 0, states.VARIATION_SELECTOR_1_2_OR_3)

	-- The flags.
	const flagValues = ucdValues.newValues()
	const function flag(codepoint: number, bit: number)
		flagValues[codepoint + 1] = bit32.bor(flagValues[codepoint + 1], bit)
	end

	const sequences = read("emoji/emoji-variation-sequences.txt")
	const emojiStyle = variationSequenceStarts(sequences, "FE0F", "emoji style")
	const textStyle = variationSequenceStarts(sequences, "FE0E", "text style")
	const emojiPresentation = setOf(emojiData, "Emoji_Presentation")
	for codepoint = 0, MAX_CODEPOINT do
		if emojiStyle[codepoint + 1] then
			flag(codepoint, flags.EMOJI_PRESENTATION_SEQUENCE)
		end
		-- The Enclosed Ideographic Supplement stays wide in text presentation.
		if
			textStyle[codepoint + 1]
			and emojiPresentation[codepoint + 1]
			and not (codepoint >= 0x1F200 and codepoint <= 0x1F2FF)
		then
			flag(codepoint, flags.TEXT_PRESENTATION_SEQUENCE)
		end
	end
	const modifiers, regionalIndicators = setOf(emojiData, "Emoji_Modifier"), setOf(propList, "Regional_Indicator")
	forEach(emojiData, "Emoji", function(codepoint)
		if not modifiers[codepoint + 1] and not regionalIndicators[codepoint + 1] then
			flag(codepoint, flags.ZWJ_ELEMENT)
		end
	end)
	forEach(emojiData, "Emoji_Modifier_Base", function(codepoint)
		flag(codepoint, flags.EMOJI_MODIFIER_BASE)
	end)
	forEach(joiningGroup, "Lam", function(codepoint)
		flag(codepoint, flags.JOINING_GROUP_LAM)
	end)
	forEach(parseUcd.parse(read("extracted/DerivedJoiningType.txt")), "T", function(codepoint)
		if narrow.widths[codepoint + 1] == 0 then
			flag(codepoint, flags.TRANSPARENT_ZERO_WIDTH)
		end
	end)

	-- Ligature-transparent: default-ignorable combining marks, and ZWJ.
	const combining = newSet()
	for _, category in { "Mc", "Mn", "Me" } do
		forEach(generalCategory, category, function(codepoint)
			combining[codepoint + 1] = true
		end)
	end
	const defaultIgnorable = setOf(derivedCore, "Default_Ignorable_Code_Point")
	const ligatureTransparent = newSet()
	for codepoint = 0, MAX_CODEPOINT do
		ligatureTransparent[codepoint + 1] = defaultIgnorable[codepoint + 1] and combining[codepoint + 1]
	end
	ligatureTransparent[0x200D + 1] = true

	-- Solidus-transparent: ligature-transparent, Canonical_Combining_Class above 1, and what decomposes, recursively, to
	-- only such code points.
	const solidusTransparent = table.clone(ligatureTransparent)
	for _, entry in parseUcd.parse(read("extracted/DerivedCombiningClass.txt")).entries do
		if (tonumber(entry.fields[1]) :: number) >= 2 then
			for codepoint = entry.from, entry.to do
				solidusTransparent[codepoint + 1] = true
			end
		end
	end
	const decompositions: { { composed: number, parts: { number } } } = {}
	for _, fields in unicodeData do
		-- A compatibility decomposition starts with a tag in angle brackets.
		const decomposition = fields[DECOMPOSITION_FIELD]
		if string.match(decomposition, "^[%x ]+$") then
			const parts: { number } = {}
			for part in string.gmatch(decomposition, "%x+") do
				table.insert(parts, tonumber(part, 16) :: number)
			end
			table.insert(decompositions, { composed = tonumber(fields[1], 16) :: number, parts = parts })
		end
	end
	local changed = true
	while changed do
		changed = false
		for _, entry in decompositions do
			if solidusTransparent[entry.composed + 1] then
				continue
			end
			local all = true
			for _, part in entry.parts do
				if not solidusTransparent[part + 1] then
					all = false
					break
				end
			end
			if all then
				solidusTransparent[entry.composed + 1] = true
				changed = true
			end
		end
	end

	for codepoint = 0, MAX_CODEPOINT do
		if ligatureTransparent[codepoint + 1] then
			flag(codepoint, flags.LIGATURE_TRANSPARENT)
		end
		if solidusTransparent[codepoint + 1] then
			flag(codepoint, flags.SOLIDUS_TRANSPARENT)
		end
	end

	-- The kinds: each distinct combination of widths, states and flags. Kind 0 is the default.
	const kindWidths: { number } = { 1 }
	const kindInfos: { number } = { 0 }
	const kindWidthsCjk: { number } = { 1 }
	const kindInfosCjk: { number } = { 0 }
	const kindFlags: { number } = { 0 }
	const kindByKey: { [string]: number } = { ["1:0:1:0:0"] = 0 }
	const kinds = ucdValues.newValues()
	for codepoint = 0, MAX_CODEPOINT do
		const index = codepoint + 1
		const key =
			`{narrow.widths[index]}:{narrow.infos[index]}:{cjk.widths[index]}:{cjk.infos[index]}:{flagValues[index]}`
		local kind = kindByKey[key]
		if kind == nil then
			kind = #kindWidths
			kindByKey[key] = kind
			table.insert(kindWidths, narrow.widths[index])
			table.insert(kindInfos, narrow.infos[index])
			table.insert(kindWidthsCjk, cjk.widths[index])
			table.insert(kindInfosCjk, cjk.infos[index])
			table.insert(kindFlags, flagValues[index])
		end
		kinds[index] = kind
	end
	-- A range table's category has 11 bits.
	if #kindWidths > 2048 then
		error(`the width table has {#kindWidths} kinds, more than a range table can number`, 0)
	end

	const function list(name: string, doc: string, values: { number }): { string }
		const parts = table.create(#values)
		for position, value in values do
			parts[position] = string.format(if value >= 0x100 then "0x%04X" else "%d", value)
		end
		return { `--- {doc}`, `const {name} = table.freeze(\{ {table.concat(parts, ", ")} })`, "" }
	end

	const body: { string } = {}
	for _, lines in
		{
			list("widths", "The width of each kind outside CJK mode, at index `kind + 1`.", kindWidths),
			list("infos", "The state each kind starts outside CJK mode (see `states.luau`).", kindInfos),
			list("widthsCjk", "The width of each kind in CJK mode.", kindWidthsCjk),
			list("infosCjk", "The state each kind starts in CJK mode.", kindInfosCjk),
			list("flags", "The flags of each kind (see `states.luau`).", kindFlags),
		}
	do
		table.move(lines, 1, #lines, #body + 1, body)
	end
	table.remove(body)

	const dataPath = `{generatedDirectory}/width-data.luau`
	fs.writeStringToFile(
		dataPath,
		ucdValues.renderModule(
			ucdValues.toRanges(kinds),
			false,
			body,
			{ "widths", "infos", "widthsCjk", "infosCjk", "flags" }
		)
	)
	return dataPath
end

return table.freeze({ generate = generate })

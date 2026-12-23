--- The line break fuzzer, compared with ICU (`fuzz/icu`).
---
--- The result is the 1-based byte offset of each line break opportunity, separated by commas, with `!` after those that
--- are mandatory.

const inputs = require("./fuzz-inputs")
const linebreak = require("@unicode-linebreak")

--- Texts that rules single out, written out so that every run includes them.
const CORPUS = {
	"",
	"The quick (\u{201C}brown\u{201D}) fox\u{2014}jumps over-the lazy dog.",
	"$(1,234.56)% -5 1/2 e.g. a.b .5",
	"\u{4E00}\u{201C}\u{4E00}\u{201D}\u{FF08}\u{4E00}\u{FF09}\u{3002}",
	"a\r\nb\rc\nd\u{85}e\u{2028}f\u{200B} g",
	"\u{1F469}\u{200D}\u{1F4BB}\u{1F466}\u{1F3FB}\u{1F1EF}\u{1F1F5}\u{1F1EF}",
	"\u{1B13}\u{1B44}\u{1B13}\u{25CC}\u{1B44}\u{1BC0}\u{1BC0}\u{1BF2}\u{11F02}\u{11F04}",
	"\u{0E2A}\u{0E27}\u{0E31}\u{0E2A}\u{0E14}\u{0E35} \u{0E04}\u{0E23}\u{0E31}\u{0E1A}",
	"\u{5D0}-a \u{5D0}-\u{5D1} -a x-a \u{2010}b",
}

--- U+25CC is named by LB28a; ZWJ, CR and LF already occur. Common characters make failures easier to read.
const EXTRAS = { 0x25CC, 0x0020, 0x0061, 0x0031, 0x002E, 0x0028, 0x0029, 0x0022, 0x002D, 0x0301 }

--- Around the swept code point. Together they give every class a result of its own.
const CONTEXTS = {
	{ "\u{1B05}\u{1B44}", "" },
	{ "\u{2024}\u{1B44}", "\u{BB}\u{1100}" },
	{ "\u{2757}", "\u{1100}\u{2014}" },
	{ " ", "%" },
	{ "", "\u{0}\u{1F3FB}" },
	{ "\u{1100}", "0\u{200B}" },
	{ "\u{1B50}", "\u{232A}\u{20A9}" },
	{ "\u{D}", "\u{58A}\u{1F02C}" },
	{ "-", "\u{A0}" },
	{ "\u{1F02C}", " \u{3005}" },
	{ "\u{1F1E6}", "\u{1B44} " },
	{ "", "\u{5D0}" },
	{ "\u{AC00}", "\u{A}" },
	{ ") ", "\u{20A9}" },
	{ "\u{1B05}\u{1B50}", "" },
	{ "\u{200D}\u{23E9}", "\u{1160}" },
	{ "", "\u{1B50}\u{22}" },
}

--- What the rules can tell apart: the class, `$EastAsian` in LB19a and LB30, the initial and final quotation marks of
--- LB15a and LB15b, and the unassigned pictographs of LB30b.
const function kinds(): (codepoint: number) -> string
	const lineBreak = inputs.readValues("LineBreak.txt")
	const eastAsianWidth = inputs.readValues("EastAsianWidth.txt")
	const generalCategory = inputs.readValues("extracted/DerivedGeneralCategory.txt")
	const pictographic = inputs.readValues("emoji/emoji-data.txt", "Extended_Pictographic")
	return function(codepoint: number): string
		const class, width, category = lineBreak[codepoint], eastAsianWidth[codepoint], generalCategory[codepoint]
		const parts = { class }
		if width == "F" or width == "W" or width == "H" then
			table.insert(parts, "wide")
		end
		if class == "QU" and (category == "Pi" or category == "Pf") then
			table.insert(parts, category)
		end
		if pictographic[codepoint] == "Extended_Pictographic" and category == "Cn" then
			table.insert(parts, "unassigned pictographic")
		end
		return table.concat(parts, " ")
	end
end

const function source(): inputs.Source
	const kindOf = kinds()
	-- ICU breaks text of Line_Break SA with a dictionary, which LB1 allows. The package does not, so no input has it.
	const function accepts(codepoint: number): boolean
		return string.sub(kindOf(codepoint), 1, 2) ~= "SA"
	end
	const pool: { number } = {}
	for _, codepoint in inputs.representatives(kindOf, EXTRAS) do
		if accepts(codepoint) then
			table.insert(pool, codepoint)
		end
	end
	return {
		corpus = inputs.concat(CORPUS, inputs.asciiPairs()),
		kindOf = kindOf,
		pool = pool,
		accepts = accepts,
		sweep = inputs.inContexts(CONTEXTS, "\n"),
	}
end

const function describe(text: string): { string }
	const offsets: { string } = {}
	for position, entry in linebreak.breaks(text) do
		offsets[position] = if entry.isMandatory then `{entry.index}!` else tostring(entry.index)
	end
	return { table.concat(offsets, ",") }
end

return table.freeze({
	source = source,
	describe = describe,
})

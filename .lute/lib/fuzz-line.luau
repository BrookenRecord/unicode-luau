--- The line break fuzzer, compared with ICU (`fuzz/icu`).
---
--- The result is the 1-based byte offset of each line break opportunity, separated by commas, with `!` after those that
--- are mandatory.

const inputs = require("./fuzz-inputs")
const lineBreakData = require("@unicode-linebreak/generated/line-break-data")
const linebreak = require("@unicode-linebreak")
const rangeTable = require("@unicode-core").rangeTable

const COMPLEX_CONTEXT = lineBreakData.classes.SA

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

--- ICU breaks text of Line_Break SA with a dictionary, which LB1 allows. The package does not, so no input has it.
const function accepts(codepoint: number): boolean
	return linebreak.lineBreakClass(codepoint) ~= COMPLEX_CONTEXT
end

--- The pool has one code point for each distinct value of the line break table, so that every class occurs with every
--- combination of flags that the data has.
const function source(): inputs.Source
	const pool: { number } = {}
	for _, codepoint in
		inputs.representatives(function(codepoint)
			return rangeTable.lookupCategoryWithAscii(lineBreakData.asciiData, lineBreakData.rangeData, codepoint)
		end, EXTRAS)
	do
		if accepts(codepoint) then
			table.insert(pool, codepoint)
		end
	end
	return { corpus = CORPUS, pool = pool, accepts = accepts }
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

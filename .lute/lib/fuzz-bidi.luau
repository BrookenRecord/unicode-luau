--- The bidi fuzzer, compared with ICU (`fuzz/icu`).
---
--- The results are how the text resolves with the paragraph direction auto, left to right and right to left. Each
--- paragraph prints as `index-finish@level:directions:order`, laid out as one line: `l` or `r` for the direction of each
--- character after rule L1, `x` for those that rule X9 removes, and the byte offset of the others from left to right.
---
--- Directions and not levels, because ICU gives text without right-to-left letters one level, where rule I1 raises
--- Arabic numbers by two. It looks the same. The conformance tests of the package check every level.

const bidi = require("@unicode-bidi")
const bidiData = require("@unicode-bidi/generated/bidi-data")
const inputs = require("./fuzz-inputs")
const rangeTable = require("@unicode-core").rangeTable

const classes = bidi.BidiClass
const REMOVED_BY_X9: { [number]: boolean } = {
	[classes.RLE] = true,
	[classes.LRE] = true,
	[classes.RLO] = true,
	[classes.LRO] = true,
	[classes.PDF] = true,
	[classes.BN] = true,
}

--- Texts that rules single out, written out so that every run includes them.
const CORPUS = {
	"",
	"abc \u{5D0}\u{5D1}\u{5D2} 123 (\u{5D3}) [x]",
	"\u{627}\u{644} 12.5% \u{661}\u{662}/\u{663} $-4,5 e+3",
	"a\u{202B}b\u{202A}c\u{202C}d\u{202E}e\u{202D}f\u{202C}\u{202C}g",
	"\u{5D0} \u{2066}a\u{2067}b\u{2068}\u{5D1}c\u{2069}d\u{2069}e\u{2069}\u{2069} \u{2068}",
	"\u{5D0}\u{2329}b\u{3009}\u{300}c (\u{5D1}\u{200D}\u{301}) ",
	"\u{5D0}\tb c\u{2029}d \u{5D1}\n\u{5D2} ",
}

--- Pairs for N0, a canonically equivalent closing bracket, and common characters that make failures easier to read.
const EXTRAS = { 0x0028, 0x0029, 0x005B, 0x005D, 0x3009, 0x0020, 0x0061, 0x05D0, 0x0031 }

--- Explicit formatting characters and brackets, for random texts deep enough to reach the limits of the embedding and
--- bracket stacks.
const DEEP_POOL = {
	0x202A,
	0x202B,
	0x202C,
	0x202D,
	0x202E,
	0x2066,
	0x2067,
	0x2068,
	0x2069,
	0x0028,
	0x0029,
	0x005B,
	0x005D,
	0x0061,
	0x05D0,
	0x0627,
	0x0031,
	0x0661,
	0x0020,
	0x0300,
}

--- One random text in ten is long and made of explicit formatting characters and brackets.
const function randomText(random: inputs.Random): { number }?
	if random(10) ~= 1 then
		return nil
	end
	const codepoints: { number } = {}
	for _ = 1, random(400) do
		table.insert(codepoints, DEEP_POOL[random(#DEEP_POOL)])
	end
	return codepoints
end

--- The pool has one code point for each distinct value of the bidi table, so that every class occurs with every bracket
--- flag that the data has.
const function source(): inputs.Source
	const pool = inputs.representatives(function(codepoint)
		return rangeTable.lookupCategoryWithAscii(bidiData.asciiData, bidiData.rangeData, codepoint)
	end, EXTRAS)
	return { corpus = CORPUS, pool = pool, randomText = randomText }
end

--- How the text resolves with one direction.
const function resolve(text: string, direction: bidi.Direction): string
	const info = bidi.analyze(text, direction)
	const paragraphs: { string } = {}
	for _, paragraph in info.paragraphs do
		const levelOfByte: { [number]: number } = {}
		for _, run in bidi.visualRuns(info, paragraph.index, paragraph.finish) do
			for byte = run.index, run.finish do
				levelOfByte[byte] = run.level
			end
		end
		const directions: { string } = {}
		for index, codepoint in utf8.codes(string.sub(text, paragraph.index, paragraph.finish)) do
			const level = levelOfByte[paragraph.index + index - 1]
			table.insert(
				directions,
				if REMOVED_BY_X9[bidi.bidiClass(codepoint)] then "x" elseif level % 2 == 0 then "l" else "r"
			)
		end
		const order: { string } = {}
		for _, index in bidi.visualOrder(info, paragraph.index, paragraph.finish) do
			table.insert(order, tostring(index))
		end
		table.insert(
			paragraphs,
			`{paragraph.index}-{paragraph.finish}@{paragraph.level}:{table.concat(directions)}:{table.concat(order, ",")}`
		)
	end
	return table.concat(paragraphs, " ")
end

const function describe(text: string): { string }
	return { resolve(text, "auto"), resolve(text, "ltr"), resolve(text, "rtl") }
end

return table.freeze({
	source = source,
	describe = describe,
})

--- The bidi fuzzer, compared with Unicode's reference implementation of UAX #9 (`fuzz/bidi-reference`).
---
--- The results are how the text resolves as one paragraph with the paragraph direction auto, left to right and right to
--- left: `level;levels` as in BidiCharacterTest.txt, with `x` for the characters that rule X9 removes. The first also has
--- `;order`.
---
--- The reference takes one paragraph of up to 200 code points. The tests of the package check that each paragraph of a
--- longer text resolves as it does alone.

const bidi = require("@unicode-bidi")
const inputs = require("./fuzz-inputs")

--- Texts that rules single out, written out so that every run includes them.
const CORPUS = {
	"abc \u{5D0}\u{5D1}\u{5D2} 123 (\u{5D3}) [x]",
	"\u{627}\u{644} 12.5% \u{661}\u{662}/\u{663} $-4,5 e+3",
	"a\u{202B}b\u{202A}c\u{202C}d\u{202E}e\u{202D}f\u{202C}\u{202C}g",
	"\u{5D0} \u{2066}a\u{2067}b\u{2068}\u{5D1}c\u{2069}d\u{2069}e\u{2069}\u{2069} \u{2068}",
	"\u{5D0}\u{2329}b\u{3009}\u{300}c (\u{5D1}\u{200D}\u{301}) ",
	"\u{5D0}\tb c \u{2029}",
	-- BD16: a 64th open bracket leaves the sequence without pairs, also without those found before.
	`\u{5D0}(\u{5D1})a{string.rep(
		"(",
		63
	)}`,
	`\u{5D0}(\u{5D1})a{string.rep("(", 64)}`,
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

--- The `@missing` lines give long value names.
const SHORT_NAMES: { [string]: string } = {
	Left_To_Right = "L",
	Right_To_Left = "R",
	Arabic_Letter = "AL",
	European_Terminator = "ET",
}

--- Around the swept code point. Together they give every class a result of its own.
const CONTEXTS = {
	{ "\u{9}", "\u{600}\u{608}" },
	{ "\u{2067}", "0" },
	{ "#0", "\u{2069}\u{2069}" },
	{ ")\u{202B}", "" },
	{ "0\u{0}", "0," },
	{ "(A", "A" },
	-- L1 resets whitespace before a tab.
	{ "\u{202B}A", "\t" },
	{ "\u{600}", "\u{600}\u{202C}" },
}

--- The reference reads no more than this.
const MAX_LENGTH = 200

--- One random text in ten is long and made of explicit formatting characters and brackets. One in twenty has a run of
--- about as many open brackets as the bracket stack holds.
const function randomText(random: inputs.Random): { number }?
	const kind = random(20)
	if kind > 3 then
		return nil
	end
	const codepoints: { number } = {}
	const function deep(count: number)
		for _ = 1, count do
			table.insert(codepoints, DEEP_POOL[random(#DEEP_POOL)])
		end
	end
	if kind > 1 then
		deep(random(MAX_LENGTH))
		return codepoints
	end
	const bracket = if random(2) == 1 then 0x0028 else 0x005B
	deep(random(20))
	for _ = 1, 50 + random(20) do
		table.insert(codepoints, bracket)
	end
	deep(random(20))
	return codepoints
end

--- The text to the end of its first paragraph, no longer than the reference can take, and without what it gets wrong.
---
--- BD13 continues a sequence from an isolate initiator to its matching PDI. The reference looks for the next PDI by the
--- class that the rules have changed so far (`br_UBA_IdentifyIsolatingRunSequences` in brrule.c). So it passes over one
--- that an override made L or R, and takes a later PDI that belongs to another isolate. The text therefore ends before
--- the second PDI after an isolate initiator after an override. Isolates in overrides have tests in
--- `packages/bidi/tests/rules.test.luau`, which take what they expect from the text of the standard.
const function clip(isSeparator: (codepoint: number) -> boolean): (text: string) -> string
	return function(text: string): string
		local count = 0
		local hasOverride, hasIsolate, hasPdi = false, false, false
		for index, codepoint in utf8.codes(text) do
			count += 1
			if codepoint == 0x202D or codepoint == 0x202E then
				hasOverride = true
			elseif codepoint >= 0x2066 and codepoint <= 0x2068 then
				hasIsolate = hasIsolate or hasOverride
			elseif codepoint == 0x2069 and hasIsolate then
				if hasPdi then
					return string.sub(text, 1, index - 1)
				end
				hasPdi = true
			end
			if isSeparator(codepoint) or count == MAX_LENGTH then
				return string.sub(text, 1, index + #utf8.char(codepoint) - 1)
			end
		end
		return text
	end
end

--- The reference has no class for other code points, all of them unassigned or for private use: its table leaves out the
--- last two of planes 1 and 2, and ends after CJK Unified Ideographs Extension H but for the tags and variation
--- selectors. The data test of the package checks the class of every code point.
const function accepts(codepoint: number): boolean
	if codepoint >= 0xE0000 then
		return codepoint <= 0xE01FF
	end
	return codepoint <= 0x323AF and (codepoint < 0x10000 or codepoint % 0x10000 < 0xFFFE)
end

const function source(): inputs.Source
	const classes = inputs.readValues("extracted/DerivedBidiClass.txt")
	const partners = inputs.readValues("BidiBrackets.txt")
	const bracketTypes = inputs.readValues("BidiBrackets.txt", nil, 2)
	const function kindOf(codepoint: number): string
		const class = classes[codepoint]
		return `{SHORT_NAMES[class] or class}{bracketTypes[codepoint] or ""}`
	end
	const sweepClass = inputs.inContexts(CONTEXTS, " ")
	return {
		corpus = inputs.concat(CORPUS, inputs.asciiPairs()),
		kindOf = kindOf,
		pool = inputs.representatives(kindOf, EXTRAS),
		accepts = accepts,
		sweep = function(codepoint)
			const character = utf8.char(codepoint)
			const partner = utf8.char(tonumber(partners[codepoint] or "", 16) or codepoint)
			const isClosing = bracketTypes[codepoint] == "c"
			const first, last = if isClosing then partner else character, if isClosing then character else partner
			return `{sweepClass(codepoint)}\u{5D0}{first}\u{5D1}{last}a`
		end,
		randomText = randomText,
		clip = clip(function(codepoint)
			return classes[codepoint] == "B"
		end),
	}
end

--- How the text resolves with one direction.
const function resolve(text: string, direction: bidi.Direction, withOrder: boolean): string
	const info = bidi.analyze(text, direction)
	if #info.paragraphs ~= 1 then
		return `{#info.paragraphs} paragraphs`
	end
	const levelOfByte: { [number]: number } = {}
	for _, run in bidi.visualRuns(info, 1, #text) do
		for byte = run.index, run.finish do
			levelOfByte[byte] = run.level
		end
	end
	const order: { string } = {}
	const characters: { [number]: number } = {}
	for index, _ in utf8.codes(text) do
		table.insert(order, tostring(index))
		characters[index] = #order - 1
	end
	const levels = table.create(#order, "x")
	table.clear(order)
	for _, index in bidi.visualOrder(info, 1, #text) do
		const position = characters[index]
		levels[position + 1] = tostring(levelOfByte[index])
		table.insert(order, tostring(position))
	end
	const result = `{info.paragraphs[1].level};{table.concat(levels, " ")}`
	return if withOrder then `{result};{table.concat(order, " ")}` else result
end

const function describe(text: string): { string }
	return { resolve(text, "auto", true), resolve(text, "ltr", false), resolve(text, "rtl", false) }
end

return table.freeze({
	source = source,
	describe = describe,
})

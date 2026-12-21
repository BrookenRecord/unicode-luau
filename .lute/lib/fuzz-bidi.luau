--- Inputs for the bidi fuzzer, and the Luau side of the comparison with the `unicode-bidi` crate (`fuzz/bidi-rust`).
---
--- Each input line is a base64 text (`-` for the empty text). Each output line is the input line and, after a tab
--- each, how the text resolves with the paragraph direction auto, left to right and right to left. Each paragraph
--- prints as `index-finish@level:levels:order`, laid out as one line: the level of each character after rule L1, and
--- the byte offset of each character from left to right, without the characters that rule X9 removes.
---
--- This package treats CR LF as one paragraph separator, and `unicode-bidi` as two, so no input has CR before LF.

const base64 = require("@unicode-core").base64
const bidi = require("@unicode-bidi")
const bidiData = require("@unicode-bidi/generated/bidi-data")
const fs = require("@std/fs")
const rangeTable = require("@unicode-core").rangeTable

const MAX_CODEPOINT = 0x10FFFF
const SURROGATE_START = 0xD800
const SURROGATE_END = 0xDFFF
const CR = 0x000D
const LF = 0x000A

export type Options =
	{ mode: "exhaustive", maxLen: number }
	| { mode: "sweep" }
	| {
		mode: "random",
		count: number,
		maxLen: number,
		seed: number,
	}

const function encodeLine(value: string): string
	if value == "" then
		return "-"
	end
	return buffer.tostring(base64.encode(buffer.fromstring(value)))
end

const function decodeLine(value: string): string
	if value == "" or value == "-" then
		return ""
	end
	return buffer.tostring(base64.decode(buffer.fromstring(value)))
end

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

--- One code point for each distinct value of the bidi table, so that every class occurs with every bracket flag that
--- the data has, and characters whose brackets pair. Each is the first code point with its value.
const function representatives(): { number }
	const seen: { [number]: boolean } = {}
	const result: { number } = {}
	for codepoint = 0, MAX_CODEPOINT do
		if codepoint >= SURROGATE_START and codepoint <= SURROGATE_END then
			continue
		end
		const value = rangeTable.lookupCategoryWithAscii(bidiData.asciiData, bidiData.rangeData, codepoint)
		if not seen[value] then
			seen[value] = true
			table.insert(result, codepoint)
		end
	end
	-- Pairs for N0, a canonically equivalent closing bracket, and common characters that make failures easier to read.
	for _, codepoint in { 0x0028, 0x0029, 0x005B, 0x005D, 0x3009, 0x0020, 0x0061, 0x05D0, 0x0031 } do
		if not table.find(result, codepoint) then
			table.insert(result, codepoint)
		end
	end
	return result
end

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

--- A linear congruential generator, so that a seed gives the same inputs on every machine.
const function newRandom(seed: number): (number) -> number
	local state = seed % 2147483648
	return function(limit: number): number
		state = (state * 1103515245 + 12345) % 2147483648
		return state % limit + 1
	end
end

--- The text of the code points, with no CR before an LF.
const function textOf(codepoints: { number }): string
	for index = 2, #codepoints do
		if codepoints[index] == LF and codepoints[index - 1] == CR then
			codepoints[index - 1] = LF
		end
	end
	return utf8.char(table.unpack(codepoints))
end

const function generate(options: Options, writeLine: (string) -> ())
	if options.mode == "sweep" then
		for codepoint = 0, MAX_CODEPOINT do
			if codepoint < SURROGATE_START or codepoint > SURROGATE_END then
				writeLine(encodeLine(utf8.char(codepoint)))
			end
		end
		return
	end

	for _, text in CORPUS do
		writeLine(encodeLine(text))
	end
	const pool = representatives()

	if options.mode == "exhaustive" then
		-- Every sequence of representatives up to maxLen long.
		const sequence: { number } = table.create(options.maxLen, 0)
		const function walk(depth: number, length: number)
			if depth > length then
				writeLine(encodeLine(textOf(table.clone(sequence))))
				return
			end
			for _, codepoint in pool do
				sequence[depth] = codepoint
				walk(depth + 1, length)
			end
		end
		for length = 1, options.maxLen do
			table.clear(sequence)
			walk(1, length)
		end
		return
	end

	-- Random texts. Most are short and mostly representatives, so that rare classes meet each other, with some code
	-- points of any kind. One in ten is long and made of explicit formatting characters and brackets.
	const random = newRandom(options.seed)
	for _ = 1, options.count do
		const codepoints: { number } = {}
		if random(10) == 1 then
			for _ = 1, random(400) do
				table.insert(codepoints, DEEP_POOL[random(#DEEP_POOL)])
			end
		else
			for _ = 1, random(options.maxLen) do
				if random(4) == 1 then
					local codepoint = random(MAX_CODEPOINT + 1) - 1
					while codepoint >= SURROGATE_START and codepoint <= SURROGATE_END do
						codepoint = random(MAX_CODEPOINT + 1) - 1
					end
					table.insert(codepoints, codepoint)
				else
					table.insert(codepoints, pool[random(#pool)])
				end
			end
		end
		writeLine(encodeLine(textOf(codepoints)))
	end
end

--- How the text resolves with one direction, in the format of `fuzz/bidi-rust`.
const function describe(text: string, direction: bidi.Direction): string
	const info = bidi.analyze(text, direction)
	const paragraphs: { string } = {}
	for _, paragraph in info.paragraphs do
		const levelOfByte: { [number]: number } = {}
		for _, run in bidi.visualRuns(info, paragraph.index, paragraph.finish) do
			for byte = run.index, run.finish do
				levelOfByte[byte] = run.level
			end
		end
		const levels: { string } = {}
		for index, _ in utf8.codes(string.sub(text, paragraph.index, paragraph.finish)) do
			table.insert(levels, tostring(levelOfByte[paragraph.index + index - 1]))
		end
		const order: { string } = {}
		for _, index in bidi.visualOrder(info, paragraph.index, paragraph.finish) do
			table.insert(order, tostring(index))
		end
		table.insert(
			paragraphs,
			`{paragraph.index}-{paragraph.finish}@{paragraph.level}:{table.concat(levels, ",")}:{table.concat(
				order,
				","
			)}`
		)
	end
	return table.concat(paragraphs, " ")
end

const function processLine(line: string): string
	const text = decodeLine(line)
	return `{line}\t{describe(text, "auto")}\t{describe(text, "ltr")}\t{describe(text, "rtl")}`
end

const function processFile(inputPath: string, outputPath: string)
	const handle = fs.open(outputPath, "w+")
	for line in string.gmatch(fs.readFileToString(inputPath), "[^\n]+") do
		fs.write(handle, processLine((string.gsub(line, "\r$", ""))) .. "\n")
	end
	fs.close(handle)
end

return table.freeze({
	decodeLine = decodeLine,
	encodeLine = encodeLine,
	generate = generate,
	processFile = processFile,
	processLine = processLine,
	representatives = representatives,
})

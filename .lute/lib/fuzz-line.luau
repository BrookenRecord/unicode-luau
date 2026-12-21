--- Inputs for the line break fuzzer, and the Luau side of the comparison with ICU4X (`fuzz/line-rust`).
---
--- Each input line is a base64 text (`-` for the empty text). Each output line is the input line, a tab, and the
--- 1-based byte offsets of the text's line break opportunities, separated by commas. ICU4X does not report which breaks
--- are mandatory, so only the offsets are compared; `tests/invariants.test.luau` checks the mandatory flags.

const base64 = require("@unicode-core").base64
const fs = require("@std/fs")
const lineBreakData = require("@unicode-linebreak/generated/line-break-data")
const linebreak = require("@unicode-linebreak")
const rangeTable = require("@unicode-core").rangeTable

const MAX_CODEPOINT = 0x10FFFF
const SURROGATE_START = 0xD800
const SURROGATE_END = 0xDFFF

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
	"The quick (\u{201C}brown\u{201D}) fox\u{2014}jumps over-the lazy dog.",
	"$(1,234.56)% -5 1/2 e.g. a.b .5",
	"\u{4E00}\u{201C}\u{4E00}\u{201D}\u{FF08}\u{4E00}\u{FF09}\u{3002}",
	"a\r\nb\rc\nd\u{85}e\u{2028}f\u{200B} g",
	"\u{1F469}\u{200D}\u{1F4BB}\u{1F466}\u{1F3FB}\u{1F1EF}\u{1F1F5}\u{1F1EF}",
	"\u{1B13}\u{1B44}\u{1B13}\u{25CC}\u{1B44}\u{1BC0}\u{1BC0}\u{1BF2}\u{11F02}\u{11F04}",
	"\u{0E2A}\u{0E27}\u{0E31}\u{0E2A}\u{0E14}\u{0E35} \u{0E04}\u{0E23}\u{0E31}\u{0E1A}",
	"\u{5D0}-a \u{5D0}-\u{5D1} -a x-a \u{2010}b",
}

--- One code point for each distinct value of the line break table, so that every class occurs with every combination
--- of flags that the data has, and the code points that rules name. Each is the first code point with its value.
const function representatives(): { number }
	const seen: { [number]: boolean } = {}
	const result: { number } = {}
	for codepoint = 0, MAX_CODEPOINT do
		if codepoint >= SURROGATE_START and codepoint <= SURROGATE_END then
			continue
		end
		const value = rangeTable.lookupCategoryWithAscii(lineBreakData.asciiData, lineBreakData.rangeData, codepoint)
		if not seen[value] then
			seen[value] = true
			table.insert(result, codepoint)
		end
	end
	-- U+25CC is named by LB28a; ZWJ, CR and LF already occur. Common characters make failures easier to read.
	for _, codepoint in { 0x25CC, 0x0020, 0x0061, 0x0031, 0x002E, 0x0028, 0x0029, 0x0022, 0x002D, 0x0301 } do
		if not table.find(result, codepoint) then
			table.insert(result, codepoint)
		end
	end
	return result
end

--- A linear congruential generator, so that a seed gives the same inputs on every machine.
const function newRandom(seed: number): (number) -> number
	local state = seed % 2147483648
	return function(limit: number): number
		state = (state * 1103515245 + 12345) % 2147483648
		return state % limit + 1
	end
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
				writeLine(encodeLine(utf8.char(table.unpack(sequence, 1, length))))
				return
			end
			for _, codepoint in pool do
				sequence[depth] = codepoint
				walk(depth + 1, length)
			end
		end
		for length = 1, options.maxLen do
			walk(1, length)
		end
		return
	end

	-- Random texts: mostly representatives, so that rare classes meet each other, and some code points of any kind.
	const random = newRandom(options.seed)
	for _ = 1, options.count do
		const codepoints: { number } = {}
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
		writeLine(encodeLine(utf8.char(table.unpack(codepoints))))
	end
end

const function processLine(line: string): string
	const offsets: { string } = {}
	for index, entry in linebreak.breaks(decodeLine(line)) do
		offsets[index] = tostring(entry.index)
	end
	return `{line}\t{table.concat(offsets, ",")}`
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

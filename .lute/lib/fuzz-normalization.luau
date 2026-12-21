--- Inputs for the normalization fuzzer, and the Luau side of the comparison with ICU4X (`fuzz/normalization-rust`).
---
--- Each input line is a base64 text (`-` for the empty text). Each output line is the input line and, after a tab
--- each, the text in NFC, NFD, NFKC and NFKD, in base64.

const base64 = require("@unicode-core").base64
const fs = require("@std/fs")
const normalization = require("@unicode-normalization")
const normalizationData = require("@unicode-normalization/generated/normalization-data")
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

const function isSurrogate(codepoint: number): boolean
	return codepoint >= SURROGATE_START and codepoint <= SURROGATE_END
end

--- Texts that the algorithm singles out, written out so that every run includes them.
const CORPUS = {
	"",
	"Cafe\u{301} na\u{EF}ve \u{212B}ngstr\u{F6}m",
	"a\u{301}\u{316}\u{300}\u{317}\u{327}\u{301}b",
	"\u{1100}\u{1161}\u{11A8}\u{AC00}\u{11A8}\u{AC01}\u{11A8}\u{1100}\u{AC00}",
	"\u{16D63}\u{16D68}\u{16D69}\u{16D68}\u{16D67}\u{16D67}",
	"\u{FB01}\u{2460}\u{FF21}\u{FDFA}\u{1E9B}\u{323}\u{3300}",
	"\u{0958}\u{0344}\u{0F73}\u{0F75}\u{0F81}\u{2126}",
}

--- One code point for each distinct value of the normalization table, so that every combining class meets every
--- quick check value and kind of decomposition, then code points that compose with each other. Each of the first is
--- the first code point with its value.
const function representatives(): { number }
	const seen: { [number]: boolean } = {}
	const result: { number } = {}
	for codepoint = 0, MAX_CODEPOINT do
		if isSurrogate(codepoint) then
			continue
		end
		const value =
			rangeTable.lookupCategoryWithAscii(normalizationData.asciiData, normalizationData.rangeData, codepoint)
		if not seen[value] then
			seen[value] = true
			table.insert(result, codepoint)
		end
	end
	-- Pairs that compose, marks of several classes, Hangul jamo and syllables, and code points that combine with the
	-- one before them.
	for _, codepoint in
		{
			0x0041,
			0x0061,
			0x0065,
			0x0073,
			0x00C5,
			0x00E9,
			0x0300,
			0x0301,
			0x0307,
			0x0316,
			0x0323,
			0x0327,
			0x0344,
			0x1E63,
			0x1100,
			0x1161,
			0x11A7,
			0x11A8,
			0xAC00,
			0xAC01,
			0x16D63,
			0x16D67,
			0x16D68,
			0x16D69,
			0x0F71,
			0x0F72,
			0x0F80,
		}
	do
		if not table.find(result, codepoint) then
			table.insert(result, codepoint)
		end
	end
	return result
end

--- The code points that take part in a primary composite: each composite, and the two code points it composes from.
const function composing(): { number }
	const data = normalizationData.compositionData
	const result: { number } = {}
	for offset = 0, buffer.len(data) - 1, 3 do
		table.insert(result, buffer.readu16(data, offset) + bit32.lshift(buffer.readu8(data, offset + 2), 16))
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
			if not isSurrogate(codepoint) then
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

	-- Random texts, mostly of representatives and of code points that compose, so that composites meet the marks
	-- that block or extend them, with some code points of any kind.
	const random = newRandom(options.seed)
	const composites = composing()
	for _ = 1, options.count do
		const codepoints: { number } = {}
		for _ = 1, random(options.maxLen) do
			const kind = random(4)
			if kind == 1 then
				local codepoint = random(MAX_CODEPOINT + 1) - 1
				while isSurrogate(codepoint) do
					codepoint = random(MAX_CODEPOINT + 1) - 1
				end
				table.insert(codepoints, codepoint)
			elseif kind == 2 then
				table.insert(codepoints, composites[random(#composites)])
			else
				table.insert(codepoints, pool[random(#pool)])
			end
		end
		writeLine(encodeLine(utf8.char(table.unpack(codepoints))))
	end
end

const function processLine(line: string): string
	const text = decodeLine(line)
	return `{line}\t{encodeLine(normalization.nfc(text))}\t{encodeLine(normalization.nfd(text))}\t{encodeLine(
		normalization.nfkc(text)
	)}\t{encodeLine(normalization.nfkd(text))}`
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

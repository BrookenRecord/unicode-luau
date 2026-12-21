--- Inputs for the case mapping fuzzer, and the Luau side of the comparison with ICU4X (`fuzz/casemap-rust`).
---
--- Each input line is a base64 text (`-` for the empty text). Each output line is the input line and, after a tab
--- each, the text in lowercase, uppercase, title case and full case folding, in base64.

const base64 = require("@unicode-core").base64
const casemap = require("@unicode-casemap")
const casemapData = require("@unicode-casemap/generated/casemap-data")
const fs = require("@std/fs")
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

--- Texts that the rules single out, written out so that every run includes them.
const CORPUS = {
	"",
	"stra\u{DF}e \u{1E9E} \u{FB03} \u{149} \u{390} \u{130}",
	"\u{39F}\u{394}\u{3A5}\u{3A3}\u{3A3}\u{395}\u{3A5}\u{3A3} \u{3A3} \u{391}\u{3A3}'\u{391} \u{391}\u{3A3}^\u{391}",
	"\u{391}\u{3A3}\u{2B0} \u{2B0}\u{3A3} \u{391}\u{345}\u{3A3}\u{345}",
	"hello wORLD 'quoted' o'neill 3RD \u{1C6}emal \u{1F80}\u{1FB3}",
}

--- Code points with a part in the rules: sigma, letters and marks around it, apostrophes, word breakers, ligatures and
--- digraphs.
const EXTRAS = {
	0x0020,
	0x0027,
	0x002E,
	0x0031,
	0x003A,
	0x0041,
	0x005E,
	0x0061,
	0x00AD,
	0x00DF,
	0x0130,
	0x0149,
	0x01C4,
	0x01C5,
	0x01C6,
	0x02B0,
	0x0301,
	0x0345,
	0x0391,
	0x03A3,
	0x03B1,
	0x03C2,
	0x03C3,
	0x1E9E,
	0x1F80,
	0x1F88,
	0x2019,
	0xFB01,
	0x4E2D,
}

--- One code point for each combination of the flags of a case record, then the extras. Each of the first is the first
--- code point with its flags.
const function representatives(): { number }
	const seen: { [number]: boolean } = {}
	const result: { number } = {}
	for codepoint = 0, MAX_CODEPOINT do
		if isSurrogate(codepoint) then
			continue
		end
		const value = rangeTable.lookupCategoryWithAscii(casemapData.asciiData, casemapData.rangeData, codepoint)
		const record = if codepoint % 2 == 0
			then casemapData.evenRecords[value + 1]
			else casemapData.oddRecords[value + 1]
		const flags = casemapData.recordFlags[record]
		if not seen[flags] then
			seen[flags] = true
			table.insert(result, codepoint)
		end
	end
	for _, codepoint in EXTRAS do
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

	-- Random texts, half of them of representatives and extras, so that sigma meets what comes around it, and half of
	-- code points of any kind.
	const random = newRandom(options.seed)
	for _ = 1, options.count do
		const codepoints: { number } = {}
		for _ = 1, random(options.maxLen) do
			if random(2) == 1 then
				local codepoint = random(MAX_CODEPOINT + 1) - 1
				while isSurrogate(codepoint) do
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
	const text = decodeLine(line)
	return `{line}\t{encodeLine(casemap.lower(text))}\t{encodeLine(casemap.upper(text))}\t{encodeLine(
		casemap.title(text)
	)}\t{encodeLine(casemap.fold(text))}`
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

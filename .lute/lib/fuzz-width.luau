--- Inputs for the width fuzzer, and the Luau side of the comparison with Rust's unicode-width crate
--- (`fuzz/width-rust`).
---
--- Each input line is a base64 text (`-` for the empty text). Each output line is the input line and, after a tab
--- each, the text's width, its width in CJK mode, and the width of each code point as `width/cjk`, separated by
--- spaces, with `-` for a control character.

const base64 = require("@unicode-core").base64
const fs = require("@std/fs")
const width = require("@unicode-width")
const widthData = require("@unicode-width/generated/width-data")
const widthLookup = require("@unicode-width/width").lookup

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
	"a\r\nb\r\r\n\n\t\0\u{7F}\u{85}\u{A0}",
	"\u{1F469}\u{200D}\u{1F469}\u{200D}\u{1F467}\u{200D}\u{1F466} \u{1F44B}\u{1F3FD} \u{1F468}\u{1F3FB}\u{200D}\u{1F4BB}",
	"\u{1F1EF}\u{1F1F5}\u{1F1FA}\u{1F1F8}\u{1F1E6} \u{1F1E6}\u{200D}\u{1F1E7}\u{1F1E8}\u{200D}\u{1F1E9}",
	"1\u{FE0F}\u{20E3} #\u{FE0F}\u{20E3} \u{2764}\u{FE0F} \u{231A}\u{FE0E} \u{1F1E6}\u{FE0E} \u{1F202}\u{FE0E}",
	"\u{1F3F4}\u{E0067}\u{E0062}\u{E0073}\u{E0063}\u{E0074}\u{E007F} \u{1F3F4}\u{E0075}\u{E0073}\u{E0031}\u{E0032}\u{E0033}\u{E007F}\u{200D}\u{1F308}",
	"\u{0644}\u{0627} \u{0644}\u{064B}\u{0627} \u{05D0}\u{200D}\u{05DC} \u{1780}\u{17D2}\u{1780}",
	"\u{1A10}\u{200D}\u{1A17}\u{1A15} \u{2D31}\u{2D7F}\u{2D31} \u{2D31}\u{200D}\u{2D31} \u{A4FC}\u{A4F8}",
	"\u{10C03}\u{200D}\u{10C32} \u{16D63}\u{16D67}\u{16D67} \u{16D68}\u{16D68}",
	"<\u{0338} =\u{0301}\u{0338} \u{0627}\u{0338}\u{0644} \u{2018}\u{FE00} \u{2019}\u{FE01} \u{201C}\u{FE02}",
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
	0x10C03,
	0x10C32,
	0x16D63,
	0x16D67,
	0x16D68,
	0x16D69,
	0x1F1E6,
	0x1F1E7,
	0x1F3F4,
	0x1F3FB,
	0x1F468,
	0x1F600,
	0xE0030,
	0xE0061,
	0xE007F,
}

--- The first code point of each kind of the width table, then the extras.
const function representatives(): { number }
	const seen: { [number]: boolean } = {}
	const result: { number } = {}
	for codepoint = 0, MAX_CODEPOINT do
		if isSurrogate(codepoint) then
			continue
		end
		const kind = widthLookup(codepoint)
		if not seen[kind] then
			seen[kind] = true
			table.insert(result, codepoint)
		end
	end
	assert(#result == #widthData.widths, "every kind of the width table has a code point")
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

	-- Random texts, most of them of representatives and extras, so that sequences form, and some of code points of
	-- any kind.
	const random = newRandom(options.seed)
	for _ = 1, options.count do
		const codepoints: { number } = {}
		for _ = 1, random(options.maxLen) do
			if random(4) == 1 then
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

const function codepointWidth(value: number?): string
	return if value == nil then "-" else tostring(value)
end

const function processLine(line: string): string
	const text = decodeLine(line)
	const parts: { string } = {}
	for _, codepoint in utf8.codes(text) do
		table.insert(
			parts,
			`{codepointWidth(width.codepointWidth(codepoint))}/{codepointWidth(width.codepointWidthCjk(codepoint))}`
		)
	end
	return `{line}\t{width.width(text)}\t{width.widthCjk(text)}\t{table.concat(parts, " ")}`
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

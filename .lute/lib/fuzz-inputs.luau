--- What every fuzz target shares: the line format, the random numbers, and how a pool of code points becomes texts.
---
--- Each input line is a base64 text (`-` for the empty text). Each output line is the input line and the results after
--- it, each after a tab.
---
--- What decides the inputs comes from the Unicode files. It must not come from the tables or the code of a package: a
--- distinction that the package lacks would then be missing from the inputs too, and the mistake would stay hidden.

const base64 = require("@unicode-core").base64
const config = require("./config")
const fs = require("@std/fs")
const parseUcd = require("./parse-ucd")

const MAX_CODEPOINT = 0x10FFFF
const SURROGATE_START = 0xD800
const SURROGATE_END = 0xDFFF

const LINES_PER_WRITE = 4096

--- 2^31 - 1, a prime.
const MODULUS = 2147483647
const MULTIPLIER = 48271

export type Options =
	{ mode: "exhaustive", maxLen: number }
	| { mode: "sweep" }
	| {
		mode: "random",
		count: number,
		maxLen: number,
		seed: number,
	}

--- Returns an integer from 1 to `limit`.
export type Random = (limit: number) -> number

export type Source = {
	--- Texts that the rules single out, written out so that every run includes them.
	corpus: { string },
	--- What the rules can tell apart, from the Unicode files: code points with the same kind behave alike.
	kindOf: (codepoint: number) -> string,
	--- A code point of each kind and some others, which exhaustive texts, and most of random ones, are made of.
	pool: { number },
	--- Whether the reference can be compared on texts with this code point. All of them when absent.
	accepts: ((codepoint: number) -> boolean)?,
	--- The text that sweeps one code point. It gives a different result for every kind of code point, which
	--- `.lute/tests/fuzz-sweeps.test.luau` checks.
	sweep: (codepoint: number) -> string,
	--- The code points of a random text, instead of the usual mix, or nil for the usual mix.
	randomText: ((random: Random) -> { number }?)?,
	--- Shortens a text to what the reference can take.
	clip: ((text: string) -> string)?,
}

const inputs = {}

function inputs.encodeLine(value: string): string
	if value == "" then
		return "-"
	end
	return buffer.tostring(base64.encode(buffer.fromstring(value)))
end

function inputs.decodeLine(value: string): string
	if value == "" or value == "-" then
		return ""
	end
	return buffer.tostring(base64.decode(buffer.fromstring(value)))
end

--- The MINSTD generator, so that a seed gives the same inputs on every machine. A product stays below 2^47, which a
--- number holds exactly. With a larger multiplier it would be rounded, which clears the low bits. The result comes from
--- the high bits, which are the more random ones.
function inputs.newRandom(seed: number): Random
	local state = seed % (MODULUS - 1) + 1
	return function(limit: number): number
		state = state * MULTIPLIER % MODULUS
		return state * limit // MODULUS + 1
	end
end

--- Every code point but the surrogates, which UTF-8 cannot hold.
function inputs.eachCodepoint(callback: (codepoint: number) -> ())
	for codepoint = 0, MAX_CODEPOINT do
		if codepoint < SURROGATE_START or codepoint > SURROGATE_END then
			callback(codepoint)
		end
	end
end

--- The values that a Unicode file gives code points, from its entries and its `@missing` lines. With `property`, reads
--- only the lines of that property, and a line without a value gives the property's name. The value is the first field
--- after the property and the code points, or the one that `field` numbers.
function inputs.readValues(file: string, property: string?, field: number?): { [number]: string }
	const values: { [number]: string } = {}
	const data = parseUcd.parse(fs.readFileToString(`{config.UNICODE_DATA_DIR}/{file}`))
	for _, entries in { data.missing, data.entries } do
		for _, entry in entries do
			local value = entry.fields[field or 1]
			if property then
				if value ~= property then
					continue
				end
				value = entry.fields[2] or property
			end
			for codepoint = entry.from, entry.to do
				values[codepoint] = value
			end
		end
	end
	return values
end

--- The fields of each code point that `UnicodeData.txt` lists by itself. The first is the name.
function inputs.readUnicodeData(): { [number]: { string } }
	const values: { [number]: { string } } = {}
	const data = parseUcd.parse(fs.readFileToString(`{config.UNICODE_DATA_DIR}/UnicodeData.txt`))
	for _, entry in data.entries do
		values[entry.from] = entry.fields
	end
	return values
end

--- Every pair of ASCII characters between letters and between digits.
function inputs.asciiPairs(): { string }
	const texts: { string } = {}
	for first = 0, 127 do
		for second = 0, 127 do
			const pair = string.char(first, second)
			table.insert(texts, `a{pair}b 1{pair}2`)
		end
	end
	return texts
end

--- A sweep text: the code point between the two texts of each context, with a separator after each that keeps the
--- contexts apart.
function inputs.inContexts(contexts: { { string } }, separator: string): (codepoint: number) -> string
	return function(codepoint: number): string
		const character = utf8.char(codepoint)
		const parts: { string } = {}
		for _, context in contexts do
			table.insert(parts, context[1])
			table.insert(parts, character)
			table.insert(parts, context[2])
			table.insert(parts, separator)
		end
		return table.concat(parts)
	end
end

--- The corpus and further texts in one list.
function inputs.concat(first: { string }, second: { string }): { string }
	const result = table.clone(first)
	table.move(second, 1, #second, #result + 1, result)
	return result
end

--- The first code point with each value of `valueOf`, then the extras that are not among them.
function inputs.representatives(valueOf: (codepoint: number) -> unknown, extras: { read number }): { number }
	const seen: { [unknown]: boolean } = {}
	const result: { number } = {}
	inputs.eachCodepoint(function(codepoint)
		const value = valueOf(codepoint)
		if not seen[value] then
			seen[value] = true
			table.insert(result, codepoint)
		end
	end)
	for _, codepoint in extras do
		if not table.find(result, codepoint) then
			table.insert(result, codepoint)
		end
	end
	return result
end

--- One in four code points is of any kind, and the rest come from the pool, so that rare classes meet each other. Now and
--- then one repeats, for rules that count or that look past a run.
const function usualMix(random: Random, maxLen: number, source: Source): { number }
	const accepts = source.accepts
	const codepoints: { number } = {}
	for _ = 1, random(maxLen) do
		if random(4) == 1 then
			local codepoint = random(MAX_CODEPOINT + 1) - 1
			while
				(codepoint >= SURROGATE_START and codepoint <= SURROGATE_END)
				or (accepts ~= nil and not accepts(codepoint))
			do
				codepoint = random(MAX_CODEPOINT + 1) - 1
			end
			table.insert(codepoints, codepoint)
		else
			const codepoint = source.pool[random(#source.pool)]
			for _ = 1, if random(16) == 1 then random(8) else 1 do
				table.insert(codepoints, codepoint)
			end
		end
	end
	return codepoints
end

--- Writes the input lines of one mode.
function inputs.generate(options: Options, source: Source, writeLine: (string) -> ())
	const clip = source.clip
	const function write(text: string)
		writeLine(inputs.encodeLine(if clip then clip(text) else text))
	end

	if options.mode == "sweep" then
		const accepts = source.accepts
		const sweep = source.sweep
		inputs.eachCodepoint(function(codepoint)
			if accepts == nil or accepts(codepoint) then
				write(sweep(codepoint))
			end
		end)
		return
	end

	for _, text in source.corpus do
		write(text)
	end

	if options.mode == "exhaustive" then
		-- Every sequence of the pool up to maxLen long.
		const sequence: { number } = table.create(options.maxLen, 0)
		const function walk(depth: number, length: number)
			if depth > length then
				const text = utf8.char(table.unpack(sequence, 1, length))
				-- What a shortened text would test is a sequence too.
				if clip == nil or clip(text) == text then
					write(text)
				end
				return
			end
			for _, codepoint in source.pool do
				sequence[depth] = codepoint
				walk(depth + 1, length)
			end
		end
		for length = 1, options.maxLen do
			walk(1, length)
		end
		return
	end

	const random = inputs.newRandom(options.seed)
	const randomText = source.randomText
	for _ = 1, options.count do
		const codepoints = (if randomText then randomText(random) else nil) or usualMix(random, options.maxLen, source)
		write(utf8.char(table.unpack(codepoints)))
	end
end

--- Calls `produce` with a function that writes a line to a new file. It writes many lines at a time, because a system call
--- for each takes longer than the comparison.
function inputs.writeLines(filePath: string, produce: (writeLine: (line: string) -> ()) -> ())
	const handle = fs.open(filePath, "w+")
	const lines: { string } = {}
	const function flush()
		if #lines > 0 then
			fs.write(handle, table.concat(lines, "\n") .. "\n")
			table.clear(lines)
		end
	end
	produce(function(line)
		table.insert(lines, line)
		if #lines == LINES_PER_WRITE then
			flush()
		end
	end)
	flush()
	fs.close(handle)
end

--- Writes the texts of `inputPath` as `rewrite` changes them, and returns how many it changed.
function inputs.rewriteFile(inputPath: string, outputPath: string, rewrite: (text: string) -> string): number
	local changed = 0
	inputs.writeLines(outputPath, function(writeLine)
		for line in string.gmatch(fs.readFileToString(inputPath), "[^\n]+") do
			const rewritten = inputs.encodeLine(rewrite(inputs.decodeLine(line)))
			if rewritten ~= line then
				changed += 1
			end
			writeLine(rewritten)
		end
	end)
	return changed
end

--- Writes the output line of each input line: the line that the reference got for it, and after a tab each, what
--- `describe` returns for its text.
function inputs.processFile(
	inputPath: string,
	outputPath: string,
	describe: (text: string) -> { string },
	rewrite: ((text: string) -> string)?
)
	const sentLine: (text: string, line: string) -> string = if rewrite
		then function(text: string): string
			return inputs.encodeLine(rewrite(text))
		end
		else function(_: string, line: string): string
			return line
		end
	inputs.writeLines(outputPath, function(writeLine)
		for line in string.gmatch(fs.readFileToString(inputPath), "[^\n]+") do
			const text = inputs.decodeLine(line)
			writeLine(`{sentLine(text, line)}\t{table.concat(describe(text), "\t")}`)
		end
	end)
end

return table.freeze(inputs)

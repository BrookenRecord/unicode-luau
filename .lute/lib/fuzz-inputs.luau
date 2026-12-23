--- What every fuzz target shares: the line format, the random numbers, and how a pool of code points becomes texts.
---
--- Each input line is a base64 text (`-` for the empty text). Each output line is the input line and the results after
--- it, each after a tab.

const base64 = require("@unicode-core").base64
const fs = require("@std/fs")

const MAX_CODEPOINT = 0x10FFFF
const SURROGATE_START = 0xD800
const SURROGATE_END = 0xDFFF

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
	--- The code points that exhaustive texts, and most of random ones, are made of.
	pool: { number },
	--- Whether the reference can be compared on texts with this code point. All of them when absent.
	accepts: ((codepoint: number) -> boolean)?,
	--- The text that sweeps one code point. The code point alone when absent.
	sweep: ((codepoint: string) -> string)?,
	--- The code points of a random text, instead of the usual mix, or nil for the usual mix.
	randomText: ((random: Random) -> { number }?)?,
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

--- One in four code points is of any kind, and the rest come from the pool, so that rare classes meet each other.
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
			table.insert(codepoints, source.pool[random(#source.pool)])
		end
	end
	return codepoints
end

--- Writes the input lines of one mode.
function inputs.generate(options: Options, source: Source, writeLine: (string) -> ())
	const function write(text: string)
		writeLine(inputs.encodeLine(text))
	end

	if options.mode == "sweep" then
		const accepts = source.accepts
		const sweep = source.sweep
		inputs.eachCodepoint(function(codepoint)
			if accepts == nil or accepts(codepoint) then
				const character = utf8.char(codepoint)
				write(if sweep then sweep(character) else character)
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
				write(utf8.char(table.unpack(sequence, 1, length)))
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

--- Writes the output line of each input line: the line, and after a tab each, what `describe` returns for its text.
function inputs.processFile(inputPath: string, outputPath: string, describe: (text: string) -> { string })
	const handle = fs.open(outputPath, "w+")
	for line in string.gmatch(fs.readFileToString(inputPath), "[^\n]+") do
		fs.write(handle, `{line}\t{table.concat(describe(inputs.decodeLine(line)), "\t")}\n`)
	end
	fs.close(handle)
end

return table.freeze(inputs)

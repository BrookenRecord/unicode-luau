const base64 = require("@unicode-core").base64
const fs = require("@std/fs")
const segmenter = require("@unicode-segmentation")
const wordData = require("@unicode-segmentation/generated/word-data")

const BYTES_PER_RANGE = 8
const CODEPOINT_MASK = 0x1FFFFF
const CATEGORY_SHIFT = 21

const MAX_CODEPOINT = 0x10FFFF
const SURROGATE_START = 0xD800
const SURROGATE_END = 0xDFFF

type ExhaustiveOptions = {
	mode: "exhaustive",
	maxLen: number?,
}

type SweepOptions = {
	mode: "sweep",
}

type RandomOptions = {
	mode: "random",
	maxLen: number?,
	count: number?,
	seed: number?,
}

type GeneratorOptions = ExhaustiveOptions | SweepOptions | RandomOptions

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

	const decoded = base64.decode(buffer.fromstring(value))
	return buffer.tostring(decoded)
end

const function fromCodepoints(codepoints: { number }): string
	if #codepoints == 0 then
		return ""
	end

	return utf8.char(table.unpack(codepoints))
end

const function normalizeLine(line: string): string
	if string.byte(line, -1) == 13 then
		return string.sub(line, 1, -2)
	end

	return line
end

const function forEachLine(text: string, callback: (string) -> ()): ()
	for line in text:gmatch("[^\n]+") do
		callback(normalizeLine(line))
	end
end

const corpus = {
	"",
	"a",
	"0",
	"_",
	"foo_bar",
	"can't",
	"e.g.",
	"123,456",
	"a\r\nb",
	fromCodepoints({ 0x0061, 0x0301 }),
	fromCodepoints({ 0x0061, 0x0301, 0x0301 }),
	fromCodepoints({ 0x1F1FA, 0x1F1F8 }),
	fromCodepoints({ 0x1F469, 0x200D, 0x1F4BB }),
	fromCodepoints({ 0x000D, 0x000A }),
	fromCodepoints({ 0x0061, 0x200C, 0x0301 }),
}

const function emitValue(value: string, writeLine: (string) -> ())
	writeLine(encodeLine(value))
end

const function emitCorpus(writeLine: (string) -> ())
	for _, value in corpus do
		emitValue(value, writeLine)
	end
end

const function readRange(bufferData: buffer, index: number): (number, number, number)
	const offset = (index - 1) * BYTES_PER_RANGE
	const from = buffer.readu32(bufferData, offset)
	const packed = buffer.readu32(bufferData, offset + 4)
	const to = bit32.band(packed, CODEPOINT_MASK)
	const category = bit32.rshift(packed, CATEGORY_SHIFT)
	return from, to, category
end

const function buildCategoryIds(): { number }
	const ids = {}
	const seen = {}

	const rangeCount = buffer.len(wordData.rangeData) / BYTES_PER_RANGE
	for index = 1, rangeCount do
		const _, _, category = readRange(wordData.rangeData, index)
		if not seen[category] then
			seen[category] = true
			table.insert(ids, category)
		end
	end

	table.sort(ids, function(left: number, right: number): boolean
		return left < right
	end)

	return ids
end

const function buildRepresentatives(categoryIds: { number }): ({ [number]: { number } }, { [number]: number })
	const firstByCat = {}
	const lastByCat = {}
	const asciiByCat = {}

	const rangeCount = buffer.len(wordData.rangeData) / BYTES_PER_RANGE
	for index = 1, rangeCount do
		const from, to, category = readRange(wordData.rangeData, index)

		if firstByCat[category] == nil then
			firstByCat[category] = from
		end
		lastByCat[category] = to

		if asciiByCat[category] == nil and from <= 0x7F and to >= 0x00 then
			asciiByCat[category] = math.max(from, 0x00)
		end
	end

	const representatives = {}
	const primary = {}

	for _, category in categoryIds do
		const list = {}
		const function add(value: number?)
			if value == nil then
				return
			end
			for _, existing in list do
				if existing == value then
					return
				end
			end
			table.insert(list, value)
		end

		add(firstByCat[category])
		add(asciiByCat[category])
		add(lastByCat[category])

		representatives[category] = list

		const selected = asciiByCat[category] or firstByCat[category]
		if selected == nil then
			error(`Missing representative for category {category}`)
		end
		primary[category] = selected
	end

	return representatives, primary
end

const function emitCategorySequences(
	categoryIds: { number },
	primary: { [number]: number },
	maxLen: number,
	writeLine: (string) -> ()
)
	const sequence = table.create(maxLen) :: { number }

	const function walk(depth: number, targetLen: number)
		if depth > targetLen then
			emitValue(utf8.char(table.unpack(sequence, 1, targetLen)), writeLine)
			return
		end

		for _, category in categoryIds do
			sequence[depth] = primary[category]
			walk(depth + 1, targetLen)
		end
	end

	for length = 1, maxLen do
		walk(1, length)
	end
end

const function emitSingleCodepointSweep(writeLine: (string) -> ())
	for codepoint = 0, MAX_CODEPOINT do
		if codepoint < SURROGATE_START or codepoint > SURROGATE_END then
			emitValue(utf8.char(codepoint), writeLine)
		end
	end
end

const function randomCodepoint(): number
	const roll = math.random()
	if roll < 0.7 then
		return math.random(0x20, 0x7E)
	end

	if roll < 0.8 then
		return math.random(0x00, 0x1F)
	end

	if roll < 0.95 then
		local cp = math.random(0x80, 0xFFFF)
		while cp >= SURROGATE_START and cp <= SURROGATE_END do
			cp = math.random(0x80, 0xFFFF)
		end
		return cp
	end

	return math.random(0x10000, MAX_CODEPOINT)
end

const function randomString(maxLen: number): string
	const length = math.random(0, maxLen)
	if length == 0 then
		return ""
	end

	const codepoints = table.create(length)
	for index = 1, length do
		codepoints[index] = randomCodepoint()
	end

	return utf8.char(table.unpack(codepoints))
end

const function generate(options: GeneratorOptions, writeLine: (string) -> ())
	const mode = options.mode
	if mode == "exhaustive" then
		const maxLen = (options :: ExhaustiveOptions).maxLen or 5
		const categoryIds = buildCategoryIds()
		const _, primary = buildRepresentatives(categoryIds)

		emitCorpus(writeLine)
		emitCategorySequences(categoryIds, primary, maxLen, writeLine)
	elseif mode == "sweep" then
		emitSingleCodepointSweep(writeLine)
	else
		const randomOptions = options :: RandomOptions
		const count = randomOptions.count or 1000
		const seed = randomOptions.seed or os.time()
		const maxLen = randomOptions.maxLen or 32

		math.randomseed(seed)

		emitCorpus(writeLine)
		for _ = 1, count do
			emitValue(randomString(maxLen), writeLine)
		end
	end
end

const function parseArgs(rawArgs: { string }): GeneratorOptions
	const args = table.clone(rawArgs)
	if args[1] == "--" then
		table.remove(args, 1)
	end

	local mode = args[1]
	if mode == "exhaustive" or mode == "sweep" or mode == "random" then
		table.remove(args, 1)
	else
		mode = "random"
	end

	if mode == "exhaustive" then
		return {
			mode = "exhaustive",
			maxLen = tonumber(args[1]) or 5,
		}
	end

	if mode == "sweep" then
		return {
			mode = "sweep",
		}
	end

	return {
		mode = "random",
		count = tonumber(args[1]) or 1000,
		seed = tonumber(args[2]) or os.time(),
		maxLen = tonumber(args[3]) or 32,
	}
end

const function formatSegments(segments: { { segment: string, index: number, isWordLike: boolean } }): string
	if #segments == 0 then
		return ""
	end

	const output = table.create(#segments)
	for index, entry in segments do
		const wordLike = entry.isWordLike and "1" or "0"
		const encoded = encodeLine(entry.segment)
		output[index] = `{entry.index}:{wordLike}:{encoded}`
	end

	return table.concat(output, "|")
end

const function processLine(line: string, writeLine: (string) -> ())
	const input = decodeLine(line)
	const segments = segmenter.words(input)
	const output = formatSegments(segments)
	writeLine(line .. "\t" .. output)
end

const function processText(text: string, writeLine: (string) -> ())
	forEachLine(text, function(line)
		processLine(line, writeLine)
	end)
end

const function processFile(inputPath: string, outputPath: string)
	const contents = fs.readFileToString(inputPath)
	const handle = fs.open(outputPath, "w+")
	processText(contents, function(line)
		fs.write(handle, line .. "\n")
	end)
	fs.close(handle)
end

return {
	decodeLine = decodeLine,
	encodeLine = encodeLine,
	generate = generate,
	parseArgs = parseArgs,
	processFile = processFile,
	processText = processText,
}

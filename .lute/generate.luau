-- Run with: lute run generate
-- Unicode data files live in unicode-data/ and are refreshed with: lute run fetch-data

const fs = require("@std/fs")
const path = require("@std/path")
const process = require("@std/process")

const config = require("./lib/config")
const rangeTable = require("@unicode-core").rangeTable
const emitModule = require("./lib/emit-module")
const generateBidi = require("./lib/generate-bidi")
const generateCasemap = require("./lib/generate-casemap")
const generateLinebreak = require("./lib/generate-linebreak")
const generateNormalization = require("./lib/generate-normalization")
const generateProperties = require("./lib/generate-properties")
const generateWidth = require("./lib/generate-width")
const parseProperties = require("./lib/parse-properties").parseProperties
const parseTests = require("./lib/parse-tests").parseTestData

type Range = {
	from: number,
	to: number,
	category: number,
}

--- Joins path parts into one string.
const function file(...: string): string
	return path.format(path.join(...))
end

const SEGMENTATION_GENERATED = file("packages", "segmentation", "src", "generated")
const SEGMENTATION_TESTS = file("packages", "segmentation", "tests")
const PROPERTIES_GENERATED = file("packages", "properties", "src", "generated")
const LINEBREAK_GENERATED = file("packages", "linebreak", "src", "generated")
const LINEBREAK_TESTS = file("packages", "linebreak", "tests")
const BIDI_GENERATED = file("packages", "bidi", "src", "generated")
const NORMALIZATION_GENERATED = file("packages", "normalization", "src", "generated")
const CASEMAP_GENERATED = file("packages", "casemap", "src", "generated")
const WIDTH_GENERATED = file("packages", "width", "src", "generated")

const SURROGATE_START = 0xD800
const SURROGATE_END = 0xDFFF

const GRAPHEME_CATEGORIES = {
	"Any",
	"CR",
	"Control",
	"Extend",
	"Extended_Pictographic",
	"L",
	"LF",
	"LV",
	"LVT",
	"Prepend",
	"Regional_Indicator",
	"SpacingMark",
	"T",
	"V",
	"ZWJ",
}

const WORD_CATEGORIES = {
	"Any",
	"ALetter",
	"CR",
	"Double_Quote",
	"Extend",
	"ExtendNumLet",
	"Format",
	"Hebrew_Letter",
	"Katakana",
	"LF",
	"MidLetter",
	"MidNum",
	"MidNumLet",
	"Newline",
	"Numeric",
	"Regional_Indicator",
	"Single_Quote",
	"WSegSpace",
	"ZWJ",
}

const SENTENCE_CATEGORIES = {
	"Any",
	"ATerm",
	"CR",
	"Close",
	"Extend",
	"Format",
	"LF",
	"Lower",
	"Numeric",
	"OLetter",
	"SContinue",
	"STerm",
	"Sep",
	"Sp",
	"Upper",
}

const ALPHABETIC_CATEGORIES = {
	"Any",
	"Alphabetic",
}

const NUMERIC_CATEGORIES = {
	"Any",
	"Numeric",
}

const INCB_CATEGORIES = {
	"Any",
	"Consonant",
	"Linker",
}

const function ensureDirectory(directory: string)
	if not fs.exists(directory) then
		fs.createDirectory(directory, { makeParents = true })
	end
end

const function readUnicodeFile(relativePath: string): string
	const filePath = file(config.UNICODE_DATA_DIR, relativePath)
	if not fs.exists(filePath) then
		error(`Missing Unicode data file: {filePath}. Run 'lute run fetch-data' to download.`)
	end

	return fs.readFileToString(filePath)
end

const function filterSurrogates(ranges: { { from: number, to: number } }): { { from: number, to: number } }
	const filtered = {}
	for _, range in ranges do
		if range.to < SURROGATE_START or range.from > SURROGATE_END then
			table.insert(filtered, range)
		else
			if range.from < SURROGATE_START then
				table.insert(filtered, { from = range.from, to = SURROGATE_START - 1 })
			end
			if range.to > SURROGATE_END then
				table.insert(filtered, { from = SURROGATE_END + 1, to = range.to })
			end
		end
	end

	return filtered
end

const function mergeRanges(ranges: { { from: number, to: number } }): { { from: number, to: number } }
	table.sort(ranges, function(a: { from: number, to: number }, b: { from: number, to: number }): boolean
		if a.from == b.from then
			return a.to < b.to
		end

		return a.from < b.from
	end)

	const merged = {}
	for _, range in ranges do
		const last = merged[#merged]
		if last and range.from <= (last.to + 1) then
			if range.to > last.to then
				last.to = range.to
			end
		else
			table.insert(merged, { from = range.from, to = range.to })
		end
	end

	return merged
end

const function subtractRanges(
	source: { { from: number, to: number } },
	toRemove: { { from: number, to: number } }
): { { from: number, to: number } }
	if #toRemove == 0 then
		return source
	end

	const output = {}
	local removeIndex = 1

	for _, range in source do
		local start = range.from
		const finish = range.to

		while removeIndex <= #toRemove and toRemove[removeIndex].to < start do
			removeIndex += 1
		end

		local scanIndex = removeIndex
		while scanIndex <= #toRemove and toRemove[scanIndex].from <= finish do
			const removal = toRemove[scanIndex]
			if removal.from > start then
				table.insert(output, { from = start, to = removal.from - 1 })
			end

			start = math.max(start, removal.to + 1)
			if start > finish then
				break
			end

			scanIndex += 1
		end

		if start <= finish then
			table.insert(output, { from = start, to = finish })
		end
	end

	return output
end

--- Fails when a break property file has a value that its category list lacks, or lacks one that the list has, as a new
--- Unicode version may. `elsewhere` names the categories that do not come from the file.
const function checkCategories(
	file: string,
	props: { [string]: { { from: number, to: number } } },
	categories: { string },
	elsewhere: { [string]: boolean }
)
	const listed: { [string]: boolean } = {}
	for _, category in categories do
		listed[category] = true
		if props[category] == nil and not elsewhere[category] then
			error(`{file} has no {category}, which the generator lists`, 0)
		end
	end
	for value in props do
		if not listed[value] then
			error(`{file} has {value}, which the generator does not list`, 0)
		end
	end
end

const function buildRanges(
	props: { [string]: { { from: number, to: number } } },
	categories: { string },
	overrides: { name: string, ranges: { { from: number, to: number } } }?
): { Range }
	const output = {}

	for index, category in categories do
		if index == 1 then
			continue
		end

		const ranges = props[category]
		if ranges == nil then
			continue
		end

		local normalized = ranges
		if overrides and category ~= overrides.name then
			normalized = subtractRanges(normalized, overrides.ranges)
		end

		for _, range in normalized do
			table.insert(output, {
				from = range.from,
				to = range.to,
				category = index - 1,
			})
		end
	end

	return output
end

const function emitBreakModule(outputPath: string, categories: { string }, ranges: { Range })
	const rangeBuffer = rangeTable.packRanges(ranges)
	const asciiBuffer = rangeTable.buildAsciiTable(rangeBuffer)
	emitModule.emitDataModule(outputPath, {
		categories = categories,
		rangeBuffer = rangeBuffer,
		asciiBuffer = asciiBuffer,
	})
end

const function renderTestDataBlock(name: string, cases: { { input: string, expected: { string } } }): { string }
	const lines = { "\t" .. name .. " = {" }
	for _, entry in cases do
		const expectedParts = table.create(#entry.expected)
		for index, value in entry.expected do
			expectedParts[index] = string.format("%q", value)
		end

		table.insert(lines, "\t\t{")
		table.insert(lines, string.format("\t\t\tinput = %q,", entry.input))
		table.insert(lines, "\t\t\texpected = { " .. table.concat(expectedParts, ", ") .. " },")
		table.insert(lines, "\t\t},")
	end
	table.insert(lines, "\t},")

	return lines
end

const function emitTestData(
	outputPath: string,
	grapheme: { { input: string, expected: { string } } },
	word: { { input: string, expected: { string } } },
	sentence: { { input: string, expected: { string } } }
)
	const lines = {
		"-- This file is @generated by .lute/generate.luau. Do not edit.",
		"return {",
	}

	for _, line in renderTestDataBlock("grapheme", grapheme) do
		table.insert(lines, line)
	end
	for _, line in renderTestDataBlock("word", word) do
		table.insert(lines, line)
	end
	for _, line in renderTestDataBlock("sentence", sentence) do
		table.insert(lines, line)
	end

	table.insert(lines, "}")
	fs.writeStringToFile(outputPath, table.concat(lines, "\n"))
end

const function main()
	ensureDirectory(SEGMENTATION_GENERATED)
	ensureDirectory(SEGMENTATION_TESTS)

	const graphemeData = readUnicodeFile("auxiliary/GraphemeBreakProperty.txt")
	const emojiData = readUnicodeFile("emoji/emoji-data.txt")
	const wordData = readUnicodeFile("auxiliary/WordBreakProperty.txt")
	const sentenceData = readUnicodeFile("auxiliary/SentenceBreakProperty.txt")
	const derivedCoreData = readUnicodeFile("DerivedCoreProperties.txt")
	const derivedGeneralData = readUnicodeFile("extracted/DerivedGeneralCategory.txt")

	const graphemeProps = parseProperties(graphemeData)
	const emojiProps = parseProperties(emojiData, { "Extended_Pictographic" })
	const wordProps = parseProperties(wordData)
	const sentenceProps = parseProperties(sentenceData)
	const derivedCoreProps = parseProperties(derivedCoreData, { "InCB=Consonant", "InCB=Linker", "Alphabetic" })
	const derivedGeneralProps = parseProperties(derivedGeneralData, { "Nd", "Nl", "No" })

	checkCategories("GraphemeBreakProperty.txt", graphemeProps, GRAPHEME_CATEGORIES, {
		Any = true,
		Extended_Pictographic = true,
	})
	checkCategories("WordBreakProperty.txt", wordProps, WORD_CATEGORIES, { Any = true })
	checkCategories("SentenceBreakProperty.txt", sentenceProps, SENTENCE_CATEGORIES, { Any = true })

	if graphemeProps.Control then
		graphemeProps.Control = filterSurrogates(graphemeProps.Control)
	end

	const extendedRanges: { { from: number, to: number } } = emojiProps.Extended_Pictographic or {}
	const graphemeRanges = buildRanges(graphemeProps, GRAPHEME_CATEGORIES, {
		name = "Extended_Pictographic",
		ranges = extendedRanges,
	})

	for _, range in extendedRanges do
		table.insert(graphemeRanges, {
			from = range.from,
			to = range.to,
			category = 4,
		})
	end

	emitBreakModule(file(SEGMENTATION_GENERATED, "grapheme-data.luau"), GRAPHEME_CATEGORIES, graphemeRanges)

	const emojiRanges = buildRanges({ Extended_Pictographic = extendedRanges }, { "Any", "Extended_Pictographic" })
	emitBreakModule(file(SEGMENTATION_GENERATED, "emoji-data.luau"), { "Any", "Extended_Pictographic" }, emojiRanges)

	const incbRanges = buildRanges({
		Consonant = derivedCoreProps.Consonant or {},
		Linker = derivedCoreProps.Linker or {},
	}, INCB_CATEGORIES)
	emitBreakModule(file(SEGMENTATION_GENERATED, "incb-data.luau"), INCB_CATEGORIES, incbRanges)

	const alphabeticRanges = buildRanges({ Alphabetic = derivedCoreProps.Alphabetic or {} }, ALPHABETIC_CATEGORIES)
	emitBreakModule(file(SEGMENTATION_GENERATED, "alphabetic-data.luau"), ALPHABETIC_CATEGORIES, alphabeticRanges)

	const numericSource = {}
	for _, key in { "Nd", "Nl", "No" } do
		const ranges = derivedGeneralProps[key]
		if ranges then
			for _, range in ranges do
				table.insert(numericSource, range)
			end
		end
	end

	const numericRanges: { Range } = {}
	for _, range in mergeRanges(numericSource) do
		table.insert(numericRanges, {
			from = range.from,
			to = range.to,
			category = 1,
		})
	end

	emitBreakModule(file(SEGMENTATION_GENERATED, "numeric-data.luau"), NUMERIC_CATEGORIES, numericRanges)

	const wordRanges = buildRanges(wordProps, WORD_CATEGORIES)
	emitBreakModule(file(SEGMENTATION_GENERATED, "word-data.luau"), WORD_CATEGORIES, wordRanges)

	const sentenceRanges = buildRanges(sentenceProps, SENTENCE_CATEGORIES)
	emitBreakModule(file(SEGMENTATION_GENERATED, "sentence-data.luau"), SENTENCE_CATEGORIES, sentenceRanges)

	const graphemeTests = parseTests(readUnicodeFile("auxiliary/GraphemeBreakTest.txt"))
	const wordTests = parseTests(readUnicodeFile("auxiliary/WordBreakTest.txt"))
	const sentenceTests = parseTests(readUnicodeFile("auxiliary/SentenceBreakTest.txt"))

	const testDataPath = file(SEGMENTATION_TESTS, "test-data.luau")
	emitTestData(testDataPath, graphemeTests, wordTests, sentenceTests)

	ensureDirectory(PROPERTIES_GENERATED)
	generateProperties.generate(readUnicodeFile, PROPERTIES_GENERATED)

	ensureDirectory(LINEBREAK_GENERATED)
	ensureDirectory(LINEBREAK_TESTS)
	const linebreakPaths = generateLinebreak.generate(readUnicodeFile, LINEBREAK_GENERATED, LINEBREAK_TESTS)

	ensureDirectory(BIDI_GENERATED)
	const bidiPaths = generateBidi.generate(readUnicodeFile, BIDI_GENERATED)

	ensureDirectory(NORMALIZATION_GENERATED)
	const normalizationPaths = generateNormalization.generate(readUnicodeFile, NORMALIZATION_GENERATED)

	ensureDirectory(CASEMAP_GENERATED)
	const casemapPaths = generateCasemap.generate(readUnicodeFile, CASEMAP_GENERATED)

	ensureDirectory(WIDTH_GENERATED)
	const widthPath = generateWidth.generate(readUnicodeFile, WIDTH_GENERATED)

	-- Committed files are formatted, so format the output too: a run on unchanged data then changes nothing.
	const formatArgs = { "stylua", SEGMENTATION_GENERATED, testDataPath, PROPERTIES_GENERATED }
	table.move(linebreakPaths, 1, #linebreakPaths, #formatArgs + 1, formatArgs)
	table.move(bidiPaths, 1, #bidiPaths, #formatArgs + 1, formatArgs)
	table.move(normalizationPaths, 1, #normalizationPaths, #formatArgs + 1, formatArgs)
	table.move(casemapPaths, 1, #casemapPaths, #formatArgs + 1, formatArgs)
	table.insert(formatArgs, widthPath)
	const formatted = process.run(formatArgs, { stdio = "inherit" })
	if not formatted.ok then
		error("stylua failed on the generated files")
	end
end

main()

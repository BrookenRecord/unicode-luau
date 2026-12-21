-- Run with: lute run generate
-- Unicode data files live in unicode-data/ and are refreshed with: lute run fetch-data

local fs = require("@std/fs")
local path = require("@std/path")
local process = require("@std/process")

local config = require("./lib/config")
local rangeTable = require("@unicode-core").rangeTable
local emitModule = require("./lib/emit-module")
local parseProperties = require("./lib/parse-properties").parseProperties
local parseTests = require("./lib/parse-tests").parseTestData

type Range = {
	from: number,
	to: number,
	category: number,
}

local SEGMENTATION_GENERATED = path.join("packages", "segmentation", "src", "generated")
local SEGMENTATION_TESTS = path.join("packages", "segmentation", "tests")

local SURROGATE_START = 0xD800
local SURROGATE_END = 0xDFFF

local GRAPHEME_CATEGORIES = {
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

local WORD_CATEGORIES = {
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

local SENTENCE_CATEGORIES = {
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

local ALPHABETIC_CATEGORIES = {
	"Any",
	"Alphabetic",
}

local NUMERIC_CATEGORIES = {
	"Any",
	"Numeric",
}

local INCB_CATEGORIES = {
	"Any",
	"Consonant",
	"Linker",
}

local function ensureDirectory(directory: string)
	if not fs.exists(directory) then
		fs.createDirectory(directory, { makeParents = true })
	end
end

local function readUnicodeFile(relativePath: string): string
	local filePath = path.join(config.UNICODE_DATA_DIR, relativePath)
	if not fs.exists(filePath) then
		error(`Missing Unicode data file: {filePath}. Run 'lute run fetch-data' to download.`)
	end

	return fs.readFileToString(filePath)
end

local function filterSurrogates(ranges: { { from: number, to: number } }): { { from: number, to: number } }
	local filtered = {}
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

local function mergeRanges(ranges: { { from: number, to: number } }): { { from: number, to: number } }
	table.sort(ranges, function(a, b)
		if a.from == b.from then
			return a.to < b.to
		end

		return a.from < b.from
	end)

	local merged = {}
	for _, range in ranges do
		local last = merged[#merged]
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

local function subtractRanges(
	source: { { from: number, to: number } },
	toRemove: { { from: number, to: number } }
): { { from: number, to: number } }
	if #toRemove == 0 then
		return source
	end

	local output = {}
	local removeIndex = 1

	for _, range in source do
		local start = range.from
		local finish = range.to

		while removeIndex <= #toRemove and toRemove[removeIndex].to < start do
			removeIndex += 1
		end

		local scanIndex = removeIndex
		while scanIndex <= #toRemove and toRemove[scanIndex].from <= finish do
			local removal = toRemove[scanIndex]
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

local function buildRanges(
	props: { [string]: { { from: number, to: number } } },
	categories: { string },
	overrides: { name: string, ranges: { { from: number, to: number } } }?
): { Range }
	local output = {}

	for index, category in categories do
		if index == 1 then
			continue
		end

		local ranges = props[category]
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

local function emitBreakModule(outputPath: string, categories: { string }, ranges: { Range })
	local rangeBuffer = rangeTable.packRanges(ranges)
	local asciiBuffer = rangeTable.buildAsciiTable(rangeBuffer)
	emitModule.emitDataModule(outputPath, {
		categories = categories,
		rangeBuffer = rangeBuffer,
		asciiBuffer = asciiBuffer,
	})
end

local function renderTestDataBlock(name: string, cases: { { input: string, expected: { string } } }): { string }
	local lines = { "\t" .. name .. " = {" }
	for _, entry in cases do
		local expectedParts = table.create(#entry.expected)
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

local function emitTestData(
	outputPath: string,
	grapheme: { { input: string, expected: { string } } },
	word: { { input: string, expected: { string } } },
	sentence: { { input: string, expected: { string } } }
)
	local lines = {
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

local function main()
	ensureDirectory(SEGMENTATION_GENERATED)
	ensureDirectory(SEGMENTATION_TESTS)

	local graphemeData = readUnicodeFile("auxiliary/GraphemeBreakProperty.txt")
	local emojiData = readUnicodeFile("emoji/emoji-data.txt")
	local wordData = readUnicodeFile("auxiliary/WordBreakProperty.txt")
	local sentenceData = readUnicodeFile("auxiliary/SentenceBreakProperty.txt")
	local derivedCoreData = readUnicodeFile("DerivedCoreProperties.txt")
	local derivedGeneralData = readUnicodeFile("extracted/DerivedGeneralCategory.txt")

	local graphemeProps = parseProperties(graphemeData)
	local emojiProps = parseProperties(emojiData, { "Extended_Pictographic" })
	local wordProps = parseProperties(wordData)
	local sentenceProps = parseProperties(sentenceData)
	local derivedCoreProps = parseProperties(derivedCoreData, { "InCB=Consonant", "InCB=Linker", "Alphabetic" })
	local derivedGeneralProps = parseProperties(derivedGeneralData, { "Nd", "Nl", "No" })

	if graphemeProps.Control then
		graphemeProps.Control = filterSurrogates(graphemeProps.Control)
	end

	local extendedRanges: { { from: number, to: number } } = emojiProps.Extended_Pictographic or {}
	local graphemeRanges = buildRanges(graphemeProps, GRAPHEME_CATEGORIES, {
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

	emitBreakModule(path.join(SEGMENTATION_GENERATED, "grapheme-data.luau"), GRAPHEME_CATEGORIES, graphemeRanges)

	local emojiRanges = buildRanges({ Extended_Pictographic = extendedRanges }, { "Any", "Extended_Pictographic" })
	emitBreakModule(
		path.join(SEGMENTATION_GENERATED, "emoji-data.luau"),
		{ "Any", "Extended_Pictographic" },
		emojiRanges
	)

	local incbRanges = buildRanges({
		Consonant = derivedCoreProps.Consonant or {},
		Linker = derivedCoreProps.Linker or {},
	}, INCB_CATEGORIES)
	emitBreakModule(path.join(SEGMENTATION_GENERATED, "incb-data.luau"), INCB_CATEGORIES, incbRanges)

	local alphabeticRanges = buildRanges({ Alphabetic = derivedCoreProps.Alphabetic or {} }, ALPHABETIC_CATEGORIES)
	emitBreakModule(path.join(SEGMENTATION_GENERATED, "alphabetic-data.luau"), ALPHABETIC_CATEGORIES, alphabeticRanges)

	local numericSource = {}
	for _, key in { "Nd", "Nl", "No" } do
		local ranges = derivedGeneralProps[key]
		if ranges then
			for _, range in ranges do
				table.insert(numericSource, range)
			end
		end
	end

	local numericRanges: { Range } = {}
	for _, range in mergeRanges(numericSource) do
		table.insert(numericRanges, {
			from = range.from,
			to = range.to,
			category = 1,
		})
	end

	emitBreakModule(path.join(SEGMENTATION_GENERATED, "numeric-data.luau"), NUMERIC_CATEGORIES, numericRanges)

	local wordRanges = buildRanges(wordProps, WORD_CATEGORIES)
	emitBreakModule(path.join(SEGMENTATION_GENERATED, "word-data.luau"), WORD_CATEGORIES, wordRanges)

	local sentenceRanges = buildRanges(sentenceProps, SENTENCE_CATEGORIES)
	emitBreakModule(path.join(SEGMENTATION_GENERATED, "sentence-data.luau"), SENTENCE_CATEGORIES, sentenceRanges)

	local graphemeTests = parseTests(readUnicodeFile("auxiliary/GraphemeBreakTest.txt"))
	local wordTests = parseTests(readUnicodeFile("auxiliary/WordBreakTest.txt"))
	local sentenceTests = parseTests(readUnicodeFile("auxiliary/SentenceBreakTest.txt"))

	local testDataPath = path.join(SEGMENTATION_TESTS, "test-data.luau")
	emitTestData(testDataPath, graphemeTests, wordTests, sentenceTests)

	-- Committed files are formatted, so format the output too: a run on unchanged data then changes nothing.
	local formatted = process.run(
		{ "stylua", path.format(SEGMENTATION_GENERATED), path.format(testDataPath) },
		{ stdio = "inherit" }
	)
	if not formatted.ok then
		error("stylua failed on the generated files")
	end
end

main()

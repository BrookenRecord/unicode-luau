const fs = require("@std/fs")
const test = require("@std/test")

const unicodeCore = require("@unicode-core")

const base64 = unicodeCore.base64
const core = unicodeCore.rangeTable

const parseProperties = require("../lib/parse-properties").parseProperties
const parseTests = require("../lib/parse-tests").parseTestData
const emitModule = require("../lib/emit-module")

const function readUnicodeFile(relativePath: string): string
	const path = "unicode-data/" .. relativePath
	return fs.readFileToString(path)
end

test.suite("CodegenPipeline", function(suite)
	suite:case("base64RoundTrip", function(assert)
		const input = buffer.fromstring("Hello, Luau!")
		const encoded = base64.encode(input)
		const decoded = base64.decode(encoded)

		assert.eq(buffer.tostring(decoded), "Hello, Luau!")
	end)

	suite:case("packRangesAndLookup", function(assert)
		const data = readUnicodeFile("auxiliary/WordBreakProperty.txt")
		const props = parseProperties(data)

		assert.that(props.ALetter)
		assert.that(props.Numeric)
		assert.that(props.LF)
		assert.that(props.CR)

		const ranges = {}
		const function addRanges(name: string, category: number)
			for _, range in props[name] do
				table.insert(ranges, {
					from = range.from,
					to = range.to,
					category = category,
				})
			end
		end

		addRanges("ALetter", 1)
		addRanges("Numeric", 2)
		addRanges("LF", 3)
		addRanges("CR", 4)

		const packed = core.packRanges(ranges)
		assert.eq(core.lookupCategory(packed, string.byte("A")), 1)
		assert.eq(core.lookupCategory(packed, string.byte("0")), 2)
		assert.eq(core.lookupCategory(packed, 0x0A), 3)
		assert.eq(core.lookupCategory(packed, 0x0D), 4)

		const ascii = core.buildAsciiTable(packed)
		assert.eq(buffer.readu8(ascii, (string.byte("A"))), 1)
	end)

	suite:case("parseTestDataReadsEveryCase", function(assert)
		for _, name in { "Grapheme", "Word", "Sentence", "Line" } do
			const data = readUnicodeFile(`auxiliary/{name}BreakTest.txt`)
			assert.eq(#parseTests(data), tonumber(string.match(data, "\n# Lines: (%d+)")))
		end
	end)

	suite:case("parsersRefuseWhatTheyCannotRead", function(assert)
		assert.eq((pcall(parseTests, "÷ 0061 ÷ 00G1 ÷\n")), false)
		assert.eq((pcall(parseTests, "÷ D800 ÷\n")), false)
		assert.eq((pcall(parseProperties, "0041..005A : ALetter\n", nil)), false)
		assert.eq((pcall(parseProperties, "00G1 ; ALetter\n", nil)), false)
		assert.eq((pcall(parseProperties, "# @missing: 0000..10FFFF Other\n", nil)), false)
		assert.eq(parseProperties("0041..005A ; ALetter # comment\n\n").ALetter[1].to, 0x5A)
	end)

	suite:case("parseTestDataStartingWithNoBreak", function(assert)
		-- Line break cases start with × (LB2), not ÷.
		const cases = parseTests("× 0061 × 0020 ÷ 0062 ÷\t# comment\n÷ 0063 ÷ 0064 ÷\n")

		assert.eq(#cases, 2)
		assert.eq(cases[1].expected, { "a ", "b" })
		assert.eq(cases[1].input, "a b")
		assert.eq(cases[2].expected, { "c", "d" })
	end)

	suite:case("emitModuleFormat", function(assert)
		const packed = core.packRanges({
			{ from = 0x41, to = 0x5A, category = 1 },
		})
		const ascii = core.buildAsciiTable(packed)
		const content = emitModule.renderDataModule({
			categories = { "Any", "ALetter" },
			rangeBuffer = packed,
			asciiBuffer = ascii,
		})

		-- The tables it holds, decoded, are the ones that went in.
		const encodedRanges = string.match(content, 'rangeData%s*=%s*base64%.decode%(buffer%.fromstring%("([^"]*)"%)%)')
		const encodedAscii = string.match(content, 'asciiData%s*=%s*base64%.decode%(buffer%.fromstring%("([^"]*)"%)%)')
		assert.eq(buffer.tostring(base64.decode(buffer.fromstring(encodedRanges or ""))), buffer.tostring(packed))
		assert.eq(buffer.tostring(base64.decode(buffer.fromstring(encodedAscii or ""))), buffer.tostring(ascii))
		const any, letter = string.find(content, "Any = 0", 1, true), string.find(content, "ALetter = 1", 1, true)
		assert.that(any ~= nil and letter ~= nil)
	end)
end)

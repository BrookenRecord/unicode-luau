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

	suite:case("parseTestData", function(assert)
		const data = readUnicodeFile("auxiliary/GraphemeBreakTest.txt")
		const cases = parseTests(data)

		assert.that(#cases > 0)
		assert.that(#cases[1].expected > 0)
		assert.eq(cases[1].input, table.concat(cases[1].expected))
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

		assert.that(content:find("categories", 1, true) ~= nil)
		assert.that(content:find("rangeData", 1, true) ~= nil)
	end)
end)

local fs = require("@std/fs")
local test = require("@std/test")

local unicodeCore = require("@unicode-core")

local base64 = unicodeCore.base64
local core = unicodeCore.rangeTable

local parseProperties = require("../lib/parse-properties").parseProperties
local parseTests = require("../lib/parse-tests").parseTestData
local emitModule = require("../lib/emit-module")

local function readUnicodeFile(relativePath: string): string
	local path = "unicode-data/" .. relativePath
	return fs.readFileToString(path)
end

test.suite("CodegenPipeline", function(suite)
	suite:case("base64RoundTrip", function(assert)
		local input = buffer.fromstring("Hello, Luau!")
		local encoded = base64.encode(input)
		local decoded = base64.decode(encoded)

		assert.eq(buffer.tostring(decoded), "Hello, Luau!")
	end)

	suite:case("packRangesAndLookup", function(assert)
		local data = readUnicodeFile("auxiliary/WordBreakProperty.txt")
		local props = parseProperties(data)

		assert.that(props.ALetter)
		assert.that(props.Numeric)
		assert.that(props.LF)
		assert.that(props.CR)

		local ranges = {}
		local function addRanges(name: string, category: number)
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

		local packed = core.packRanges(ranges)
		assert.eq(core.lookupCategory(packed, string.byte("A")), 1)
		assert.eq(core.lookupCategory(packed, string.byte("0")), 2)
		assert.eq(core.lookupCategory(packed, 0x0A), 3)
		assert.eq(core.lookupCategory(packed, 0x0D), 4)

		local ascii = core.buildAsciiTable(packed)
		assert.eq(buffer.readu8(ascii, string.byte("A")), 1)
	end)

	suite:case("parseTestData", function(assert)
		local data = readUnicodeFile("auxiliary/GraphemeBreakTest.txt")
		local cases = parseTests(data)

		assert.that(#cases > 0)
		assert.that(#cases[1].expected > 0)
		assert.eq(cases[1].input, table.concat(cases[1].expected))
	end)

	suite:case("emitModuleFormat", function(assert)
		local packed = core.packRanges({
			{ from = 0x41, to = 0x5A, category = 1 },
		})
		local ascii = core.buildAsciiTable(packed)
		local content = emitModule.renderDataModule({
			categories = { "Any", "ALetter" },
			rangeBuffer = packed,
			asciiBuffer = ascii,
		})

		assert.that(content:find("categories", 1, true) ~= nil)
		assert.that(content:find("rangeData", 1, true) ~= nil)
	end)
end)

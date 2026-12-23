--- The generated data against the Unicode files it comes from, read at test time.

const test = require("@std/test")

const bidi = require("@unicode-bidi")
const bidiData = require("@unicode-bidi/generated/bidi-data")
const rangeTable = require("@unicode-core").rangeTable
const unicodeData = require("./unicodeData")

const classes = bidi.BidiClass

const function valueOf(codepoint: number): number
	return rangeTable.lookupCategoryWithAscii(bidiData.asciiData, bidiData.rangeData, codepoint)
end

--- The fields of each entry of a Unicode data file: the code point, then the rest.
const function entries(file: string): { { codepoint: number, fields: { string } } }
	const result = {}
	for _, line in unicodeData.lines(file) do
		const fields: { string } = {}
		for field in string.gmatch(line.text .. ";", "%s*([^;]-)%s*;") do
			table.insert(fields, field)
		end
		const codepoint = tonumber(table.remove(fields, 1), 16)
		if codepoint == nil then
			error(`{file} line {line.number}: no code point`)
		end
		table.insert(result, { codepoint = codepoint, fields = fields })
	end
	return result
end

--- The `@missing` lines give long value names.
const SHORT_NAMES: { [string]: string } = {
	Left_To_Right = "L",
	Right_To_Left = "R",
	Arabic_Letter = "AL",
	European_Terminator = "ET",
	Boundary_Neutral = "BN",
}

test.suite("BidiData", function(suite)
	suite:case("codePointsOutsideTheRange", function(assert)
		for _, codepoint in { -1, 0x110000, 0x7FFFFFFF } do
			assert.eq(bidi.bidiClass(codepoint), classes.L)
			assert.eq(bidi.mirror(codepoint), nil)
		end
	end)

	suite:case("bidiClass", function(assert)
		const values = unicodeData.values("extracted/DerivedBidiClass.txt")
		const numbers = classes :: { [string]: number }
		assert.eq(
			unicodeData.firstDifference(bidi.bidiClass, function(codepoint)
				const value = values[codepoint]
				return numbers[SHORT_NAMES[value] or value]
			end),
			nil
		)
	end)

	-- DerivedBidiClass.txt leaves these unassigned code points to its `@missing` lines.
	suite:case("unassignedDefaults", function(assert)
		assert.eq(bidi.bidiClass(0x05FF), classes.R)
		assert.eq(bidi.bidiClass(0x07BF), classes.AL)
		assert.eq(bidi.bidiClass(0x20CF), classes.ET)
		assert.eq(bidi.bidiClass(0x10FFFD), classes.L)
	end)

	suite:case("brackets", function(assert)
		local count = 0
		for _, entry in entries("BidiBrackets.txt") do
			count += 1
			const codepoint = entry.codepoint
			assert.eq(bidiData.pairedBracket[codepoint], tonumber(entry.fields[1], 16))
			const flag = if entry.fields[2] == "o" then bidiData.flags.OPEN_BRACKET else bidiData.flags.CLOSE_BRACKET
			assert.eq(bit32.band(valueOf(codepoint), bidiData.flags.OPEN_BRACKET + bidiData.flags.CLOSE_BRACKET), flag)
		end
		local generated = 0
		for _ in bidiData.pairedBracket do
			generated += 1
		end
		assert.eq(generated, count)
	end)

	suite:case("mirroring", function(assert)
		local count = 0
		for _, entry in entries("BidiMirroring.txt") do
			count += 1
			assert.eq(bidi.mirror(entry.codepoint), tonumber(entry.fields[1], 16))
		end
		local generated = 0
		for _ in bidiData.mirror do
			generated += 1
		end
		assert.eq(generated, count)
		assert.eq(bidi.mirror(0x0061), nil)
	end)
end)

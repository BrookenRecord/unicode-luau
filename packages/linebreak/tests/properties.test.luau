--- The line break table carries flags for East_Asian_Width, General_Category and Extended_Pictographic instead of
--- depending on unicode-properties, which would add every property's data to the package. These tests keep the flags
--- in step with unicode-properties for every code point.

const test = require("@std/test")

const properties = require("@unicode-properties")
const rangeTable = require("@unicode-core").rangeTable

const lineBreakData = require("@unicode-linebreak/generated/line-break-data")

const MAX_CODEPOINT = 0x10FFFF

const classes = lineBreakData.classes
const flags = lineBreakData.flags

const EAST_ASIAN: { [string]: boolean } = { F = true, W = true, H = true }

const function valueOf(codepoint: number): number
	return rangeTable.lookupCategoryWithAscii(lineBreakData.asciiData, lineBreakData.rangeData, codepoint)
end

const function has(value: number, flag: number): boolean
	return bit32.band(value, flag) ~= 0
end

--- Returns the first code point where `expected` and the flag disagree, or nil.
const function firstMismatch(flag: number, expected: (codepoint: number, class: number) -> boolean): string?
	for codepoint = 0, MAX_CODEPOINT do
		const value = valueOf(codepoint)
		if has(value, flag) ~= expected(codepoint, bit32.band(value, lineBreakData.CLASS_MASK)) then
			return string.format("U+%04X", codepoint)
		end
	end
	return nil
end

test.suite("LineBreakFlagsMatchProperties", function(suite)
	suite:case("eastAsian", function(assert)
		assert.eq(
			firstMismatch(flags.EAST_ASIAN, function(codepoint)
				return EAST_ASIAN[properties.eastAsianWidth(codepoint)] == true
			end),
			nil
		)
	end)

	suite:case("initialQuote", function(assert)
		assert.eq(
			firstMismatch(flags.INITIAL_QUOTE, function(codepoint, class)
				return class == classes.QU and properties.generalCategory(codepoint) == "Pi"
			end),
			nil
		)
	end)

	suite:case("finalQuote", function(assert)
		assert.eq(
			firstMismatch(flags.FINAL_QUOTE, function(codepoint, class)
				return class == classes.QU and properties.generalCategory(codepoint) == "Pf"
			end),
			nil
		)
	end)

	suite:case("unassignedPictographic", function(assert)
		assert.eq(
			firstMismatch(flags.UNASSIGNED_PICTOGRAPHIC, function(codepoint)
				return properties.isExtendedPictographic(codepoint) and properties.generalCategory(codepoint) == "Cn"
			end),
			nil
		)
	end)

	suite:case("complexContextMark", function(assert)
		assert.eq(
			firstMismatch(flags.MARK, function(codepoint, class)
				const category = properties.generalCategory(codepoint)
				return class == classes.SA and (category == "Mn" or category == "Mc")
			end),
			nil
		)
	end)
end)

test.suite("LineBreakDefaults", function(suite)
	-- LineBreak.txt gives unassigned code points in these blocks a class other than XX.
	suite:case("unassignedDefaults", function(assert)
		const function classOf(codepoint: number): number
			return bit32.band(valueOf(codepoint), lineBreakData.CLASS_MASK)
		end
		assert.eq(classOf(0x1FFFD), classes.ID)
		assert.eq(classOf(0x2FFFD), classes.ID)
		assert.eq(classOf(0x3FFFD), classes.ID)
		assert.eq(classOf(0x20CF), classes.PR)
		assert.eq(classOf(0xE0080), classes.XX)
	end)
end)

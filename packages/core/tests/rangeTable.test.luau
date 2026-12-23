const test = require("@std/test")

const unicodeCore = require("@unicode-core")

const rangeTable = unicodeCore.rangeTable

type Range = unicodeCore.Range

const function sample(): { Range }
	return {
		{ from = 0x61, to = 0x7A, category = 2 },
		{ from = 0x41, to = 0x5A, category = 1 },
		{ from = 0x10FFFF, to = 0x10FFFF, category = 2047 },
		{ from = 0x1F600, to = 0x1F64F, category = 3 },
	}
end

test.suite("RangeTable", function(suite)
	suite:case("packs eight bytes per range, in order", function(assert)
		const packed = rangeTable.packRanges(sample())
		assert.eq(buffer.len(packed), 4 * rangeTable.BYTES_PER_RANGE)
		assert.eq(select("#", rangeTable.readRange(packed, 1)), 3)
		const from, to, category = rangeTable.readRange(packed, 1)
		assert.eq(from, 0x41)
		assert.eq(to, 0x5A)
		assert.eq(category, 1)
	end)

	suite:case("keeps the largest code point and category", function(assert)
		const packed = rangeTable.packRanges(sample())
		const from, to, category = rangeTable.readRange(packed, 4)
		assert.eq(from, 0x10FFFF)
		assert.eq(to, 0x10FFFF)
		assert.eq(category, 2047)
	end)

	suite:case("finds the category of each code point", function(assert)
		const packed = rangeTable.packRanges(sample())
		assert.eq(rangeTable.lookupCategory(packed, 0x40), 0)
		assert.eq(rangeTable.lookupCategory(packed, 0x41), 1)
		assert.eq(rangeTable.lookupCategory(packed, 0x5A), 1)
		assert.eq(rangeTable.lookupCategory(packed, 0x5B), 0)
		assert.eq(rangeTable.lookupCategory(packed, 0x6D), 2)
		assert.eq(rangeTable.lookupCategory(packed, 0x1F600), 3)
		assert.eq(rangeTable.lookupCategory(packed, 0x1F650), 0)
		assert.eq(rangeTable.lookupCategory(packed, 0x10FFFF), 2047)
	end)

	suite:case("finds nothing in an empty table", function(assert)
		assert.eq(rangeTable.lookupCategory(rangeTable.packRanges({}), 0x41), 0)
	end)

	suite:case("builds an ASCII table that agrees with the ranges", function(assert)
		const packed = rangeTable.packRanges(sample())
		const ascii = rangeTable.buildAsciiTable(packed, 9)
		assert.eq(buffer.len(ascii), 128)
		for codepoint = 0, 127 do
			const expected = rangeTable.lookupCategory(packed, codepoint)
			assert.eq(buffer.readu8(ascii, codepoint), if expected == 0 then 9 else expected)
			assert.eq(rangeTable.lookupCategoryWithAscii(ascii, packed, codepoint), buffer.readu8(ascii, codepoint))
		end
		assert.eq(rangeTable.lookupCategoryWithAscii(ascii, packed, 0x1F600), 3)
	end)

	suite:case("does not change the ranges it packs", function(assert)
		const ranges = table.freeze(sample())
		rangeTable.packRanges(ranges)
		assert.eq(ranges[1].from, 0x61)
	end)

	suite:case("refuses what a lookup would get wrong", function(assert)
		const function packs(ranges: { Range }): boolean
			return (pcall(rangeTable.packRanges, ranges))
		end
		assert.eq(packs({ { from = 1, to = 5, category = 1 }, { from = 6, to = 9, category = 2 } }), true)
		assert.eq(packs({ { from = 1, to = 5, category = 1 }, { from = 5, to = 9, category = 2 } }), false)
		assert.eq(packs({ { from = 5, to = 1, category = 1 } }), false)
		assert.eq(packs({ { from = 1, to = 0x110000, category = 1 } }), false)
		assert.eq(packs({ { from = 1, to = 5, category = 2048 } }), false)
		const large = rangeTable.packRanges({ { from = 0x41, to = 0x41, category = 256 } })
		assert.eq((pcall(rangeTable.buildAsciiTable, large, nil)), false)
	end)

	suite:case("sorts ranges and recognises sorted ones", function(assert)
		const ranges = sample()
		assert.eq(rangeTable.rangesAreSorted(ranges), false)
		rangeTable.sortRanges(ranges)
		assert.eq(rangeTable.rangesAreSorted(ranges), true)
		assert.eq(ranges[1].from, 0x41)
		assert.eq(ranges[4].from, 0x10FFFF)
	end)
end)

--!optimize 2

--- Packed range tables: sorted, non-overlapping code point ranges, each mapped to a small category number.
--- Each range takes 8 bytes: the first code point as a u32, then the last code point in the low 21 bits and the
--- category in the high 11 bits.

const types = require("./types")

type Range = types.Range

const BYTES_PER_RANGE = 8
const MAX_CODEPOINT = 0x10FFFF
const CODEPOINT_MASK = 0x1FFFFF
const CATEGORY_SHIFT = 21
const MAX_CATEGORY = 2047
const MAX_ASCII_CATEGORY = 255

--- Sorts ranges in ascending order for deterministic packing.
const function sortRanges(ranges: { Range })
	table.sort(ranges, function(a: Range, b: Range): boolean
		if a.from == b.from then
			if a.to == b.to then
				return a.category < b.category
			end

			return a.to < b.to
		end

		return a.from < b.from
	end)
end

--- Packs ranges into an 8-byte-per-range buffer: [from u32, to|category u32]. Fails for ranges that overlap and for
--- values that do not fit, because a lookup would give wrong answers for them.
const function packRanges(ranges: { Range }): buffer
	const sorted = table.clone(ranges)
	sortRanges(sorted)

	const out = buffer.create(#sorted * BYTES_PER_RANGE)
	local previousTo = -1
	for index, range in sorted do
		if range.from <= previousTo or range.to < range.from or range.to > MAX_CODEPOINT then
			error(string.format("the range %X..%X overlaps another one or is not a range", range.from, range.to), 2)
		end
		if range.category < 0 or range.category > MAX_CATEGORY then
			error(`the category {range.category} is not from 0 to {MAX_CATEGORY}`, 2)
		end
		previousTo = range.to

		const offset = (index - 1) * BYTES_PER_RANGE
		const to = bit32.band(range.to, CODEPOINT_MASK)
		const toAndCategory = bit32.bor(to, bit32.lshift(range.category, CATEGORY_SHIFT))

		buffer.writeu32(out, offset, range.from)
		buffer.writeu32(out, offset + 4, toAndCategory)
	end

	return out
end

--- Reads a packed range tuple from the buffer at 1-based index.
const function readRange(bufferData: buffer, index: number): (number, number, number)
	const offset = (index - 1) * BYTES_PER_RANGE
	const from = buffer.readu32(bufferData, offset)
	const toAndCategory = buffer.readu32(bufferData, offset + 4)
	const to = bit32.band(toAndCategory, CODEPOINT_MASK)
	const category = bit32.rshift(toAndCategory, CATEGORY_SHIFT)

	return from, to, category
end

--- Binary-searches the packed range buffer and returns the category for a codepoint.
@native
const function lookupCategory(bufferData: buffer, codepoint: number): number
	const rangeCount = buffer.len(bufferData) // BYTES_PER_RANGE
	local low = 0
	local high = rangeCount - 1

	while low <= high do
		const mid = (low + high) // 2
		const offset = mid * BYTES_PER_RANGE
		const from = buffer.readu32(bufferData, offset)
		const toAndCategory = buffer.readu32(bufferData, offset + 4)
		const to = bit32.band(toAndCategory, CODEPOINT_MASK)

		if codepoint < from then
			high = mid - 1
		elseif codepoint > to then
			low = mid + 1
		else
			return bit32.rshift(toAndCategory, CATEGORY_SHIFT)
		end
	end

	return 0
end

--- Fast lookup using ASCII table (codepoints < 128), otherwise binary search.
@native
const function lookupCategoryWithAscii(asciiData: buffer, rangeData: buffer, codepoint: number): number
	if codepoint < 128 then
		return buffer.readu8(asciiData, codepoint)
	end

	return lookupCategory(rangeData, codepoint)
end

--- Builds a 128-byte ASCII lookup table from packed ranges. Each category takes a byte.
const function buildAsciiTable(bufferData: buffer, defaultCategory: number?): buffer
	const ascii = buffer.create(128)
	const fallback = defaultCategory or 0

	for codepoint = 0, 127 do
		local category = lookupCategory(bufferData, codepoint)
		if category == 0 then
			category = fallback
		end
		if category > MAX_ASCII_CATEGORY then
			error(string.format("the category %d of U+%04X does not fit in a byte", category, codepoint), 2)
		end
		buffer.writeu8(ascii, codepoint, category)
	end

	return ascii
end

--- Returns true when ranges are sorted by start/end for validation.
const function rangesAreSorted(ranges: { Range }): boolean
	local lastFrom = -1
	local lastTo = -1

	for _, range in ranges do
		if range.from < lastFrom then
			return false
		end

		if range.from == lastFrom and range.to < lastTo then
			return false
		end

		lastFrom = range.from
		lastTo = range.to
	end

	return true
end
return table.freeze({
	BYTES_PER_RANGE = BYTES_PER_RANGE,
	CODEPOINT_MASK = CODEPOINT_MASK,
	CATEGORY_SHIFT = CATEGORY_SHIFT,

	buildAsciiTable = buildAsciiTable,
	lookupCategory = lookupCategory,
	lookupCategoryWithAscii = lookupCategoryWithAscii,
	packRanges = packRanges,
	rangesAreSorted = rangesAreSorted,
	readRange = readRange,
	sortRanges = sortRanges,
})

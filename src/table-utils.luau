--!native
--!optimize 2

export type Range = {
	from: number,
	to: number,
	category: number,
}

local BYTES_PER_RANGE = 8
local CODEPOINT_MASK = 0x1FFFFF
local CATEGORY_SHIFT = 21

local function sortRanges(ranges: { Range })
	table.sort(ranges, function(a, b)
		if a.from == b.from then
			if a.to == b.to then
				return a.category < b.category
			end

			return a.to < b.to
		end

		return a.from < b.from
	end)
end

-- Packs ranges into a compact 8-byte layout:
-- [0..3] = from (u32), [4..7] = to | (category << 21).
local function packRanges(ranges: { Range }): buffer
	sortRanges(ranges)

	local out = buffer.create(#ranges * BYTES_PER_RANGE)
	for index, range in ranges do
		local offset = (index - 1) * BYTES_PER_RANGE
		local to = bit32.band(range.to, CODEPOINT_MASK)
		local toAndCategory = bit32.bor(to, bit32.lshift(range.category, CATEGORY_SHIFT))

		buffer.writeu32(out, offset, range.from)
		buffer.writeu32(out, offset + 4, toAndCategory)
	end

	return out
end

-- Reads a packed range tuple from the buffer at 1-based index.
local function readRange(bufferData: buffer, index: number): (number, number, number)
	local offset = (index - 1) * BYTES_PER_RANGE
	local from = buffer.readu32(bufferData, offset)
	local toAndCategory = buffer.readu32(bufferData, offset + 4)
	local to = bit32.band(toAndCategory, CODEPOINT_MASK)
	local category = bit32.rshift(toAndCategory, CATEGORY_SHIFT)

	return from, to, category
end

-- Binary searches the packed range buffer and extracts the category bits.
local function lookupCategory(bufferData: buffer, codepoint: number): number
	local rangeCount = buffer.len(bufferData) // BYTES_PER_RANGE
	local low = 0
	local high = rangeCount - 1

	while low <= high do
		local mid = (low + high) // 2
		local offset = mid * BYTES_PER_RANGE
		local from = buffer.readu32(bufferData, offset)
		local toAndCategory = buffer.readu32(bufferData, offset + 4)
		local to = bit32.band(toAndCategory, CODEPOINT_MASK)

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

-- Builds a 128-byte ASCII lookup table using the packed ranges buffer.
local function buildAsciiTable(bufferData: buffer, defaultCategory: number?): buffer
	local ascii = buffer.create(128)
	local fallback = defaultCategory or 0

	for codepoint = 0, 127 do
		local category = lookupCategory(bufferData, codepoint)
		if category == 0 then
			category = fallback
		end
		buffer.writeu8(ascii, codepoint, category)
	end

	return ascii
end

local function rangesAreSorted(ranges: { Range }): boolean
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

return {
	BYTES_PER_RANGE = BYTES_PER_RANGE,
	CODEPOINT_MASK = CODEPOINT_MASK,
	CATEGORY_SHIFT = CATEGORY_SHIFT,
	buildAsciiTable = buildAsciiTable,
	lookupCategory = lookupCategory,
	packRanges = packRanges,
	rangesAreSorted = rangesAreSorted,
	readRange = readRange,
	sortRanges = sortRanges,
}

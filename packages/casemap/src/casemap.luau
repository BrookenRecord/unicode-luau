--!optimize 2

--- The default case operations of The Unicode Standard, section 3.13: full lowercase, uppercase and titlecase
--- mappings (R1, R2, R3) and full case folding (D144), without language-specific tailoring.
---
--- Text is scanned first. Everything before the first code point that changes is copied as it is, and only the rest is
--- mapped.

const casemapData = require("./generated/casemap-data")
const segmentation = require("@unicode-segmentation")
const unicodeCore = require("@unicode-core")

-- The table format is unicode-core's. The constants are repeated as literals so that Luau folds them into the code.
const BYTES_PER_RANGE = 8
const MAX_CODEPOINT = 0x10FFFF
const CODEPOINT_MASK = 0x1FFFFF
const CATEGORY_SHIFT = 21

const rangeTable = unicodeCore.rangeTable
assert(BYTES_PER_RANGE == rangeTable.BYTES_PER_RANGE, "unicode-core packs range tables differently")
assert(CODEPOINT_MASK == rangeTable.CODEPOINT_MASK, "unicode-core packs range tables differently")
assert(CATEGORY_SHIFT == rangeTable.CATEGORY_SHIFT, "unicode-core packs range tables differently")

const RANGES = casemapData.rangeData
const ASCII = casemapData.asciiData
const EVEN_RECORDS = casemapData.evenRecords
const ODD_RECORDS = casemapData.oddRecords
const RECORD_FLAGS = casemapData.recordFlags
const MAX_BYTES = casemapData.MAX_BYTES
const CASED = casemapData.flags.CASED
const CASE_IGNORABLE = casemapData.flags.CASE_IGNORABLE

--- The one code point whose mapping depends on its context (Table 3-17), and what it lowercases to at the end of a
--- word. The generator checks that it otherwise lowercases to U+03C3 by its simple mapping.
const CAPITAL_SIGMA = 0x03A3
const FINAL_SIGMA = 0x03C2

--- A full mapping packs its start in `expansion` and its length as `start * LENGTH_SCALE + length`.
const LENGTH_SCALE = 4

--- What one of the mappings reads.
export type MappingInfo = {
	--- The simple mapping minus the code point, by record.
	read deltas: { number },
	--- The flag of the records whose full mapping is not the simple one.
	read fullFlag: number,
	--- Code point to its packed full mapping, for the code points whose record has `fullFlag`.
	read full: { [number]: number },
	--- Whether U+03A3 lowercases to U+03C2 at the end of a word.
	read finalSigma: boolean,
}

--- A copy of `rangeTable.lookupCategoryWithAscii`. Luau inlines functions only within a module.
--- `tests/lookup.test.luau` checks that the copy agrees with unicode-core for every code point.
@native
const function lookup(codepoint: number): number
	if codepoint < 128 then
		return buffer.readu8(ASCII, codepoint)
	end

	local low = 0
	local high = buffer.len(RANGES) // BYTES_PER_RANGE - 1
	while low <= high do
		const mid = (low + high) // 2
		const offset = mid * BYTES_PER_RANGE
		const toAndCategory = buffer.readu32(RANGES, offset + 4)
		if codepoint < buffer.readu32(RANGES, offset) then
			high = mid - 1
		elseif codepoint > bit32.band(toAndCategory, CODEPOINT_MASK) then
			low = mid + 1
		else
			return bit32.rshift(toAndCategory, CATEGORY_SHIFT)
		end
	end

	return 0
end

--- The case record of a code point. A value names one record for even code points and one for odd ones, so that runs
--- where upper and lower case alternate are one range.
@native
const function recordOf(codepoint: number): number
	const value = lookup(codepoint) + 1
	return if codepoint % 2 == 0 then EVEN_RECORDS[value] else ODD_RECORDS[value]
end

--- The code points of every full mapping, one after another.
const expansion: { number } = {}

const function readu24(data: buffer, offset: number): number
	return buffer.readu16(data, offset) + bit32.lshift(buffer.readu8(data, offset + 2), 16)
end

const function decodeMappings(data: buffer): { [number]: number }
	const into: { [number]: number } = {}
	local offset = 0
	while offset < buffer.len(data) do
		const codepoint = readu24(data, offset)
		const length = buffer.readu8(data, offset + 3)
		offset += 4
		into[codepoint] = (#expansion + 1) * LENGTH_SCALE + length
		for _ = 1, length do
			table.insert(expansion, readu24(data, offset))
			offset += 3
		end
	end
	return into
end

const LOWER: MappingInfo = table.freeze({
	deltas = casemapData.lowerDelta,
	fullFlag = casemapData.flags.FULL_LOWER,
	full = decodeMappings(casemapData.lowerData),
	finalSigma = true,
})
const UPPER: MappingInfo = table.freeze({
	deltas = casemapData.upperDelta,
	fullFlag = casemapData.flags.FULL_UPPER,
	full = decodeMappings(casemapData.upperData),
	finalSigma = false,
})
const TITLE: MappingInfo = table.freeze({
	deltas = casemapData.titleDelta,
	fullFlag = casemapData.flags.FULL_TITLE,
	full = decodeMappings(casemapData.titleData),
	finalSigma = false,
})
const FOLD: MappingInfo = table.freeze({
	deltas = casemapData.foldDelta,
	fullFlag = casemapData.flags.FULL_FOLD,
	full = decodeMappings(casemapData.foldData),
	finalSigma = false,
})

-- The code points being mapped, the byte where each starts, and for title case how each maps. Reused by every call,
-- so that mapping makes no garbage but the result.
const codepoints: { number } = {}
const starts: { number } = {}
--- For title case: the mapping of each code point, or false to keep it.
const modes: { MappingInfo | false } = {}
local count = 0
--- The UTF-8 of the result, grown when a longer one is needed.
local output = buffer.create(256)

--- Whether the mapping changes a code point.
@native
const function changes(info: MappingInfo, record: number): boolean
	return info.deltas[record] ~= 0 or bit32.btest(RECORD_FLAGS[record], info.fullFlag)
end

--- Whether the code point at `position` is in the Final_Sigma context of Table 3-17: after a Cased code point and
--- any number of Case_Ignorable ones, and not before any number of Case_Ignorable code points and a Cased one. The
--- context is the whole text, not one word. The `*` of the table's regular expressions is possessive: it takes every
--- Case_Ignorable code point, also those that are Cased too, such as U+0345. So Case_Ignorable is tested first.
@native
const function isFinalSigma(position: number): boolean
	local before = position - 1
	while true do
		if before < 1 then
			return false
		end
		const flags = RECORD_FLAGS[recordOf(codepoints[before])]
		if not bit32.btest(flags, CASE_IGNORABLE) then
			if not bit32.btest(flags, CASED) then
				return false
			end
			break
		end
		before -= 1
	end
	for after = position + 1, count do
		const flags = RECORD_FLAGS[recordOf(codepoints[after])]
		if not bit32.btest(flags, CASE_IGNORABLE) then
			return not bit32.btest(flags, CASED)
		end
	end
	return true
end

--- Writes a code point as UTF-8 at `offset`, and returns the offset after it.
@native
const function writeCodepoint(offset: number, codepoint: number): number
	if codepoint < 0x80 then
		buffer.writeu8(output, offset, codepoint)
		return offset + 1
	elseif codepoint < 0x800 then
		buffer.writeu8(output, offset, 0xC0 + bit32.rshift(codepoint, 6))
		buffer.writeu8(output, offset + 1, 0x80 + bit32.band(codepoint, 0x3F))
		return offset + 2
	elseif codepoint < 0x10000 then
		buffer.writeu8(output, offset, 0xE0 + bit32.rshift(codepoint, 12))
		buffer.writeu8(output, offset + 1, 0x80 + bit32.band(bit32.rshift(codepoint, 6), 0x3F))
		buffer.writeu8(output, offset + 2, 0x80 + bit32.band(codepoint, 0x3F))
		return offset + 3
	end
	buffer.writeu8(output, offset, 0xF0 + bit32.rshift(codepoint, 18))
	buffer.writeu8(output, offset + 1, 0x80 + bit32.band(bit32.rshift(codepoint, 12), 0x3F))
	buffer.writeu8(output, offset + 2, 0x80 + bit32.band(bit32.rshift(codepoint, 6), 0x3F))
	buffer.writeu8(output, offset + 3, 0x80 + bit32.band(codepoint, 0x3F))
	return offset + 4
end

--- Writes the mapping of the code point at `position`, and returns the offset after it.
@native
const function writeMapping(offset: number, position: number, info: MappingInfo): number
	const codepoint = codepoints[position]
	const record = recordOf(codepoint)
	if bit32.btest(RECORD_FLAGS[record], info.fullFlag) then
		const packed = info.full[codepoint]
		const start = packed // LENGTH_SCALE
		local at = offset
		for index = start, start + packed % LENGTH_SCALE - 1 do
			at = writeCodepoint(at, expansion[index])
		end
		return at
	end
	if codepoint == CAPITAL_SIGMA and info.finalSigma and isFinalSigma(position) then
		return writeCodepoint(offset, FINAL_SIGMA)
	end
	return writeCodepoint(offset, codepoint + info.deltas[record])
end

--- Makes room for the first `prefixLength` bytes of the text and the mappings of the code points from `first`, and
--- copies those bytes.
const function beginOutput(text: string, prefixLength: number, first: number)
	const size = prefixLength + (count - first + 1) * MAX_BYTES
	if buffer.len(output) < size then
		output = buffer.create(math.max(size, buffer.len(output) * 2))
	end
	buffer.writestring(output, 0, text, prefixLength)
end

--- Reads the code points of the text into `codepoints` and `starts`, and returns the position of the first one that
--- the mapping changes, or 0 when it changes none.
@native
const function decode(text: string, info: MappingInfo?): number
	local first = 0
	count = 0
	for index, codepoint in utf8.codes(text) do
		count += 1
		codepoints[count] = codepoint
		starts[count] = index
		if first == 0 and info and changes(info, recordOf(codepoint)) then
			first = count
		end
	end
	return first
end

--- The text with every code point mapped. Returns the text itself when nothing changes.
@native
const function map(text: string, info: MappingInfo): string
	const first = decode(text, info)
	if first == 0 then
		return text
	end
	const prefixLength = starts[first] - 1
	beginOutput(text, prefixLength, first)
	local offset = prefixLength
	for position = first, count do
		offset = writeMapping(offset, position, info)
	end
	return buffer.readstring(output, 0, offset)
end

--- toLowercase (R2). Text that is all ASCII goes to `string.lower`, which the generator checks agrees.
const function lower(text: string): string
	if not string.find(text, "[\128-\255]") then
		return string.lower(text)
	end
	return map(text, LOWER)
end

--- toUppercase (R1).
const function upper(text: string): string
	if not string.find(text, "[\128-\255]") then
		return string.upper(text)
	end
	return map(text, UPPER)
end

--- toCasefold (R4), with the full mappings: C and F of CaseFolding.txt.
const function fold(text: string): string
	if not string.find(text, "[\128-\255]") then
		return string.lower(text)
	end
	return map(text, FOLD)
end

--- toTitlecase (R3): in each word of UAX #29, the first Cased code point takes its titlecase mapping, the code points
--- after it in the word their lowercase mapping, and those before it stay as they are.
@native
const function title(text: string): string
	decode(text, nil)
	local first = 0
	local position = 1
	for _, word in segmentation.words(text) do
		const finish = word.index + #word.segment
		local mode: MappingInfo | false = false
		while position <= count and starts[position] < finish do
			const record = recordOf(codepoints[position])
			local current = mode
			if mode == false and bit32.btest(RECORD_FLAGS[record], CASED) then
				current = TITLE
				mode = LOWER
			end
			modes[position] = current
			if first == 0 and current and changes(current, record) then
				first = position
			end
			position += 1
		end
	end
	if first == 0 then
		return text
	end

	const prefixLength = starts[first] - 1
	beginOutput(text, prefixLength, first)
	local offset = prefixLength
	for at = first, count do
		const mode = modes[at]
		if mode then
			offset = writeMapping(offset, at, mode)
		else
			offset = writeCodepoint(offset, codepoints[at])
		end
	end
	return buffer.readstring(output, 0, offset)
end

--- The case record of any number. Those that are not code points have the record of a code point without case.
const function publicRecordOf(value: number): number
	return recordOf(if value < 0 then MAX_CODEPOINT else value)
end

const function simpleLower(codepoint: number): number
	return codepoint + LOWER.deltas[publicRecordOf(codepoint)]
end

const function simpleUpper(codepoint: number): number
	return codepoint + UPPER.deltas[publicRecordOf(codepoint)]
end

const function simpleTitle(codepoint: number): number
	return codepoint + TITLE.deltas[publicRecordOf(codepoint)]
end

const function simpleFold(codepoint: number): number
	return codepoint + FOLD.deltas[publicRecordOf(codepoint)]
end

const function isCased(codepoint: number): boolean
	return bit32.btest(RECORD_FLAGS[publicRecordOf(codepoint)], CASED)
end

const function isCaseIgnorable(codepoint: number): boolean
	return bit32.btest(RECORD_FLAGS[publicRecordOf(codepoint)], CASE_IGNORABLE)
end

--- Whether the full case foldings of two texts are equal.
const function equalsFolded(a: string, b: string): boolean
	if a == b then
		if utf8.len(a) == nil then
			error("invalid UTF-8 code", 3)
		end
		return true
	end
	return fold(a) == fold(b)
end

return table.freeze({
	lookup = lookup,
	lower = lower,
	upper = upper,
	title = title,
	fold = fold,
	simpleLower = simpleLower,
	simpleUpper = simpleUpper,
	simpleTitle = simpleTitle,
	simpleFold = simpleFold,
	equalsFolded = equalsFolded,
	isCased = isCased,
	isCaseIgnorable = isCaseIgnorable,
})

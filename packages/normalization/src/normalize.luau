--!optimize 2

--- The Unicode Normalization Forms of UAX #15. Normalizing decomposes each code point fully (D68), puts each run of
--- combining marks in canonical order (D109), and for NFC and NFKC composes again (D117).
---
--- Text is checked first (section 9). Everything before the last starter that passes the quick check is already
--- normalized and cannot change, so it is copied as it is, and only the rest is normalized.

const normalizationData = require("./generated/normalization-data")
const types = require("./types")
const unicodeCore = require("@unicode-core")

type QuickCheck = types.QuickCheck

-- The table format is unicode-core's. The constants are repeated as literals so that Luau folds them into the code.
const BYTES_PER_RANGE = 8
const CODEPOINT_MASK = 0x1FFFFF
const CATEGORY_SHIFT = 21

const rangeTable = unicodeCore.rangeTable
assert(BYTES_PER_RANGE == rangeTable.BYTES_PER_RANGE, "unicode-core packs range tables differently")
assert(CODEPOINT_MASK == rangeTable.CODEPOINT_MASK, "unicode-core packs range tables differently")
assert(CATEGORY_SHIFT == rangeTable.CATEGORY_SHIFT, "unicode-core packs range tables differently")

const RANGES = normalizationData.rangeData
const ASCII = normalizationData.asciiData
const CCC_MASK = normalizationData.CCC_MASK
const COMBINING_CLASSES = normalizationData.combiningClasses
const NFC_MAYBE = normalizationData.flags.NFC_MAYBE
const NFC_NO = normalizationData.flags.NFC_NO
const NFKC_NO = normalizationData.flags.NFKC_NO
const CANONICAL = normalizationData.flags.CANONICAL
const COMPATIBILITY = normalizationData.flags.COMPATIBILITY

-- Hangul syllables decompose and compose by arithmetic (The Unicode Standard, section 3.12).
const S_BASE = 0xAC00
const L_BASE = 0x1100
const V_BASE = 0x1161
const T_BASE = 0x11A7
const L_COUNT = 19
const V_COUNT = 21
const T_COUNT = 28
const N_COUNT = V_COUNT * T_COUNT
const S_COUNT = L_COUNT * N_COUNT
const S_LAST = S_BASE + S_COUNT - 1

--- One more than the largest code point: `first * PAIR + second` numbers a pair of code points exactly.
const PAIR = 0x110000

--- A decomposition packs its start in `expansion` and its length as `start * LENGTH_SCALE + length`.
const LENGTH_SCALE = 32

--- What a form checks and does.
export type FormInfo = {
	--- The bits of a value that make the quick check answer No.
	read quickNo: number,
	--- The bits that make it answer Maybe.
	read quickMaybe: number,
	--- The bits of the code points that decompose.
	read decompose: number,
	read compatibility: boolean,
	read compose: boolean,
}

-- The generator checks that NFKC_QC=No includes NFC_QC=No, that NFKC_QC=Maybe is NFC_QC=Maybe, and that NFD_QC and
-- NFKD_QC are No exactly where these decomposition bits are set.
const FORMS: { [string]: FormInfo } = {
	NFC = {
		quickNo = NFC_NO,
		quickMaybe = NFC_MAYBE,
		decompose = CANONICAL,
		compatibility = false,
		compose = true,
	},
	NFD = {
		quickNo = CANONICAL,
		quickMaybe = 0,
		decompose = CANONICAL,
		compatibility = false,
		compose = false,
	},
	NFKC = {
		quickNo = NFKC_NO,
		quickMaybe = NFC_MAYBE,
		decompose = CANONICAL + COMPATIBILITY,
		compatibility = true,
		compose = true,
	},
	NFKD = {
		quickNo = CANONICAL + COMPATIBILITY,
		quickMaybe = 0,
		decompose = CANONICAL + COMPATIBILITY,
		compatibility = true,
		compose = false,
	},
}
for _, info in FORMS do
	table.freeze(info)
end
table.freeze(FORMS)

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

--- The code points of every decomposition, one after another, and the index of the combining class of each.
const expansion: { number } = {}
const expansionClass: { number } = {}
--- Code point to its packed full canonical decomposition, and to its full compatibility decomposition where that
--- differs.
const canonicalDecomposition: { [number]: number } = {}
const compatibilityDecomposition: { [number]: number } = {}
--- `first * PAIR + second` to the primary composite of the pair.
const compositions: { [number]: number } = {}

const function readu24(data: buffer, offset: number): number
	return buffer.readu16(data, offset) + bit32.lshift(buffer.readu8(data, offset + 2), 16)
end

const function decodeDecompositions(data: buffer, into: { [number]: number })
	local offset = 0
	while offset < buffer.len(data) do
		const codepoint = readu24(data, offset)
		const length = buffer.readu8(data, offset + 3)
		offset += 4
		into[codepoint] = (#expansion + 1) * LENGTH_SCALE + length
		for _ = 1, length do
			const part = readu24(data, offset)
			table.insert(expansion, part)
			table.insert(expansionClass, bit32.band(lookup(part), CCC_MASK))
			offset += 3
		end
	end
end

decodeDecompositions(normalizationData.canonicalData, canonicalDecomposition)
decodeDecompositions(normalizationData.compatibilityData, compatibilityDecomposition)
do
	const data = normalizationData.compositionData
	for offset = 0, buffer.len(data) - 1, 9 do
		compositions[readu24(data, offset) * PAIR + readu24(data, offset + 3)] = readu24(data, offset + 6)
	end
end

-- The code points being normalized and the index of each one's combining class. Reused by every call, so that
-- normalizing makes no garbage but the result.
const codepoints: { number } = {}
const classes: { number } = {}
local count = 0
--- The code points since the last boundary, while the quick check still passes.
const pending: { number } = {}
--- The UTF-8 of the result, grown when a longer one is needed.
local output = buffer.create(256)

--- Text seldom has a mark that moves before more than a few others. After one that moves before more than this, the rest
--- of the run is appended as it comes and then sorted at once, because moving each mark takes quadratic time.
const MAX_MOVES = 32
--- Whether the last run of marks still has to be sorted.
local unsorted = false
--- The sorted run, and how many of its marks have each class or a lower one.
const sortedCodepoints: { number } = {}
const sortedClasses: { number } = {}
const classCounts: { number } = table.create(#COMBINING_CLASSES, 0)

--- Puts the marks at the end of `codepoints` in canonical order (D109) with a counting sort.
const function sortMarks()
	local first = count
	while first > 0 and classes[first] ~= 0 do
		first -= 1
	end
	first += 1
	for class = 1, #classCounts do
		classCounts[class] = 0
	end
	for position = first, count do
		classCounts[classes[position]] += 1
	end
	for class = 2, #classCounts do
		classCounts[class] += classCounts[class - 1]
	end
	-- From the end, so that marks of one class keep their order.
	for position = count, first, -1 do
		const class = classes[position]
		const target = first + classCounts[class] - 1
		classCounts[class] -= 1
		sortedCodepoints[target - first + 1] = codepoints[position]
		sortedClasses[target - first + 1] = class
	end
	table.move(sortedCodepoints, 1, count - first + 1, first, codepoints)
	table.move(sortedClasses, 1, count - first + 1, first, classes)
	unsorted = false
end

--- Appends a code point, moving it before the combining marks of a higher class (canonical ordering, D109). The sort
--- is stable, so that marks of one class keep their order.
@native
const function push(codepoint: number, class: number)
	if class == 0 then
		if unsorted then
			sortMarks()
		end
		count += 1
		codepoints[count] = codepoint
		classes[count] = 0
		return
	end
	count += 1
	local position = count
	if position > 1 and classes[position - 1] > class and not unsorted then
		repeat
			codepoints[position] = codepoints[position - 1]
			classes[position] = classes[position - 1]
			position -= 1
		until position == 1 or classes[position - 1] <= class
		if count - position > MAX_MOVES then
			unsorted = true
		end
	end
	codepoints[position] = codepoint
	classes[position] = class
end

--- Appends the full decomposition of a code point: canonical, or compatibility when `compatibility` is true.
@native
const function decompose(codepoint: number, decomposeBits: number, compatibility: boolean)
	const value = lookup(codepoint)
	if not bit32.btest(value, decomposeBits) then
		push(codepoint, bit32.band(value, CCC_MASK))
		return
	end
	if codepoint >= S_BASE and codepoint <= S_LAST then
		const index = codepoint - S_BASE
		push(L_BASE + index // N_COUNT, 0)
		push(V_BASE + (index % N_COUNT) // T_COUNT, 0)
		const trailing = index % T_COUNT
		if trailing ~= 0 then
			push(T_BASE + trailing, 0)
		end
		return
	end
	const packed = if compatibility and bit32.btest(value, COMPATIBILITY)
		then compatibilityDecomposition[codepoint]
		else canonicalDecomposition[codepoint]
	const start = packed // LENGTH_SCALE
	for position = start, start + packed % LENGTH_SCALE - 1 do
		push(expansion[position], expansionClass[position])
	end
end

--- The primary composite of two code points, or nil.
@native
const function composePair(first: number, second: number): number?
	if first >= L_BASE and first < L_BASE + L_COUNT and second >= V_BASE and second < V_BASE + V_COUNT then
		return S_BASE + ((first - L_BASE) * V_COUNT + second - V_BASE) * T_COUNT
	end
	if
		first >= S_BASE
		and first <= S_LAST
		and (first - S_BASE) % T_COUNT == 0
		and second > T_BASE
		and second < T_BASE + T_COUNT
	then
		return first + second - T_BASE
	end
	return compositions[first * PAIR + second]
end

--- The canonical composition algorithm (D117), in place. A mark composes with the last starter unless a code point
--- between them blocks it (D115): one of class 0, or of a class at least its own. The code points between are in
--- canonical order, so the last of them has the highest class.
@native
const function compose()
	local write = 0
	--- The position of the last starter, or 0 before the first.
	local starter = 0
	local starterCodepoint = 0
	local lastClass = 0
	for read = 1, count do
		const codepoint = codepoints[read]
		const class = classes[read]
		if starter ~= 0 and (write == starter or lastClass < class) then
			const composite = composePair(starterCodepoint, codepoint)
			if composite then
				starterCodepoint = composite
				codepoints[starter] = composite
				continue
			end
		end
		write += 1
		codepoints[write] = codepoint
		if class == 0 then
			starter = write
			starterCodepoint = codepoint
		end
		lastClass = class
	end
	count = write
end

--- The first `prefixLength` bytes of the text, then the code points as UTF-8.
@native
const function encode(text: string, prefixLength: number): string
	const size = prefixLength + count * 4
	if buffer.len(output) < size then
		output = buffer.create(math.max(size, buffer.len(output) * 2))
	end
	buffer.writestring(output, 0, text, prefixLength)
	local offset = prefixLength
	for position = 1, count do
		const codepoint = codepoints[position]
		if codepoint < 0x80 then
			buffer.writeu8(output, offset, codepoint)
			offset += 1
		elseif codepoint < 0x800 then
			buffer.writeu8(output, offset, 0xC0 + bit32.rshift(codepoint, 6))
			buffer.writeu8(output, offset + 1, 0x80 + bit32.band(codepoint, 0x3F))
			offset += 2
		elseif codepoint < 0x10000 then
			buffer.writeu8(output, offset, 0xE0 + bit32.rshift(codepoint, 12))
			buffer.writeu8(output, offset + 1, 0x80 + bit32.band(bit32.rshift(codepoint, 6), 0x3F))
			buffer.writeu8(output, offset + 2, 0x80 + bit32.band(codepoint, 0x3F))
			offset += 3
		else
			buffer.writeu8(output, offset, 0xF0 + bit32.rshift(codepoint, 18))
			buffer.writeu8(output, offset + 1, 0x80 + bit32.band(bit32.rshift(codepoint, 12), 0x3F))
			buffer.writeu8(output, offset + 2, 0x80 + bit32.band(bit32.rshift(codepoint, 6), 0x3F))
			buffer.writeu8(output, offset + 3, 0x80 + bit32.band(codepoint, 0x3F))
			offset += 4
		end
	end
	return buffer.readstring(output, 0, offset)
end

--- The text in the form. Returns the text itself when it is already normalized.
@native
const function normalize(text: string, form: FormInfo): string
	-- Every ASCII code point is a starter that is normalized in every form.
	if not string.find(text, "[\128-\255]") then
		return text
	end

	const stopBits = form.quickNo + form.quickMaybe
	const decomposeBits = form.decompose
	const compatibility = form.compatibility
	-- The byte where the code points in `pending` start: a starter that passes the quick check, or the start of the
	-- text. Nothing before it can change.
	local boundary = 1
	local pendingCount = 0
	local lastClass = 0
	local normalizing = false
	count = 0
	unsorted = false
	for index, codepoint in utf8.codes(text) do
		if normalizing then
			decompose(codepoint, decomposeBits, compatibility)
			continue
		end
		const value = lookup(codepoint)
		const class = bit32.band(value, CCC_MASK)
		if bit32.btest(value, stopBits) or (class ~= 0 and lastClass > class) then
			normalizing = true
			for position = 1, pendingCount do
				decompose(pending[position], decomposeBits, compatibility)
			end
			decompose(codepoint, decomposeBits, compatibility)
			continue
		end
		if class == 0 then
			boundary = index
			pendingCount = 0
		end
		pendingCount += 1
		pending[pendingCount] = codepoint
		lastClass = class
	end
	if not normalizing then
		return text
	end

	if unsorted then
		sortMarks()
	end
	if form.compose then
		compose()
	end
	return encode(text, boundary - 1)
end

--- The quick check of UAX #15, section 9.1.
@native
const function quickCheck(text: string, form: FormInfo): QuickCheck
	if not string.find(text, "[\128-\255]") then
		return "yes"
	end
	const quickNo = form.quickNo
	const quickMaybe = form.quickMaybe
	local result: QuickCheck = "yes"
	local lastClass = 0
	for _, codepoint in utf8.codes(text) do
		const value = lookup(codepoint)
		const class = bit32.band(value, CCC_MASK)
		if (class ~= 0 and lastClass > class) or bit32.btest(value, quickNo) then
			-- The answer is known, but invalid text is an error wherever it is.
			if utf8.len(text) == nil then
				error("invalid UTF-8 code", 3)
			end
			return "no"
		end
		if bit32.btest(value, quickMaybe) then
			result = "maybe"
		end
		lastClass = class
	end
	return result
end

const function canonicalCombiningClass(codepoint: number): number
	if codepoint < 0 then
		return 0
	end
	return COMBINING_CLASSES[bit32.band(lookup(codepoint), CCC_MASK) + 1]
end

return table.freeze({
	FORMS = FORMS,
	lookup = lookup,
	normalize = normalize,
	quickCheck = quickCheck,
	canonicalCombiningClass = canonicalCombiningClass,
})

--- Writes the data of the normalization package: `packages/normalization/src/generated/normalization-data.luau`.
---
--- The data module holds one packed range table. Each code point's value is the index of its Canonical_Combining_Class
--- in the low bits, and above them its quick check values and whether it decomposes. Beside the table are the full
--- decompositions and the primary composites, as packed buffers that the package decodes once.

const fs = require("@std/fs")
const parseUcd = require("./parse-ucd")
const ucdValues = require("./ucd-values")

const base64 = require("@unicode-core").base64

export type Reader = (relativePath: string) -> string

--- The index of the combining class takes the low 6 bits.
const CCC_BITS = 6
const CCC_MASK = bit32.lshift(1, CCC_BITS) - 1

--- The flags, in the order of their bits above the combining class.
const FLAGS = {
	{ name = "NFC_MAYBE", doc = "NFC_QC and NFKC_QC are Maybe: the code point may combine with the one before it." },
	{ name = "NFC_NO", doc = "NFC_QC is No." },
	{ name = "NFKC_NO", doc = "NFKC_QC is No." },
	{ name = "CANONICAL", doc = "The code point has a canonical decomposition, so NFD_QC is No." },
	{
		name = "COMPATIBILITY",
		doc = "Its full compatibility decomposition differs from its full canonical one. NFKD_QC is No when this or CANONICAL is set.",
	},
}

const NFC_MAYBE = bit32.lshift(1, CCC_BITS)
const NFC_NO = bit32.lshift(1, CCC_BITS + 1)
const NFKC_NO = bit32.lshift(1, CCC_BITS + 2)
const CANONICAL = bit32.lshift(1, CCC_BITS + 3)
const COMPATIBILITY = bit32.lshift(1, CCC_BITS + 4)

--- Hangul syllables decompose by arithmetic (The Unicode Standard, section 3.12), not by UnicodeData.txt.
const S_BASE = 0xAC00
const L_BASE = 0x1100
const V_BASE = 0x1161
const T_BASE = 0x11A7
const T_COUNT = 28
const N_COUNT = 21 * T_COUNT
const S_COUNT = 19 * N_COUNT

--- Decompositions are at most this long, so that the package can pack a start and a length into one number.
const MAX_DECOMPOSITION = 31

type Decomposition = { compatibility: boolean, mapping: { number } }

type UnicodeData = {
	--- Canonical_Combining_Class, for the code points where it is not 0.
	combiningClass: { [number]: number },
	--- Decomposition_Mapping, for the code points that have one. Hangul syllables are not listed.
	decompositions: { [number]: Decomposition },
}

const function hex(codepoint: number): string
	return string.format("U+%04X", codepoint)
end

const function parseCodepoint(field: string, line: number): number
	if const codepoint = tonumber(field, 16) then
		return codepoint
	end
	error(`UnicodeData.txt line {line}: "{field}" is not a code point`, 0)
end

--- Reads the fields of UnicodeData.txt that normalization needs. Ranges, given as `<..., First>` and `<..., Last>`
--- lines, must have combining class 0 and no decomposition, so that the package need not know them.
const function parseUnicodeData(data: string): UnicodeData
	const combiningClass: { [number]: number } = {}
	const decompositions: { [number]: Decomposition } = {}
	local line = 0
	for text in string.gmatch(data, "[^\n]+") do
		line += 1
		const fields = string.split(text, ";")
		const codepoint = parseCodepoint(fields[1], line)
		const class = tonumber(fields[4]) or error(`UnicodeData.txt line {line}: no combining class`, 0)
		const decomposition = fields[6]
		if string.find(fields[2], ", First>$") or string.find(fields[2], ", Last>$") then
			if class ~= 0 or decomposition ~= "" then
				error(`{hex(codepoint)} starts or ends a range, but has a combining class or a decomposition`, 0)
			end
			continue
		end
		if class ~= 0 then
			combiningClass[codepoint] = class
		end
		if decomposition ~= "" then
			const mapping: { number } = {}
			local compatibility = false
			for _, word in string.split(decomposition, " ") do
				if string.sub(word, 1, 1) == "<" then
					compatibility = true
				else
					table.insert(mapping, parseCodepoint(word, line))
				end
			end
			decompositions[codepoint] = { compatibility = compatibility, mapping = mapping }
		end
	end
	return { combiningClass = combiningClass, decompositions = decompositions }
end

const function isHangulSyllable(codepoint: number): boolean
	return codepoint >= S_BASE and codepoint < S_BASE + S_COUNT
end

--- Appends the full decomposition of a code point to `output`: its mapping, decomposed again until nothing changes.
const function decompose(data: UnicodeData, codepoint: number, compatibility: boolean, output: { number })
	if isHangulSyllable(codepoint) then
		const index = codepoint - S_BASE
		table.insert(output, L_BASE + index // N_COUNT)
		table.insert(output, V_BASE + (index % N_COUNT) // T_COUNT)
		if index % T_COUNT ~= 0 then
			table.insert(output, T_BASE + index % T_COUNT)
		end
		return
	end
	const decomposition = data.decompositions[codepoint]
	if decomposition == nil or (decomposition.compatibility and not compatibility) then
		table.insert(output, codepoint)
		return
	end
	for _, part in decomposition.mapping do
		decompose(data, part, compatibility, output)
	end
end

const function fullDecomposition(data: UnicodeData, codepoint: number, compatibility: boolean): { number }
	const output: { number } = {}
	decompose(data, codepoint, compatibility, output)
	return output
end

const function sameSequence(a: { number }, b: { number }): boolean
	if #a ~= #b then
		return false
	end
	for index, value in a do
		if b[index] ~= value then
			return false
		end
	end
	return true
end

--- The code points that DerivedNormalizationProps.txt lists for a property, or for one value of it.
const function codepointsOf(file: parseUcd.File, property: string, value: string?): { [number]: boolean }
	const result: { [number]: boolean } = {}
	for _, entry in file.entries do
		if entry.fields[1] == property and (value == nil or entry.fields[2] == value) then
			for codepoint = entry.from, entry.to do
				result[codepoint] = true
			end
		end
	end
	return result
end

--- Fails unless the code points whose value has any of `bits` are exactly `expected`.
const function expectFlag(values: ucdValues.Values, bits: number, expected: { [number]: boolean }, what: string)
	for codepoint = 0, ucdValues.MAX_CODEPOINT do
		const flagged = bit32.btest(values[codepoint + 1], bits)
		if flagged ~= (expected[codepoint] == true) then
			error(`{hex(codepoint)}: {what} does not match DerivedNormalizationProps.txt`, 0)
		end
	end
end

--- Writes a code point in 3 bytes, little-endian.
const function writeu24(data: buffer, offset: number, value: number)
	buffer.writeu16(data, offset, bit32.band(value, 0xFFFF))
	buffer.writeu8(data, offset + 2, bit32.rshift(value, 16))
end

--- Packs decompositions as records of a 3-byte code point, a 1-byte length, and the 3-byte code points of the
--- decomposition, sorted by code point.
const function packDecompositions(entries: { { codepoint: number, mapping: { number } } }): buffer
	table.sort(entries, function(a: { codepoint: number }, b: { codepoint: number }): boolean
		return a.codepoint < b.codepoint
	end)
	local size = 0
	for _, entry in entries do
		size += 4 + 3 * #entry.mapping
	end
	const data = buffer.create(size)
	local offset = 0
	for _, entry in entries do
		writeu24(data, offset, entry.codepoint)
		buffer.writeu8(data, offset + 3, #entry.mapping)
		offset += 4
		for _, part in entry.mapping do
			writeu24(data, offset, part)
			offset += 3
		end
	end
	return data
end

--- Packs the primary composites as records of three 3-byte code points: the first, the second and the composite.
const function packCompositions(entries: { { first: number, second: number, composite: number } }): buffer
	table.sort(entries, function(a: { composite: number }, b: { composite: number }): boolean
		return a.composite < b.composite
	end)
	const data = buffer.create(#entries * 9)
	for index, entry in entries do
		const offset = (index - 1) * 9
		writeu24(data, offset, entry.first)
		writeu24(data, offset + 3, entry.second)
		writeu24(data, offset + 6, entry.composite)
	end
	return data
end

const function encode(data: buffer): string
	return buffer.tostring(base64.encode(data))
end

--- Writes the data module into `generatedDirectory`, and returns its path.
const function generate(read: Reader, generatedDirectory: string): { string }
	const data = parseUnicodeData(read("UnicodeData.txt"))
	const props = parseUcd.parse(read("DerivedNormalizationProps.txt"))

	-- The combining classes that occur, in ascending order, so that comparing indices compares classes.
	const seen: { [number]: boolean } = { [0] = true }
	for _, class in data.combiningClass do
		seen[class] = true
	end
	const classes: { number } = {}
	for class in seen do
		table.insert(classes, class)
	end
	table.sort(classes)
	if #classes > CCC_MASK + 1 then
		error(`{#classes} combining classes occur, more than {CCC_BITS} bits can number`, 0)
	end
	const classIndex: { [number]: number } = {}
	for position, class in classes do
		classIndex[class] = position - 1
	end

	const values = ucdValues.newValues()
	for codepoint, class in data.combiningClass do
		values[codepoint + 1] = classIndex[class]
	end

	const function flag(codepoints: { [number]: boolean }, bit: number)
		for codepoint in codepoints do
			values[codepoint + 1] = bit32.bor(values[codepoint + 1], bit)
		end
	end
	const nfcMaybe = codepointsOf(props, "NFC_QC", "M")
	flag(nfcMaybe, NFC_MAYBE)
	flag(codepointsOf(props, "NFC_QC", "N"), NFC_NO)
	flag(codepointsOf(props, "NFKC_QC", "N"), NFKC_NO)

	const canonicalEntries: { { codepoint: number, mapping: { number } } } = {}
	const compatibilityEntries: { { codepoint: number, mapping: { number } } } = {}
	for codepoint, decomposition in data.decompositions do
		const canonical = fullDecomposition(data, codepoint, false)
		const compatibility = fullDecomposition(data, codepoint, true)
		if #compatibility > MAX_DECOMPOSITION then
			error(`{hex(codepoint)} decomposes into {#compatibility} code points, more than {MAX_DECOMPOSITION}`, 0)
		end
		if not decomposition.compatibility then
			values[codepoint + 1] = bit32.bor(values[codepoint + 1], CANONICAL)
			table.insert(canonicalEntries, { codepoint = codepoint, mapping = canonical })
		end
		if not sameSequence(canonical, compatibility) then
			values[codepoint + 1] = bit32.bor(values[codepoint + 1], COMPATIBILITY)
			table.insert(compatibilityEntries, { codepoint = codepoint, mapping = compatibility })
		end
	end
	for codepoint = S_BASE, S_BASE + S_COUNT - 1 do
		values[codepoint + 1] = bit32.bor(values[codepoint + 1], CANONICAL)
	end

	-- The package reads NFD_QC, NFKD_QC and NFKC_QC=Maybe from these bits, so check that they agree with the file.
	expectFlag(values, CANONICAL, codepointsOf(props, "NFD_QC", "N"), "NFD_QC")
	expectFlag(values, CANONICAL + COMPATIBILITY, codepointsOf(props, "NFKD_QC", "N"), "NFKD_QC")
	expectFlag(values, NFC_MAYBE, codepointsOf(props, "NFKC_QC", "M"), "NFKC_QC=Maybe")
	for codepoint = 0, ucdValues.MAX_CODEPOINT do
		const value = values[codepoint + 1]
		if bit32.btest(value, NFC_NO) and not bit32.btest(value, NFKC_NO) then
			error(`{hex(codepoint)} has NFC_QC=No but not NFKC_QC=No`, 0)
		end
	end

	-- Every ASCII code point is a starter that is normalized in every form, which the package's fast path relies on.
	for codepoint = 0, 127 do
		if values[codepoint + 1] ~= 0 then
			error(`{hex(codepoint)} is not normalized in every form`, 0)
		end
	end

	-- The primary composites: canonical decompositions into two code points, less Full_Composition_Exclusion.
	const excluded = codepointsOf(props, "Full_Composition_Exclusion")
	const compositions: { { first: number, second: number, composite: number } } = {}
	for codepoint, decomposition in data.decompositions do
		if not decomposition.compatibility and not excluded[codepoint] then
			if #decomposition.mapping ~= 2 then
				error(`{hex(codepoint)} composes, but its decomposition is not two code points`, 0)
			end
			table.insert(compositions, {
				first = decomposition.mapping[1],
				second = decomposition.mapping[2],
				composite = codepoint,
			})
		end
	end

	const body = {
		"--- Canonical_Combining_Class, by the index that the low bits of a value hold, plus 1. Indices are in the order",
		"--- of the classes, so that comparing two indices compares their classes.",
		"const combiningClasses: { number } = table.freeze({",
	}
	for _, class in classes do
		table.insert(body, `\t{class},`)
	end
	table.insert(body, "})")
	table.insert(body, "")
	table.insert(body, "--- The bits of a value that hold the index of its combining class.")
	table.insert(body, `const CCC_MASK = {CCC_MASK}`)
	table.insert(body, "")
	table.insert(body, "--- The bits above the combining class.")
	table.insert(body, "const flags = table.freeze({")
	for position, entry in FLAGS do
		table.insert(body, `\t--- {entry.doc}`)
		table.insert(body, `\t{entry.name} = {bit32.lshift(1, CCC_BITS + position - 1)},`)
	end
	table.insert(body, "})")
	table.insert(body, "")
	table.insert(
		body,
		"--- Full canonical decompositions, except of Hangul syllables. Each record is a 3-byte code point, a"
	)
	table.insert(body, "--- 1-byte length and the 3-byte code points it decomposes into. All little-endian.")
	table.insert(
		body,
		`const canonicalData = base64.decode(buffer.fromstring("{encode(packDecompositions(canonicalEntries))}"))`
	)
	table.insert(body, "")
	table.insert(body, "--- Full compatibility decompositions that differ from the canonical ones, in the same format.")
	table.insert(
		body,
		`const compatibilityData = base64.decode(buffer.fromstring("{encode(packDecompositions(compatibilityEntries))}"))`
	)
	table.insert(body, "")
	table.insert(
		body,
		"--- The primary composites, except of Hangul syllables. Each record is three 3-byte code points: the"
	)
	table.insert(body, "--- first, the second and the composite.")
	table.insert(
		body,
		`const compositionData = base64.decode(buffer.fromstring("{encode(packCompositions(compositions))}"))`
	)

	const dataPath = `{generatedDirectory}/normalization-data.luau`
	fs.writeStringToFile(
		dataPath,
		ucdValues.renderModule(
			ucdValues.toRanges(values),
			false,
			body,
			{ "combiningClasses", "CCC_MASK", "flags", "canonicalData", "compatibilityData", "compositionData" }
		)
	)

	return { dataPath }
end

return table.freeze({ generate = generate })

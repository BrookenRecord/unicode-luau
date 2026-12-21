--- Writes the data of the case mapping package: `packages/casemap/src/generated/casemap-data.luau`.
---
--- Each code point's value in the packed range table names two case records: one for even code points and one for odd
--- ones. A record holds the differences of the simple lowercase, uppercase, titlecase and case folding mappings from
--- the code point, and flags. Most values name the same record twice. Runs where upper and lower case alternate, such as
--- U+0100..U+012F, share one value that names a different record for each parity, so that such a run is one range.
---
--- Beside the table are the full mappings that differ from the simple ones, as packed buffers that the package decodes
--- once: the unconditional ones of SpecialCasing.txt and the F entries of CaseFolding.txt.

const fs = require("@std/fs")
const parseUcd = require("./parse-ucd")
const ucdValues = require("./ucd-values")

export type Reader = (relativePath: string) -> string

--- The flags of a record, in the order of their bits.
const FLAGS = {
	{ name = "CASED", doc = "The code point is Cased." },
	{ name = "CASE_IGNORABLE", doc = "The code point is Case_Ignorable." },
	{ name = "FULL_LOWER", doc = "Its full lowercase mapping is not its simple one: look it up in `lowerData`." },
	{ name = "FULL_UPPER", doc = "Its full uppercase mapping is not its simple one: look it up in `upperData`." },
	{ name = "FULL_TITLE", doc = "Its full titlecase mapping is not its simple one: look it up in `titleData`." },
	{ name = "FULL_FOLD", doc = "Its full case folding is not its simple one: look it up in `foldData`." },
}

const CASED = 1
const CASE_IGNORABLE = 2
const FULL_LOWER = 4
const FULL_UPPER = 8
const FULL_TITLE = 16
const FULL_FOLD = 32

--- The one code point whose lowercase mapping depends on its context, and what it maps to there.
const CAPITAL_SIGMA = 0x03A3
const SMALL_SIGMA = 0x03C3
const FINAL_SIGMA = 0x03C2

--- Full mappings are at most this long.
const MAX_MAPPING = 3

--- The range table leaves 11 bits for a value, and its ASCII table 8.
const MAX_VALUES = 2048
const MAX_ASCII_VALUE = 255

--- Alternating runs shorter than this stay plain ranges.
const MIN_PAIRED_RUN = 3

type Simple = { lower: number, upper: number, title: number }

type Entry = { codepoint: number, mapping: { number } }

type Record = { lower: number, upper: number, title: number, fold: number, flags: number }

const function hex(codepoint: number): string
	return string.format("U+%04X", codepoint)
end

const function parseCodepoints(field: string, where: string): { number }
	const result: { number } = {}
	for word in string.gmatch(field, "%S+") do
		table.insert(result, tonumber(word, 16) or error(`{where}: "{word}" is not a code point`, 0))
	end
	return result
end

--- The simple case mappings of UnicodeData.txt, for the code points that have any. A missing titlecase mapping is the
--- uppercase mapping (UAX #44, section 5.6).
const function parseUnicodeData(data: string): { [number]: Simple }
	const result: { [number]: Simple } = {}
	local line = 0
	for text in string.gmatch(data, "[^\n]+") do
		line += 1
		const fields = string.split(text, ";")
		const codepoint = tonumber(fields[1], 16) or error(`UnicodeData.txt line {line}: no code point`, 0)
		const upper, lower, title = fields[13], fields[14], fields[15]
		if upper == "" and lower == "" and title == "" then
			continue
		end
		if string.find(fields[2], ", First>$") or string.find(fields[2], ", Last>$") then
			error(`{hex(codepoint)} starts or ends a range, but has a case mapping`, 0)
		end
		const where = `UnicodeData.txt line {line}`
		const upperCodepoint = if upper == "" then codepoint else parseCodepoints(upper, where)[1]
		result[codepoint] = {
			lower = if lower == "" then codepoint else parseCodepoints(lower, where)[1],
			upper = upperCodepoint,
			title = if title == "" then upperCodepoint else parseCodepoints(title, where)[1],
		}
	end
	return result
end

type Special = { lower: { number }, title: { number }, upper: { number } }

--- The unconditional entries of SpecialCasing.txt. Entries tagged with a language are tailorings, which this package
--- leaves out; the only other condition must be Final_Sigma on U+03A3, which the package applies in code.
const function parseSpecialCasing(file: parseUcd.File): { [number]: Special }
	const result: { [number]: Special } = {}
	for _, entry in file.entries do
		const codepoint = entry.from
		const where = `SpecialCasing.txt, {hex(codepoint)}`
		if entry.from ~= entry.to then
			error(`{where}: a range`, 0)
		end
		const condition = entry.fields[4] or ""
		if condition ~= "" then
			const first = string.match(condition, "^(%S+)")
			if first and string.match(first, "^%l%l%l?$") then
				continue
			end
			if condition ~= "Final_Sigma" or codepoint ~= CAPITAL_SIGMA then
				error(`{where}: condition "{condition}" is not one the package applies`, 0)
			end
			const lower = parseCodepoints(entry.fields[1], where)
			if #lower ~= 1 or lower[1] ~= FINAL_SIGMA then
				error(`{where}: Final_Sigma no longer maps to {hex(FINAL_SIGMA)}`, 0)
			end
			continue
		end
		if result[codepoint] then
			error(`{where}: listed twice without a condition`, 0)
		end
		result[codepoint] = {
			lower = parseCodepoints(entry.fields[1], where),
			title = parseCodepoints(entry.fields[2], where),
			upper = parseCodepoints(entry.fields[3], where),
		}
	end
	return result
end

type Folding = { simple: { [number]: number }, full: { [number]: { number } } }

--- The C, S and F entries of CaseFolding.txt. The T entries are Turkic tailorings, which this package leaves out.
const function parseCaseFolding(file: parseUcd.File): Folding
	const simple: { [number]: number } = {}
	const full: { [number]: { number } } = {}
	for _, entry in file.entries do
		const codepoint = entry.from
		const where = `CaseFolding.txt, {hex(codepoint)}`
		const status = entry.fields[1]
		const mapping = parseCodepoints(entry.fields[2], where)
		if status == "C" then
			simple[codepoint] = mapping[1]
			full[codepoint] = mapping
		elseif status == "S" then
			simple[codepoint] = mapping[1]
		elseif status == "F" then
			full[codepoint] = mapping
		elseif status ~= "T" then
			error(`{where}: unknown status "{status}"`, 0)
		end
	end
	return { simple = simple, full = full }
end

const function codepointsOf(file: parseUcd.File, property: string): { [number]: boolean }
	const result: { [number]: boolean } = {}
	for _, entry in file.entries do
		if entry.fields[1] == property then
			for codepoint = entry.from, entry.to do
				result[codepoint] = true
			end
		end
	end
	return result
end

const function isOnly(mapping: { number }, codepoint: number): boolean
	return #mapping == 1 and mapping[1] == codepoint
end

const function utf8Length(codepoint: number): number
	return if codepoint < 0x80 then 1 elseif codepoint < 0x800 then 2 elseif codepoint < 0x10000 then 3 else 4
end

const function recordKey(record: Record): string
	return `{record.lower},{record.upper},{record.title},{record.fold},{record.flags}`
end

--- Writes the data module into `generatedDirectory`, and returns its path.
const function generate(read: Reader, generatedDirectory: string): { string }
	const simple = parseUnicodeData(read("UnicodeData.txt"))
	const special = parseSpecialCasing(parseUcd.parse(read("SpecialCasing.txt")))
	const folding = parseCaseFolding(parseUcd.parse(read("CaseFolding.txt")))
	const core = parseUcd.parse(read("DerivedCoreProperties.txt"))
	const cased = codepointsOf(core, "Cased")
	const ignorable = codepointsOf(core, "Case_Ignorable")

	-- Records, numbered from 1. Record 1 is the default: no mapping and no flags.
	const records: { Record } = {}
	const recordIndex: { [string]: number } = {}
	const function internRecord(record: Record): number
		const key = recordKey(record)
		if const index = recordIndex[key] then
			return index
		end
		table.insert(records, record)
		recordIndex[key] = #records
		return #records
	end
	internRecord({ lower = 0, upper = 0, title = 0, fold = 0, flags = 0 })

	const lowerEntries: { Entry } = {}
	const upperEntries: { Entry } = {}
	const titleEntries: { Entry } = {}
	const foldEntries: { Entry } = {}
	local maxBytes = 4

	-- The record of each code point, at index `codepoint + 1`.
	const recordOf = ucdValues.newValues()
	for codepoint = 0, ucdValues.MAX_CODEPOINT do
		const mappings = simple[codepoint]
		const lower = if mappings then mappings.lower else codepoint
		const upper = if mappings then mappings.upper else codepoint
		const title = if mappings then mappings.title else codepoint
		const fold = folding.simple[codepoint] or codepoint
		local flags = 0
		if cased[codepoint] then
			flags += CASED
		end
		if ignorable[codepoint] then
			flags += CASE_IGNORABLE
		end

		const function full(mapping: { number }?, simpleMapping: number, bit: number, into: { Entry })
			if mapping == nil or isOnly(mapping, simpleMapping) then
				return
			end
			if #mapping > MAX_MAPPING then
				error(`{hex(codepoint)} maps to {#mapping} code points, more than {MAX_MAPPING}`, 0)
			end
			local bytes = 0
			for _, part in mapping do
				bytes += utf8Length(part)
			end
			maxBytes = math.max(maxBytes, bytes)
			flags += bit
			table.insert(into, { codepoint = codepoint, mapping = mapping })
		end
		const specialMappings = special[codepoint]
		full(if specialMappings then specialMappings.lower else nil, lower, FULL_LOWER, lowerEntries)
		full(if specialMappings then specialMappings.upper else nil, upper, FULL_UPPER, upperEntries)
		full(if specialMappings then specialMappings.title else nil, title, FULL_TITLE, titleEntries)
		full(folding.full[codepoint], fold, FULL_FOLD, foldEntries)

		recordOf[codepoint + 1] = internRecord({
			lower = lower - codepoint,
			upper = upper - codepoint,
			title = title - codepoint,
			fold = fold - codepoint,
			flags = flags,
		})
	end

	-- Values, numbered from 0, each naming a record for even code points and one for odd ones. Value 0 is the default
	-- of the range table, so it names the default record twice.
	const evenRecords: { number } = {}
	const oddRecords: { number } = {}
	const valueIndex: { [string]: number } = {}
	const function internValue(even: number, odd: number): number
		const key = `{even},{odd}`
		if const index = valueIndex[key] then
			return index
		end
		table.insert(evenRecords, even)
		table.insert(oddRecords, odd)
		valueIndex[key] = #evenRecords - 1
		return #evenRecords - 1
	end
	internValue(1, 1)

	const values = ucdValues.newValues()
	local codepoint = 0
	while codepoint <= ucdValues.MAX_CODEPOINT do
		const record = recordOf[codepoint + 1]
		if codepoint < ucdValues.MAX_CODEPOINT and recordOf[codepoint + 2] ~= record then
			-- The run from `codepoint` where every record is the one two before it.
			local finish = codepoint + 1
			while finish < ucdValues.MAX_CODEPOINT and recordOf[finish + 2] == recordOf[finish] do
				finish += 1
			end
			if finish - codepoint + 1 >= MIN_PAIRED_RUN then
				const first = recordOf[codepoint + 1]
				const second = recordOf[codepoint + 2]
				const value = if codepoint % 2 == 0 then internValue(first, second) else internValue(second, first)
				ucdValues.fill(values, codepoint, finish, value)
				codepoint = finish + 1
				continue
			end
		end
		values[codepoint + 1] = internValue(record, record)
		codepoint += 1
	end

	if #evenRecords > MAX_VALUES then
		error(`{#evenRecords} values occur, more than the range table can number`, 0)
	end

	-- Every ASCII code point maps within ASCII as `string.lower` and `string.upper` do, which the fast path relies on.
	for ascii = 0, 127 do
		if values[ascii + 1] > MAX_ASCII_VALUE then
			error(`{hex(ascii)} has value {values[ascii + 1]}, too large for the ASCII table`, 0)
		end
		const record = records[recordOf[ascii + 1]]
		const isUpper = ascii >= 0x41 and ascii <= 0x5A
		const isLower = ascii >= 0x61 and ascii <= 0x7A
		const expectedLower = if isUpper then 32 else 0
		const expectedUpper = if isLower then -32 else 0
		if
			record.lower ~= expectedLower
			or record.upper ~= expectedUpper
			or record.title ~= expectedUpper
			or record.fold ~= expectedLower
			or bit32.btest(record.flags, FULL_LOWER + FULL_UPPER + FULL_TITLE + FULL_FOLD)
		then
			error(`{hex(ascii)} does not map as string.lower and string.upper do`, 0)
		end
	end

	-- The package decides Final_Sigma only when lowercasing U+03A3, so that must otherwise map to U+03C3.
	const sigma = records[recordOf[CAPITAL_SIGMA + 1]]
	if sigma.lower ~= SMALL_SIGMA - CAPITAL_SIGMA or bit32.btest(sigma.flags, FULL_LOWER) then
		error(`{hex(CAPITAL_SIGMA)} no longer lowercases to {hex(SMALL_SIGMA)}`, 0)
	end

	const function list(name: string, field: (Record) -> number, doc: string): { string }
		const items: { string } = {}
		for _, record in records do
			table.insert(items, tostring(field(record)))
		end
		return { `--- {doc}`, `const {name}: \{ number } = table.freeze(\{ {table.concat(items, ", ")} })`, "" }
	end
	const function indices(name: string, from: { number }, doc: string): { string }
		const items: { string } = {}
		for _, index in from do
			table.insert(items, tostring(index))
		end
		return { `--- {doc}`, `const {name}: \{ number } = table.freeze(\{ {table.concat(items, ", ")} })`, "" }
	end
	const function packed(name: string, entries: { Entry }, doc: string): { string }
		return {
			`--- {doc}`,
			`const {name} = base64.decode(buffer.fromstring("{ucdValues.encode(ucdValues.packSequences(entries))}"))`,
			"",
		}
	end

	const body: { string } = {}
	const function append(lines: { string })
		table.move(lines, 1, #lines, #body + 1, body)
	end
	append(indices("evenRecords", evenRecords, "The record of an even code point, by its value plus 1."))
	append(indices("oddRecords", oddRecords, "The record of an odd code point, by its value plus 1."))
	append(list("lowerDelta", function(record: Record): number
		return record.lower
	end, "Simple_Lowercase_Mapping minus the code point, by record."))
	append(list("upperDelta", function(record: Record): number
		return record.upper
	end, "Simple_Uppercase_Mapping minus the code point, by record."))
	append(list("titleDelta", function(record: Record): number
		return record.title
	end, "Simple_Titlecase_Mapping minus the code point, by record."))
	append(list("foldDelta", function(record: Record): number
		return record.fold
	end, "Simple_Case_Folding minus the code point, by record."))
	append(list("recordFlags", function(record: Record): number
		return record.flags
	end, "The flags of each record."))
	table.insert(body, "--- The bits of `recordFlags`.")
	table.insert(body, "const flags = table.freeze({")
	for position, entry in FLAGS do
		table.insert(body, `\t--- {entry.doc}`)
		table.insert(body, `\t{entry.name} = {bit32.lshift(1, position - 1)},`)
	end
	table.insert(body, "})")
	table.insert(body, "")
	table.insert(body, "--- The most bytes of UTF-8 that one code point maps to.")
	table.insert(body, `const MAX_BYTES = {maxBytes}`)
	table.insert(body, "")
	const format = "Each record is a 3-byte code point, a 1-byte length and the 3-byte code points it maps to."
	append(packed("lowerData", lowerEntries, `Full lowercase mappings that differ from the simple ones. {format}`))
	append(packed("upperData", upperEntries, `Full uppercase mappings that differ from the simple ones. {format}`))
	append(packed("titleData", titleEntries, `Full titlecase mappings that differ from the simple ones. {format}`))
	append(packed("foldData", foldEntries, `Full case foldings that differ from the simple ones. {format}`))

	const dataPath = `{generatedDirectory}/casemap-data.luau`
	fs.writeStringToFile(
		dataPath,
		ucdValues.renderModule(ucdValues.toRanges(values), false, body, {
			"evenRecords",
			"oddRecords",
			"lowerDelta",
			"upperDelta",
			"titleDelta",
			"foldDelta",
			"recordFlags",
			"flags",
			"MAX_BYTES",
			"lowerData",
			"upperData",
			"titleData",
			"foldData",
		})
	)

	return { dataPath }
end

return table.freeze({ generate = generate })

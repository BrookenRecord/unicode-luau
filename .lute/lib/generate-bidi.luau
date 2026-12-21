--- Writes the data of the bidi package: `packages/bidi/src/generated/bidi-data.luau`.
---
--- The data module holds one packed range table. Each code point's value is its Bidi_Class in the low bits, and above
--- them whether it opens or closes a bracket pair (Bidi_Paired_Bracket_Type). Beside the table are the bracket pairs and
--- the mirrored glyphs, as plain tables: they are small, and the algorithm reads them only for brackets.

const fs = require("@std/fs")
const parseUcd = require("./parse-ucd")
const ucdValues = require("./ucd-values")

export type Reader = (relativePath: string) -> string

--- The class takes the low 5 bits.
const CLASS_BITS = 5
const CLASS_MASK = bit32.lshift(1, CLASS_BITS) - 1

--- The flags, in the order of their bits above the class.
const FLAGS = {
	{ name = "OPEN_BRACKET", doc = "Bidi_Paired_Bracket_Type is Open." },
	{ name = "CLOSE_BRACKET", doc = "Bidi_Paired_Bracket_Type is Close." },
}

--- BD16 pairs brackets by canonical equivalence. Of the paired brackets, only these two have canonical decompositions
--- (singletons, in UnicodeData.txt). That file is not fetched, so they are listed here.
const CANONICAL_BRACKETS = {
	{ from = 0x2329, to = 0x3008 },
	{ from = 0x232A, to = 0x3009 },
}

const function flagBit(position: number): number
	return bit32.lshift(1, CLASS_BITS + position - 1)
end

const function hex(codepoint: number): string
	return string.format("0x%04X", codepoint)
end

const function parseCodepoint(field: string): number
	if const codepoint = tonumber(field, 16) then
		return codepoint
	end
	error(`"{field}" is not a code point`, 0)
end

--- Renders `{ [from] = to }` pairs, sorted by `from`, as the lines of a frozen table literal named `name`.
const function renderPairs(body: { string }, name: string, pairs: { { from: number, to: number } })
	table.sort(pairs, function(a: { from: number, to: number }, b: { from: number, to: number }): boolean
		return a.from < b.from
	end)
	table.insert(body, `const {name}: \{ [number]: number } = table.freeze(\{`)
	for _, pair in pairs do
		table.insert(body, `\t[{hex(pair.from)}] = {hex(pair.to)},`)
	end
	table.insert(body, "})")
end

--- Writes the data module into `generatedDirectory`, and returns its path.
const function generate(read: Reader, generatedDirectory: string): { string }
	const aliases = parseUcd.parseValueAliases(read("PropertyValueAliases.txt"), "bc")

	-- The Bidi_Class, by its short value names, in the order of PropertyValueAliases.txt with the default first.
	-- `@missing` lines give long names, so they are read through the aliases.
	const shortOf: { [string]: string } = {}
	for _, alias in aliases do
		shortOf[alias.short] = alias.short
		shortOf[alias.long] = alias.short
	end
	const classFile = parseUcd.parse(read("extracted/DerivedBidiClass.txt"))
	for _, entry in classFile.missing do
		const short = shortOf[entry.fields[1]]
		if short == nil then
			error(`@missing gives {entry.fields[1]}, which is not a Bidi_Class`, 0)
		end
		entry.fields[1] = short
	end
	const classOccurring = ucdValues.occurring(classFile)
	for _, entry in classFile.missing do
		classOccurring[entry.fields[1]] = true
	end
	const classNames = ucdValues.orderValues("L", classOccurring, ucdValues.shortNames(aliases))
	if #classNames > CLASS_MASK + 1 then
		error(`Bidi_Class has {#classNames} values, more than {CLASS_BITS} bits can number`, 0)
	end
	const classIndex = ucdValues.indexOf(classNames)
	const values = ucdValues.newValues()
	ucdValues.fillMissing(values, classFile, classIndex)
	ucdValues.fillEntries(values, classFile, classIndex)

	-- Bidi_Paired_Bracket and Bidi_Paired_Bracket_Type.
	const bracketFile = parseUcd.parse(read("BidiBrackets.txt"))
	const pairs: { { from: number, to: number } } = {}
	for _, entry in bracketFile.entries do
		if entry.from ~= entry.to then
			error(`BidiBrackets.txt lists a range, {hex(entry.from)}..{hex(entry.to)}`, 0)
		end
		const kind = entry.fields[2]
		const bit = if kind == "o" then flagBit(1) elseif kind == "c" then flagBit(2) else nil
		if bit == nil then
			error(`{hex(entry.from)} has Bidi_Paired_Bracket_Type {kind}, not o or c`, 0)
		end
		values[entry.from + 1] = bit32.bor(values[entry.from + 1], bit)
		table.insert(pairs, { from = entry.from, to = parseCodepoint(entry.fields[1]) })
	end
	for _, canonical in CANONICAL_BRACKETS do
		const value = values[canonical.from + 1]
		if bit32.band(value, flagBit(1) + flagBit(2)) == 0 then
			error(`{hex(canonical.from)} is no longer a paired bracket`, 0)
		end
	end

	-- Bidi_Mirroring_Glyph. Code points the file does not list have none.
	const mirrorFile = parseUcd.parse(read("BidiMirroring.txt"))
	const mirrors: { { from: number, to: number } } = {}
	for _, entry in mirrorFile.entries do
		table.insert(mirrors, { from = entry.from, to = parseCodepoint(entry.fields[1]) })
	end

	-- The ASCII table holds a byte for each code point below 128.
	for codepoint = 0, 127 do
		if values[codepoint + 1] > 0xFF then
			error(string.format("U+%04X has a bidi value that does not fit in a byte", codepoint), 0)
		end
	end

	const body = {
		"--- The Bidi_Class values, by their short value names.",
		"const classes = table.freeze({",
	}
	for position, name in classNames do
		table.insert(body, `\t{name} = {position - 1},`)
	end
	table.insert(body, "})")
	table.insert(body, "")
	table.insert(body, "--- The bits of a value that hold its class.")
	table.insert(body, `const CLASS_MASK = {CLASS_MASK}`)
	table.insert(body, "")
	table.insert(body, "--- The bits above the class.")
	table.insert(body, "const flags = table.freeze({")
	for position, flag in FLAGS do
		table.insert(body, `\t--- {flag.doc}`)
		table.insert(body, `\t{flag.name} = {flagBit(position)},`)
	end
	table.insert(body, "})")
	table.insert(body, "")
	table.insert(body, "--- Bidi_Paired_Bracket: the other bracket of each pair.")
	renderPairs(body, "pairedBracket", pairs)
	table.insert(body, "")
	table.insert(body, "--- The brackets that BD16 matches as a canonically equivalent bracket.")
	renderPairs(body, "canonicalBracket", table.clone(CANONICAL_BRACKETS))
	table.insert(body, "")
	table.insert(body, "--- Bidi_Mirroring_Glyph, for the code points that have one.")
	renderPairs(body, "mirror", mirrors)

	const dataPath = `{generatedDirectory}/bidi-data.luau`
	fs.writeStringToFile(
		dataPath,
		ucdValues.renderModule(
			ucdValues.toRanges(values),
			false,
			body,
			{ "classes", "CLASS_MASK", "flags", "pairedBracket", "canonicalBracket", "mirror" }
		)
	)

	return { dataPath }
end

return table.freeze({ generate = generate })

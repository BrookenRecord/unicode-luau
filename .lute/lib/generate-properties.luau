--- Writes the data of the properties package: one module per property in `packages/properties/src/generated/`, and
--- `types.luau` with the type of each property's values.
---
--- Each module holds a packed range table (see unicode-core). Category 0 is the property's default, the value of code
--- points the file does not list, so the table leaves those code points out.

const fs = require("@std/fs")
const parseUcd = require("./parse-ucd")
const ucdValues = require("./ucd-values")

const newValues = ucdValues.newValues
const toRanges = ucdValues.toRanges
const indexOf = ucdValues.indexOf
const quote = ucdValues.quote
const renderModule = ucdValues.renderModule
const orderValues = ucdValues.orderValues
const occurring = ucdValues.occurring
const fillMissing = ucdValues.fillMissing
const fillEntries = ucdValues.fillEntries
const shortNames = ucdValues.shortNames

--- The emoji properties, in the order of their bits in the emoji table.
const EMOJI_FLAGS = {
	"Emoji",
	"Emoji_Presentation",
	"Emoji_Modifier",
	"Emoji_Modifier_Base",
	"Emoji_Component",
	"Extended_Pictographic",
}

export type Reader = (relativePath: string) -> string

--- `const values: { types.T } = { ... }`, the value of each category in order. The literal is annotated where it is
--- written, because `table.freeze` would widen its strings to `string`.
const function valuesBody(typeName: string, names: { string }): { string }
	const quoted: { string } = {}
	for _, name in names do
		table.insert(quoted, quote(name))
	end
	return { `const values: \{ types.{typeName} } = \{ {table.concat(quoted, ", ")} }`, "table.freeze(values)" }
end

const function unionType(name: string, values: { string }): string
	const quoted: { string } = {}
	for _, value in values do
		table.insert(quoted, quote(value))
	end
	return `export type {name} =\n\t| {table.concat(quoted, "\n\t| ")}\n`
end

const function longNames(aliases: { parseUcd.Alias }): { string }
	const names: { string } = {}
	for _, alias in aliases do
		table.insert(names, alias.long)
	end
	return names
end

--- Writes every module into `directory` and returns their paths.
const function generate(read: Reader, directory: string): { string }
	const aliases = read("PropertyValueAliases.txt")
	const written: { string } = {}
	const function write(name: string, content: string)
		const target = `{directory}/{name}`
		fs.writeStringToFile(target, content)
		table.insert(written, target)
	end

	-- General_Category, by its short value names. The file lists every code point.
	const generalFile = parseUcd.parse(read("extracted/DerivedGeneralCategory.txt"))
	const generalNames =
		orderValues("Cn", occurring(generalFile), shortNames(parseUcd.parseValueAliases(aliases, "gc")))
	const generalValues = newValues()
	fillEntries(generalValues, generalFile, indexOf(generalNames))
	write(
		"general-category-data.luau",
		renderModule(toRanges(generalValues), true, valuesBody("GeneralCategory", generalNames), { "values" })
	)

	-- East_Asian_Width, by its short value names.
	const widthFile = parseUcd.parse(read("EastAsianWidth.txt"))
	const widthAliases = parseUcd.parseValueAliases(aliases, "ea")
	const widthOccurring = occurring(widthFile)
	for _, entry in widthFile.missing do
		widthOccurring[entry.fields[1]] = true
	end
	const widthNames = orderValues("N", widthOccurring, shortNames(widthAliases))
	const widthValues = newValues()
	fillMissing(widthValues, widthFile, indexOf(widthNames))
	fillEntries(widthValues, widthFile, indexOf(widthNames))
	write(
		"east-asian-width-data.luau",
		renderModule(toRanges(widthValues), true, valuesBody("EastAsianWidth", widthNames), { "values" })
	)

	-- Script, by its long value names, as Scripts.txt gives them.
	const scriptAliases = parseUcd.parseValueAliases(aliases, "sc")
	const longByShort: { [string]: string } = {}
	for _, alias in scriptAliases do
		longByShort[alias.short] = alias.long
		for _, other in alias.others do
			longByShort[other] = alias.long
		end
	end
	const scriptFile = parseUcd.parse(read("Scripts.txt"))
	const extensionsFile = parseUcd.parse(read("ScriptExtensions.txt"))
	const scriptOccurring = occurring(scriptFile)
	-- Script_Extensions names a few scripts that no code point has as its Script.
	const extensionSets: { [string]: boolean } = {}
	for _, entry in extensionsFile.entries do
		const names: { string } = {}
		for short in string.gmatch(entry.fields[1], "%S+") do
			const long = longByShort[short] or error(`ScriptExtensions.txt names an unknown script {short}`, 0)
			scriptOccurring[long] = true
			table.insert(names, long)
		end
		entry.fields[1] = table.concat(names, " ")
		extensionSets[entry.fields[1]] = true
	end
	const scriptNames = orderValues("Unknown", scriptOccurring, longNames(scriptAliases))
	const scriptValues = newValues()
	fillMissing(scriptValues, scriptFile, indexOf(scriptNames))
	fillEntries(scriptValues, scriptFile, indexOf(scriptNames))
	write(
		"script-data.luau",
		renderModule(toRanges(scriptValues), true, valuesBody("Script", scriptNames), { "values" })
	)

	-- Script_Extensions. Category 0 means the default, `{ Script }`; the others are sets of scripts.
	const sets: { string } = {}
	for set in extensionSets do
		table.insert(sets, set)
	end
	table.sort(sets)
	const setIndex: { [string]: number } = {}
	const setLines = { "const values: { { types.Script } } = {", "\t{}," }
	for position, set in sets do
		setIndex[set] = position
		const quoted: { string } = {}
		for name in string.gmatch(set, "%S+") do
			table.insert(quoted, quote(name))
		end
		table.insert(setLines, `\t\{ {table.concat(quoted, ", ")} },`)
	end
	table.insert(setLines, "}")
	table.insert(setLines, "for _, set in values do")
	table.insert(setLines, "\ttable.freeze(set)")
	table.insert(setLines, "end")
	table.insert(setLines, "table.freeze(values)")
	if #sets > 2047 then
		error("Script_Extensions has more sets than a range table can number", 0)
	end
	const extensionValues = newValues()
	fillEntries(extensionValues, extensionsFile, setIndex)
	write("script-extensions-data.luau", renderModule(toRanges(extensionValues), true, setLines, { "values" }))

	-- Emoji properties: each category is a set of flags.
	const emojiFile = parseUcd.parse(read("emoji/emoji-data.txt"))
	const emojiValues = newValues()
	const flagLines = { "const flags = table.freeze({" }
	for position, name in EMOJI_FLAGS do
		const bit = bit32.lshift(1, position - 1)
		table.insert(flagLines, `\t{name} = {bit},`)
		for _, entry in emojiFile.entries do
			if entry.fields[1] == name then
				for codepoint = entry.from, entry.to do
					emojiValues[codepoint + 1] = bit32.bor(emojiValues[codepoint + 1], bit)
				end
			end
		end
	end
	table.insert(flagLines, "})")
	for _, entry in emojiFile.entries do
		if not table.find(EMOJI_FLAGS, entry.fields[1]) then
			error(`emoji-data.txt has a property {entry.fields[1]} that the emoji table does not hold`, 0)
		end
	end
	write("emoji-data.luau", renderModule(toRanges(emojiValues), false, flagLines, { "flags" }))

	write(
		"types.luau",
		table.concat({
			"-- This file was @generated by .lute/generate.luau. Do not edit.",
			"",
			"--- General_Category, by its short value names.",
			unionType("GeneralCategory", generalNames),
			"--- East_Asian_Width, by its short value names.",
			unionType("EastAsianWidth", widthNames),
			"--- Script and Script_Extensions, by their long value names.",
			unionType("Script", scriptNames),
			"return nil",
			"",
		}, "\n")
	)

	return written
end

return table.freeze({ generate = generate })

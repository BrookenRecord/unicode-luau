--- Checks every code point against the Unicode Character Database files in `unicode-data/`. The files are parsed here,
--- independently of the generator, so that a bug in its parser cannot hide in both.

const fs = require("@std/fs")
const test = require("@std/test")

const properties = require("@unicode-properties")
const rangeTable = require("@unicode-core").rangeTable

const MAX_CODEPOINT = 0x10FFFF

type Entry = { from: number, to: number, value: string }

const function readUnicodeFile(relativePath: string): string
	return fs.readFileToString(`unicode-data/{relativePath}`)
end

const function trim(text: string): string
	return (string.gsub(string.gsub(text, "^%s+", ""), "%s+$", ""))
end

const function parseLine(text: string): Entry?
	const rangeText, value = string.match(text, "^([^;]+);([^;]+)")
	if rangeText == nil or value == nil then
		return nil
	end
	const first, last = string.match(trim(rangeText), "^(%x+)%.%.(%x+)$")
	const single = string.match(trim(rangeText), "^(%x+)$")
	const from = tonumber(first or single, 16)
	const to = tonumber(last or single, 16)
	assert(from and to, `cannot read the range in "{text}"`)
	return { from = from, to = to, value = trim(value) }
end

--- The entries of a file, and its `@missing` defaults.
const function parseFile(relativePath: string): ({ Entry }, { Entry })
	const entries: { Entry } = {}
	const missing: { Entry } = {}
	for line in string.gmatch(readUnicodeFile(relativePath), "[^\n]+") do
		const missingText = string.match(line, "^# @missing: (.*)$")
		if missingText then
			table.insert(missing, assert(parseLine(missingText)))
		elseif const entry = parseLine(string.match(line, "^([^#]*)") or "") then
			table.insert(entries, entry)
		end
	end
	return entries, missing
end

--- The value of every code point, at index `codepoint + 1`, given a default and the entries that override it.
const function expand(default: string, entries: { read Entry }): { string }
	const values = table.create(MAX_CODEPOINT + 1, default)
	for _, entry in entries do
		for codepoint = entry.from, entry.to do
			values[codepoint + 1] = entry.value
		end
	end
	return values
end

const function onlyDefault(missing: { read Entry }): string
	assert(#missing == 1, "the file has more than one @missing line")
	assert(missing[1].from == 0 and missing[1].to == MAX_CODEPOINT, "the @missing line does not cover every code point")
	return missing[1].value
end

--- Fails with the first code point whose value differs, so that a broken table reports one line, not a million.
const function firstMismatch(expected: { read string }, actual: (codepoint: number) -> string): string?
	for codepoint = 0, MAX_CODEPOINT do
		const got = actual(codepoint)
		if got ~= expected[codepoint + 1] then
			return string.format("U+%04X: expected %s, got %s", codepoint, expected[codepoint + 1], got)
		end
	end
	return nil
end

--- Script names in ScriptExtensions.txt are short (`Arab`); the API gives long ones (`Arabic`).
const function longScriptNames(): { [string]: string }
	const names: { [string]: string } = {}
	for line in string.gmatch(readUnicodeFile("PropertyValueAliases.txt"), "[^\n]+") do
		const short, long = string.match(line, "^sc%s*;%s*(%S+)%s*;%s*(%S+)")
		if short and long then
			names[short] = long
		end
	end
	return names
end

--- The scripts of a set, sorted and joined with spaces.
const function joinSorted(list: { read string }): string
	const copy: { string } = {}
	for _, item in list do
		table.insert(copy, item)
	end
	table.sort(copy)
	return table.concat(copy, " ")
end

test.suite("PropertiesConformance", function(suite)
	suite:case("generalCategoryMatchesDerivedGeneralCategory", function(assert)
		const entries = parseFile("extracted/DerivedGeneralCategory.txt")
		-- The file lists every code point, unassigned ones as Cn.
		local listed = 0
		for _, entry in entries do
			listed += entry.to - entry.from + 1
		end
		assert.eq(listed, MAX_CODEPOINT + 1)
		assert.eq(firstMismatch(expand("Cn", entries), properties.generalCategory), nil)
	end)

	suite:case("eastAsianWidthMatchesEastAsianWidth", function(assert)
		const entries, missing = parseFile("EastAsianWidth.txt")
		assert.eq(firstMismatch(expand(onlyDefault(missing), entries), properties.eastAsianWidth), nil)
	end)

	suite:case("scriptMatchesScripts", function(assert)
		const entries, missing = parseFile("Scripts.txt")
		assert.eq(firstMismatch(expand(onlyDefault(missing), entries), properties.script), nil)
	end)

	suite:case("scriptExtensionsMatchScriptExtensions", function(assert)
		const entries = parseFile("ScriptExtensions.txt")
		const names = longScriptNames()
		const expected: { string } = table.create(MAX_CODEPOINT + 1, "")
		for _, entry in entries do
			const long: { string } = {}
			for short in string.gmatch(entry.value, "%S+") do
				table.insert(long, names[short] or error(`unknown script {short}`))
			end
			table.sort(long)
			for codepoint = entry.from, entry.to do
				expected[codepoint + 1] = table.concat(long, " ")
			end
		end
		-- A code point that the file does not list has its Script as its only extension.
		for codepoint = 0, MAX_CODEPOINT do
			if expected[codepoint + 1] == "" then
				expected[codepoint + 1] = properties.script(codepoint)
			end
		end
		const function actual(codepoint: number): string
			return joinSorted(properties.scriptExtensions(codepoint))
		end
		assert.eq(firstMismatch(expected, actual), nil)
	end)

	suite:case("emojiPropertiesMatchEmojiData", function(assert)
		const entries = parseFile("emoji/emoji-data.txt")
		const lookups: { [string]: (codepoint: number) -> boolean } = {
			Emoji = properties.isEmoji,
			Emoji_Presentation = properties.isEmojiPresentation,
			Emoji_Modifier = properties.isEmojiModifier,
			Emoji_Modifier_Base = properties.isEmojiModifierBase,
			Emoji_Component = properties.isEmojiComponent,
			Extended_Pictographic = properties.isExtendedPictographic,
		}
		-- Every property in the file has a lookup, so none is left out of the table.
		for _, entry in entries do
			assert.neq(lookups[entry.value], nil)
		end
		for name, lookup in lookups do
			const listed: { Entry } = {}
			for _, entry in entries do
				if entry.value == name then
					table.insert(listed, { from = entry.from, to = entry.to, value = "true" })
				end
			end
			assert.neq(#listed, 0)
			const function actual(codepoint: number): string
				return tostring(lookup(codepoint))
			end
			assert.eq(firstMismatch(expand("false", listed), actual), nil)
		end
	end)
end)

test.suite("PropertiesTables", function(suite)
	suite:case("tablesAgreeWithTheLookups", function(assert)
		-- The lookups use a copy of core's search, so check them against core's own for every code point.
		const values = properties.values
		const tables = properties.tables
		const pairsToCheck: {
			{
				data: { read rangeData: buffer, read asciiData: buffer },
				names: { read string },
				lookup: (number) -> string,
			}
		} =
			{
				{ data = tables.generalCategory, names = values.generalCategory, lookup = properties.generalCategory },
				{ data = tables.eastAsianWidth, names = values.eastAsianWidth, lookup = properties.eastAsianWidth },
				{ data = tables.script, names = values.script, lookup = properties.script },
			}
		for _, check in pairsToCheck do
			const expected: { string } = table.create(MAX_CODEPOINT + 1, "")
			for codepoint = 0, MAX_CODEPOINT do
				const category =
					rangeTable.lookupCategoryWithAscii(check.data.asciiData, check.data.rangeData, codepoint)
				expected[codepoint + 1] = check.names[category + 1]
			end
			assert.eq(firstMismatch(expected, check.lookup), nil)
		end

		const emoji = tables.emoji
		const flag = properties.emojiFlags.Extended_Pictographic
		for codepoint = 0, MAX_CODEPOINT do
			const category = rangeTable.lookupCategoryWithAscii(emoji.asciiData, emoji.rangeData, codepoint)
			if bit32.btest(category, flag) ~= properties.isExtendedPictographic(codepoint) then
				assert.eq(string.format("U+%04X", codepoint), "agrees with core")
			end
		end
	end)

	suite:case("defaultsComeFirst", function(assert)
		assert.eq(properties.values.generalCategory[1], "Cn")
		assert.eq(properties.values.eastAsianWidth[1], "N")
		assert.eq(properties.values.script[1], "Unknown")
	end)

	suite:case("everythingIsFrozen", function(assert)
		assert.eq(table.isfrozen(properties), true)
		assert.eq(table.isfrozen(properties.values), true)
		assert.eq(table.isfrozen(properties.values.generalCategory), true)
		assert.eq(table.isfrozen(properties.tables), true)
		assert.eq(table.isfrozen(properties.emojiFlags), true)
		assert.eq(table.isfrozen(properties.scriptExtensions(0x0660)), true)
		assert.eq(table.isfrozen(properties.scriptExtensions(0x41)), true)
	end)

	suite:case("scriptExtensionsDoNotAllocate", function(assert)
		assert.that(rawequal(properties.scriptExtensions(0x41), properties.scriptExtensions(0x42)))
		assert.that(rawequal(properties.scriptExtensions(0x0660), properties.scriptExtensions(0x0661)))
	end)

	suite:case("codePointsOutsideTheRangeHaveTheDefaults", function(assert)
		for _, codepoint in { -1, MAX_CODEPOINT + 1, 0x7FFFFFFF } do
			assert.eq(properties.generalCategory(codepoint), "Cn")
			assert.eq(properties.eastAsianWidth(codepoint), "N")
			assert.eq(properties.script(codepoint), "Unknown")
			assert.eq(properties.isEmoji(codepoint), false)
		end
	end)

	suite:case("examples", function(assert)
		assert.eq(properties.generalCategory(0x41), "Lu")
		assert.eq(properties.generalCategory(0x0663), "Nd")
		assert.eq(properties.eastAsianWidth(0x4E00), "W")
		assert.eq(properties.eastAsianWidth(0xFF21), "F")
		assert.eq(properties.script(0x0627), "Arabic")
		assert.eq(properties.script(0x41), "Latin")
		assert.eq(properties.script(0x20), "Common")
		assert.eq(joinSorted(properties.scriptExtensions(0x0660)), "Arabic Thaana Yezidi")
		assert.eq(properties.isEmoji(0x23), true)
		assert.eq(properties.isEmojiPresentation(0x23), false)
		assert.eq(properties.isEmojiPresentation(0x1F600), true)
		assert.eq(properties.isEmojiModifier(0x1F3FB), true)
		assert.eq(properties.isEmojiModifierBase(0x1F44D), true)
		assert.eq(properties.isEmojiComponent(0x200D), true)
		assert.eq(properties.isExtendedPictographic(0x1F600), true)
	end)
end)

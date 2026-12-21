--- Pins the public API: a change here is a change of major version.

const test = require("@std/test")

const properties = require("@unicode-properties")

type GeneralCategory = properties.GeneralCategory
type EastAsianWidth = properties.EastAsianWidth
type Script = properties.Script
type RangeTableData = properties.RangeTableData

const function keysOf(value: unknown): string
	assert(type(value) == "table", "not a table")
	const keys: { string } = {}
	for key in value do
		table.insert(keys, tostring(key))
	end
	table.sort(keys)
	return table.concat(keys, " ")
end

test.suite("PropertiesApi", function(suite)
	suite:case("exports", function(assert)
		assert.eq(
			keysOf(properties),
			"eastAsianWidth emojiFlags generalCategory isEmoji isEmojiComponent isEmojiModifier isEmojiModifierBase "
				.. "isEmojiPresentation isExtendedPictographic script scriptExtensions tables values"
		)
		assert.eq(keysOf(properties.values), "eastAsianWidth generalCategory script")
		assert.eq(keysOf(properties.tables), "eastAsianWidth emoji generalCategory script scriptExtensions")
	end)

	suite:case("exportedTypes", function(assert)
		const category: GeneralCategory = properties.generalCategory(0x41)
		const width: EastAsianWidth = properties.eastAsianWidth(0x41)
		const script: Script = properties.script(0x41)
		const data: RangeTableData = properties.tables.script
		assert.eq(category, "Lu")
		assert.eq(width, "Na")
		assert.eq(script, "Latin")
		assert.eq(buffer.len(data.asciiData), 128)
	end)
end)

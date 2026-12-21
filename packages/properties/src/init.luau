--- unicode-properties: Unicode character properties of code points. Only what this module returns is public.

const eastAsianWidthData = require("@self/generated/east-asian-width-data")
const emojiData = require("@self/generated/emoji-data")
const generalCategoryData = require("@self/generated/general-category-data")
const lookup = require("@self/lookup")
const scriptData = require("@self/generated/script-data")
const scriptExtensionsData = require("@self/generated/script-extensions-data")
const types = require("@self/generated/types")

export type GeneralCategory = types.GeneralCategory
export type EastAsianWidth = types.EastAsianWidth
export type Script = types.Script

--- A packed range table in unicode-core's format, with an ASCII table beside it. Category 0 is the property's default.
export type RangeTableData = {
	read rangeData: buffer,
	read asciiData: buffer,
}

const tables: {
	read generalCategory: RangeTableData,
	read eastAsianWidth: RangeTableData,
	read script: RangeTableData,
	read scriptExtensions: RangeTableData,
	read emoji: RangeTableData,
} =
	table.freeze({
		generalCategory = generalCategoryData,
		eastAsianWidth = eastAsianWidthData,
		script = scriptData,
		scriptExtensions = scriptExtensionsData,
		emoji = emojiData,
	})

return table.freeze({
	generalCategory = lookup.generalCategory,
	eastAsianWidth = lookup.eastAsianWidth,
	script = lookup.script,
	scriptExtensions = lookup.scriptExtensions,
	isEmoji = lookup.isEmoji,
	isEmojiPresentation = lookup.isEmojiPresentation,
	isEmojiModifier = lookup.isEmojiModifier,
	isEmojiModifierBase = lookup.isEmojiModifierBase,
	isEmojiComponent = lookup.isEmojiComponent,
	isExtendedPictographic = lookup.isExtendedPictographic,

	--- Every value of each property, in category order: the default first.
	values = table.freeze({
		generalCategory = generalCategoryData.values,
		eastAsianWidth = eastAsianWidthData.values,
		script = scriptData.values,
	}),

	--- The range tables behind the lookups, for packages that look up code points in their own hot loops. Category n
	--- means `values[n + 1]`; in `emoji`, a category is a set of the bits in `emojiFlags`.
	tables = tables,
	emojiFlags = emojiData.flags,
})

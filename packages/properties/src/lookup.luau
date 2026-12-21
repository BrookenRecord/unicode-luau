--!optimize 2

--- The lookups behind the public API. They share one copy of the range-table search, so that Luau can inline it.

const unicodeCore = require("@unicode-core")

const eastAsianWidthData = require("./generated/east-asian-width-data")
const emojiData = require("./generated/emoji-data")
const generalCategoryData = require("./generated/general-category-data")
const scriptData = require("./generated/script-data")
const scriptExtensionsData = require("./generated/script-extensions-data")
const types = require("./generated/types")

-- The table format is unicode-core's. The constants are repeated as literals so that Luau folds them into the code.
const BYTES_PER_RANGE = 8
const CODEPOINT_MASK = 0x1FFFFF
const CATEGORY_SHIFT = 21

const rangeTable = unicodeCore.rangeTable
assert(BYTES_PER_RANGE == rangeTable.BYTES_PER_RANGE, "unicode-core packs range tables differently")
assert(CODEPOINT_MASK == rangeTable.CODEPOINT_MASK, "unicode-core packs range tables differently")
assert(CATEGORY_SHIFT == rangeTable.CATEGORY_SHIFT, "unicode-core packs range tables differently")

--- A copy of `rangeTable.lookupCategory`: Luau inlines functions only within a module. `tests/lookup.test.luau`
--- checks that the lookups agree with core for every code point.
@native
const function lookupCategory(bufferData: buffer, codepoint: number): number
	const rangeCount = buffer.len(bufferData) // BYTES_PER_RANGE
	local low = 0
	local high = rangeCount - 1

	while low <= high do
		const mid = (low + high) // 2
		const offset = mid * BYTES_PER_RANGE
		const from = buffer.readu32(bufferData, offset)
		const toAndCategory = buffer.readu32(bufferData, offset + 4)
		const to = bit32.band(toAndCategory, CODEPOINT_MASK)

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

@native
const function lookup(asciiData: buffer, rangeData: buffer, codepoint: number): number
	if codepoint < 128 and codepoint >= 0 then
		return buffer.readu8(asciiData, codepoint)
	end

	return lookupCategory(rangeData, codepoint)
end

const GENERAL_CATEGORY_ASCII = generalCategoryData.asciiData
const GENERAL_CATEGORY_RANGES = generalCategoryData.rangeData
const GENERAL_CATEGORIES = generalCategoryData.values

const EAST_ASIAN_WIDTH_ASCII = eastAsianWidthData.asciiData
const EAST_ASIAN_WIDTH_RANGES = eastAsianWidthData.rangeData
const EAST_ASIAN_WIDTHS = eastAsianWidthData.values

const SCRIPT_ASCII = scriptData.asciiData
const SCRIPT_RANGES = scriptData.rangeData
const SCRIPTS = scriptData.values

const SCRIPT_EXTENSIONS_ASCII = scriptExtensionsData.asciiData
const SCRIPT_EXTENSIONS_RANGES = scriptExtensionsData.rangeData
const SCRIPT_EXTENSION_SETS = scriptExtensionsData.values

-- The Script_Extensions of a code point that ScriptExtensions.txt does not list: its Script alone. One frozen table per
-- script, so that lookups allocate nothing.
const SINGLE_SCRIPTS: { { read types.Script } } = {}
for index, script in SCRIPTS do
	SINGLE_SCRIPTS[index] = table.freeze({ script })
end
table.freeze(SINGLE_SCRIPTS)

const EMOJI_ASCII = emojiData.asciiData
const EMOJI_RANGES = emojiData.rangeData
const EMOJI_FLAGS = emojiData.flags

const EMOJI = EMOJI_FLAGS.Emoji
const EMOJI_PRESENTATION = EMOJI_FLAGS.Emoji_Presentation
const EMOJI_MODIFIER = EMOJI_FLAGS.Emoji_Modifier
const EMOJI_MODIFIER_BASE = EMOJI_FLAGS.Emoji_Modifier_Base
const EMOJI_COMPONENT = EMOJI_FLAGS.Emoji_Component
const EXTENDED_PICTOGRAPHIC = EMOJI_FLAGS.Extended_Pictographic

@native
const function generalCategory(codepoint: number): types.GeneralCategory
	return GENERAL_CATEGORIES[lookup(GENERAL_CATEGORY_ASCII, GENERAL_CATEGORY_RANGES, codepoint) + 1]
end

@native
const function eastAsianWidth(codepoint: number): types.EastAsianWidth
	return EAST_ASIAN_WIDTHS[lookup(EAST_ASIAN_WIDTH_ASCII, EAST_ASIAN_WIDTH_RANGES, codepoint) + 1]
end

@native
const function script(codepoint: number): types.Script
	return SCRIPTS[lookup(SCRIPT_ASCII, SCRIPT_RANGES, codepoint) + 1]
end

@native
const function scriptExtensions(codepoint: number): { read types.Script }
	const set = lookup(SCRIPT_EXTENSIONS_ASCII, SCRIPT_EXTENSIONS_RANGES, codepoint)
	if set == 0 then
		return SINGLE_SCRIPTS[lookup(SCRIPT_ASCII, SCRIPT_RANGES, codepoint) + 1]
	end
	return SCRIPT_EXTENSION_SETS[set + 1]
end

@native
const function emojiFlags(codepoint: number): number
	return lookup(EMOJI_ASCII, EMOJI_RANGES, codepoint)
end

@native
const function isEmoji(codepoint: number): boolean
	return bit32.btest(emojiFlags(codepoint), EMOJI)
end

@native
const function isEmojiPresentation(codepoint: number): boolean
	return bit32.btest(emojiFlags(codepoint), EMOJI_PRESENTATION)
end

@native
const function isEmojiModifier(codepoint: number): boolean
	return bit32.btest(emojiFlags(codepoint), EMOJI_MODIFIER)
end

@native
const function isEmojiModifierBase(codepoint: number): boolean
	return bit32.btest(emojiFlags(codepoint), EMOJI_MODIFIER_BASE)
end

@native
const function isEmojiComponent(codepoint: number): boolean
	return bit32.btest(emojiFlags(codepoint), EMOJI_COMPONENT)
end

@native
const function isExtendedPictographic(codepoint: number): boolean
	return bit32.btest(emojiFlags(codepoint), EXTENDED_PICTOGRAPHIC)
end

return table.freeze({
	generalCategory = generalCategory,
	eastAsianWidth = eastAsianWidth,
	script = script,
	scriptExtensions = scriptExtensions,
	isEmoji = isEmoji,
	isEmojiPresentation = isEmojiPresentation,
	isEmojiModifier = isEmojiModifier,
	isEmojiModifierBase = isEmojiModifierBase,
	isEmojiComponent = isEmojiComponent,
	isExtendedPictographic = isExtendedPictographic,
})

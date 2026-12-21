--- The width table is generated from East_Asian_Width, General_Category and the emoji properties instead of depending on
--- unicode-properties, which would add every property's data to the package. These tests keep the table in step with
--- unicode-properties for every code point.

const test = require("@std/test")

const properties = require("@unicode-properties")
const width = require("@unicode-width")

const MAX_CODEPOINT = 0x10FFFF

const WIDE: { [string]: boolean } = { W = true, F = true }

--- Returns the first code point from U+00A0 where `check` fails, or nil.
const function firstMismatch(check: (codepoint: number) -> boolean): string?
	for codepoint = 0xA0, MAX_CODEPOINT do
		if codepoint >= 0xD800 and codepoint <= 0xDFFF then
			continue
		end
		if not check(codepoint) then
			return string.format("U+%04X", codepoint)
		end
	end
	return nil
end

const function isRegionalIndicator(codepoint: number): boolean
	return codepoint >= 0x1F1E6 and codepoint <= 0x1F1FF
end

test.suite("WidthMatchesProperties", function(suite)
	-- Outside CJK mode, a visible code point is wide when it is Wide or Fullwidth or has emoji presentation. Regional
	-- indicators are one column each, so that a flag is two; U+17A4 KHMER INDEPENDENT VOWEL QAA is wide, and U+17D8
	-- KHMER SIGN BEYYAL three columns.
	suite:case("wide", function(assert)
		assert.eq(
			firstMismatch(function(codepoint)
				const result = width.codepointWidth(codepoint)
				if result == 0 or codepoint == 0x17D8 then
					return true
				end
				const wide = (
					WIDE[properties.eastAsianWidth(codepoint)] == true
					or properties.isEmojiPresentation(codepoint)
					or properties.isEmojiModifier(codepoint)
					or codepoint == 0x17A4
				) and not isRegionalIndicator(codepoint)
				return (result == 2) == wide
			end),
			nil
		)
	end)

	-- In CJK mode, ambiguous symbols are wide too. Ambiguous letters and modifier symbols stay narrow.
	suite:case("ambiguous", function(assert)
		assert.eq(
			firstMismatch(function(codepoint)
				if properties.eastAsianWidth(codepoint) ~= "A" or width.codepointWidth(codepoint) == 0 then
					return true
				end
				const category = properties.generalCategory(codepoint)
				const letter = string.sub(category, 1, 1) == "L" or category == "Sk"
				return width.codepointWidthCjk(codepoint) == if letter then 1 else 2
			end),
			nil
		)
	end)

	-- Nonspacing and enclosing marks take no column. U+2D7F TIFINAGH CONSONANT JOINER is visible unless it joins two
	-- consonants.
	suite:case("marks", function(assert)
		assert.eq(
			firstMismatch(function(codepoint)
				const category = properties.generalCategory(codepoint)
				if (category ~= "Mn" and category ~= "Me") or codepoint == 0x2D7F then
					return true
				end
				return width.codepointWidth(codepoint) == 0 and width.codepointWidthCjk(codepoint) == 0
			end),
			nil
		)
	end)

	-- An Emoji_Modifier_Base followed by a modifier is one emoji, two columns wide, even when the base alone has text
	-- presentation.
	suite:case("emojiModifierBase", function(assert)
		assert.eq(
			firstMismatch(function(codepoint)
				if not properties.isEmojiModifierBase(codepoint) then
					return true
				end
				return width.width(utf8.char(codepoint, 0x1F3FB)) == 2
			end),
			nil
		)
	end)
end)

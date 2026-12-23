const test = require("@std/test")

const segmenter = require("@unicode-segmentation")
const testData = require("./test-data")

test.suite("GraphemeBreakTest", function(suite)
	for index, entry in testData.grapheme do
		suite:case(`case_{index}`, function(assert)
			const result = segmenter.splitGraphemes(entry.input)
			assert.eq(entry.expected, result)
		end)
	end
end)

test.suite("GraphemeEdgeCases", function(suite)
	suite:case("prependDouble", function(assert)
		const input = " " .. utf8.char(0x0600, 0x0600) .. " "
		const parts = segmenter.splitGraphemes(input)

		assert.eq(2, #parts)
		assert.eq(" ", parts[1])
		assert.eq(utf8.char(0x0600, 0x0600) .. " ", parts[2])
	end)

	suite:case("prependThenSpaces", function(assert)
		const input = utf8.char(0x0600) .. "  "
		const parts = segmenter.splitGraphemes(input)

		assert.eq(2, #parts)
		assert.eq(utf8.char(0x0600) .. " ", parts[1])
		assert.eq(" ", parts[2])
	end)

	suite:case("indexOffsets", function(assert)
		const input = "a" .. utf8.char(0x0301) .. "b"
		const segments = segmenter.graphemes(input)

		assert.eq(2, #segments)
		assert.eq(1, segments[1].index)
		assert.eq(4, segments[2].index)
	end)

	suite:case("emojiZwjSequence", function(assert)
		const input = utf8.char(0x1F469, 0x200D, 0x1F4BB)
		const parts = segmenter.splitGraphemes(input)

		assert.eq(1, #parts)
		assert.eq(input, parts[1])
	end)

	suite:case("familyEmojiSequence", function(assert)
		const input = utf8.char(0x1F468, 0x200D, 0x1F467, 0x200D, 0x1F466)
		const parts = segmenter.splitGraphemes(input)

		assert.eq(1, #parts)
		assert.eq(input, parts[1])
	end)

	suite:case("doubleSkinTone", function(assert)
		const input = utf8.char(0x1F938, 0x1F3FE, 0x1F3FE)
		const parts = segmenter.splitGraphemes(input)

		assert.eq(1, #parts)
		assert.eq(input, parts[1])
	end)

	suite:case("zwjWithoutEmojiBase", function(assert)
		const input = utf8.char(0x61, 0x0301, 0x200D, 0x1F469)
		const parts = segmenter.splitGraphemes(input)

		assert.eq(2, #parts)
		assert.eq(utf8.char(0x61, 0x0301, 0x200D), parts[1])
		assert.eq(utf8.char(0x1F469), parts[2])
	end)

	suite:case("regionalIndicatorPairs", function(assert)
		const first, second = utf8.char(0x1F1FA, 0x1F1F8), utf8.char(0x1F1E8, 0x1F1E6)
		assert.eq({ first, second }, segmenter.splitGraphemes(first .. second))
		-- A new run counts from its own start.
		const one = utf8.char(0x1F1FA)
		assert.eq({ one, "a", first, "a", first, one }, segmenter.splitGraphemes(`{one}a{first}a{first}{one}`))
	end)

	suite:case("indicConjunct", function(assert)
		const input = utf8.char(0x0915, 0x094D, 0x0915)
		const parts = segmenter.splitGraphemes(input)

		assert.eq(1, #parts)
	end)

	-- GB9c needs every code point between the consonants to be an Indic_Conjunct_Break Extend or Linker.
	suite:case("indicConjunctStopsAtOtherMarks", function(assert)
		-- ZWNJ is a Grapheme_Extend that is there to keep the consonants apart.
		assert.eq({ "\u{915}\u{94D}\u{200C}", "\u{937}" }, segmenter.splitGraphemes("\u{915}\u{94D}\u{200C}\u{937}"))
		assert.eq({ "\u{915}\u{200C}\u{94D}", "\u{937}" }, segmenter.splitGraphemes("\u{915}\u{200C}\u{94D}\u{937}"))
		-- A spacing mark, on either side of the virama.
		assert.eq({ "\u{915}\u{94D}\u{903}", "\u{937}" }, segmenter.splitGraphemes("\u{915}\u{94D}\u{903}\u{937}"))
		assert.eq({ "\u{915}\u{903}\u{94D}", "\u{937}" }, segmenter.splitGraphemes("\u{915}\u{903}\u{94D}\u{937}"))
	end)

	suite:case("indicConjunctWithExtendAndZwj", function(assert)
		for _, input in
			{
				"\u{915}\u{94D}\u{200D}\u{937}",
				"\u{915}\u{93C}\u{94D}\u{937}",
				"\u{915}\u{94D}\u{94D}\u{937}\u{94D}\u{915}",
			}
		do
			assert.eq({ input }, segmenter.splitGraphemes(input))
		end
	end)

	suite:case("indicConjunctAfterPrepend", function(assert)
		-- U+0D4E MALAYALAM LETTER DOT REPH and U+0600 ARABIC NUMBER SIGN are Prepend.
		for _, input in { "\u{D4E}\u{D15}\u{D4D}\u{D15}", "\u{600}\u{915}\u{94D}\u{937}" } do
			assert.eq({ input }, segmenter.splitGraphemes(input))
		end
	end)
end)

local test = require("@std/test")

local segmenter = require("@unicode-segmentation")
local testData = require("./test-data")

test.suite("GraphemeBreakTest", function(suite)
	for index, entry in testData.grapheme do
		suite:case(`case_{index}`, function(assert)
			local result = segmenter.splitGraphemes(entry.input)
			assert.eq(entry.expected, result)
		end)
	end
end)

test.suite("GraphemeEdgeCases", function(suite)
	suite:case("prependDouble", function(assert)
		local input = " " .. utf8.char(0x0600, 0x0600) .. " "
		local parts = segmenter.splitGraphemes(input)

		assert.eq(2, #parts)
		assert.eq(" ", parts[1])
		assert.eq(utf8.char(0x0600, 0x0600) .. " ", parts[2])
	end)

	suite:case("prependThenSpaces", function(assert)
		local input = utf8.char(0x0600) .. "  "
		local parts = segmenter.splitGraphemes(input)

		assert.eq(2, #parts)
		assert.eq(utf8.char(0x0600) .. " ", parts[1])
		assert.eq(" ", parts[2])
	end)

	suite:case("indexOffsets", function(assert)
		local input = "a" .. utf8.char(0x0301) .. "b"
		local segments = segmenter.graphemes(input)

		assert.eq(2, #segments)
		assert.eq(1, segments[1].index)
		assert.eq(4, segments[2].index)
	end)

	suite:case("emojiZwjSequence", function(assert)
		local input = utf8.char(0x1F469, 0x200D, 0x1F4BB)
		local parts = segmenter.splitGraphemes(input)

		assert.eq(1, #parts)
		assert.eq(input, parts[1])
	end)

	suite:case("familyEmojiSequence", function(assert)
		local input = utf8.char(0x1F468, 0x200D, 0x1F467, 0x200D, 0x1F466)
		local parts = segmenter.splitGraphemes(input)

		assert.eq(1, #parts)
		assert.eq(input, parts[1])
	end)

	suite:case("doubleSkinTone", function(assert)
		local input = utf8.char(0x1F938, 0x1F3FE, 0x1F3FE)
		local parts = segmenter.splitGraphemes(input)

		assert.eq(1, #parts)
		assert.eq(input, parts[1])
	end)

	suite:case("zwjWithoutEmojiBase", function(assert)
		local input = utf8.char(0x61, 0x0301, 0x200D, 0x1F469)
		local parts = segmenter.splitGraphemes(input)

		assert.eq(2, #parts)
		assert.eq(utf8.char(0x61, 0x0301, 0x200D), parts[1])
		assert.eq(utf8.char(0x1F469), parts[2])
	end)

	suite:case("regionalIndicatorPairs", function(assert)
		local input = utf8.char(0x1F1FA, 0x1F1F8, 0x1F1E8, 0x1F1E6)
		local parts = segmenter.splitGraphemes(input)

		assert.eq(2, #parts)
	end)

	suite:case("indicConjunct", function(assert)
		local input = utf8.char(0x0915, 0x094D, 0x0915)
		local parts = segmenter.splitGraphemes(input)

		assert.eq(1, #parts)
	end)
end)

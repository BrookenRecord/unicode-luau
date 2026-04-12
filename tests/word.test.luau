local test = require("@std/test")

local segmenter = require("@src")
local testData = require("./test-data")

test.suite("WordBreakTest", function(suite)
	for index, entry in testData.word do
		suite:case(`case_{index}`, function(assert)
			local result = segmenter.splitWords(entry.input)
			assert.eq(entry.expected, result)
		end)
	end
end)

test.suite("WordEdgeCases", function(suite)
	suite:case("crlfPair", function(assert)
		local input = "\r\n"
		local parts = segmenter.splitWords(input)

		assert.eq(1, #parts)
		assert.eq(input, parts[1])
	end)

	suite:case("zwjEmojiSequence", function(assert)
		local input = utf8.char(0x1F469, 0x200D, 0x1F4BB)
		local segments = segmenter.words(input)

		assert.eq(1, #segments)
		assert.eq(true, segments[1].isWordLike == false)
	end)

	suite:case("hebrewQuote", function(assert)
		local input = "א׳ב"
		local parts = segmenter.splitWords(input)

		assert.eq(1, #parts)
	end)

	suite:case("midNumeric", function(assert)
		local input = "3.14"
		local parts = segmenter.splitWords(input)

		assert.eq(1, #parts)
	end)

	suite:case("regionalIndicatorPairs", function(assert)
		local input = utf8.char(0x1F1FA, 0x1F1F8, 0x1F1E8, 0x1F1E6)
		local parts = segmenter.splitWords(input)

		assert.eq(2, #parts)
	end)

	suite:case("wsegSpaceWithExtend", function(assert)
		local input = " " .. utf8.char(0x0301) .. " "
		local parts = segmenter.splitWords(input)

		assert.eq(2, #parts)
	end)

	suite:case("wordLikeFlag", function(assert)
		local segments = segmenter.words("hi!")

		assert.eq(true, segments[1].isWordLike)
		assert.eq(false, segments[2].isWordLike)
	end)

	suite:case("underscoreNotWordLike", function(assert)
		local segments = segmenter.words("_")

		assert.eq(1, #segments)
		assert.eq(false, segments[1].isWordLike)
	end)
end)

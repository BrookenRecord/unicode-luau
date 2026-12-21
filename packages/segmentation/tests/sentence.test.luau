local test = require("@std/test")

local segmenter = require("@unicode-segmentation")
local testData = require("./test-data")

test.suite("SentenceBreakTest", function(suite)
	for index, entry in testData.sentence do
		suite:case(`case_{index}`, function(assert)
			local result = segmenter.splitSentences(entry.input)
			assert.eq(entry.expected, result)
		end)
	end
end)

test.suite("SentenceEdgeCases", function(suite)
	suite:case("crlfPair", function(assert)
		local input = "\r\n"
		local parts = segmenter.splitSentences(input)

		assert.eq(1, #parts)
		assert.eq(input, parts[1])
	end)

	suite:case("decimalNumber", function(assert)
		local input = "3.14"
		local parts = segmenter.splitSentences(input)

		assert.eq(1, #parts)
		assert.eq(input, parts[1])
	end)

	suite:case("upperAtermUpper", function(assert)
		local input = "U.S."
		local parts = segmenter.splitSentences(input)

		assert.eq(1, #parts)
		assert.eq(input, parts[1])
	end)

	suite:case("atermLowerLookahead", function(assert)
		local input = "e.g. the"
		local parts = segmenter.splitSentences(input)

		assert.eq(1, #parts)
		assert.eq(input, parts[1])
	end)

	suite:case("terminalWithSpaces", function(assert)
		local input = "Hello!  Next"
		local parts = segmenter.splitSentences(input)

		assert.eq(2, #parts)
		assert.eq("Hello!  ", parts[1])
		assert.eq("Next", parts[2])
	end)
end)

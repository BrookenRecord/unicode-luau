const test = require("@std/test")

const segmenter = require("@unicode-segmentation")
const testData = require("./test-data")

test.suite("SentenceBreakTest", function(suite)
	for index, entry in testData.sentence do
		suite:case(`case_{index}`, function(assert)
			const result = segmenter.splitSentences(entry.input)
			assert.eq(entry.expected, result)
		end)
	end
end)

test.suite("SentenceEdgeCases", function(suite)
	suite:case("crlfPair", function(assert)
		const input = "\r\n"
		const parts = segmenter.splitSentences(input)

		assert.eq(1, #parts)
		assert.eq(input, parts[1])
	end)

	suite:case("decimalNumber", function(assert)
		const input = "3.14"
		const parts = segmenter.splitSentences(input)

		assert.eq(1, #parts)
		assert.eq(input, parts[1])
	end)

	suite:case("upperAtermUpper", function(assert)
		const input = "U.S."
		const parts = segmenter.splitSentences(input)

		assert.eq(1, #parts)
		assert.eq(input, parts[1])
	end)

	suite:case("atermLowerLookahead", function(assert)
		const input = "e.g. the"
		const parts = segmenter.splitSentences(input)

		assert.eq(1, #parts)
		assert.eq(input, parts[1])
	end)

	suite:case("terminalWithSpaces", function(assert)
		const input = "Hello!  Next"
		const parts = segmenter.splitSentences(input)

		assert.eq(2, #parts)
		assert.eq("Hello!  ", parts[1])
		assert.eq("Next", parts[2])
	end)
end)

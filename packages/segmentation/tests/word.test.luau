local test = require("@std/test")

local segmenter = require("@unicode-segmentation")
local testData = require("./test-data")
local types = require("@unicode-segmentation/types")
local wordRuntime = require("@unicode-segmentation/word")

local function collectWordLike(input: string): { string }
	local segments = segmenter.words(input)
	local output = {}
	for _, entry in segments do
		if entry.isWordLike then
			table.insert(output, entry.segment)
		end
	end
	return output
end

local function collectSegments(segments: { types.WordSegment }): { string }
	local output = table.create(#segments)
	for index, entry in segments do
		output[index] = entry.segment
	end
	return output
end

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

	suite:case("longRegionalIndicatorChainEven", function(assert)
		local input = utf8.char(
			0x1F1E6,
			0x1F1EB,
			0x1F1E6,
			0x1F1FD,
			0x1F1E6,
			0x1F1F1,
			0x1F1E9,
			0x1F1FF,
			0x1F1E6,
			0x1F1F8,
			0x1F1E6,
			0x1F1E9,
			0x1F1E6,
			0x1F1F4
		)
		local parts = segmenter.splitWords(input)

		assert.eq(7, #parts)
		assert.eq(utf8.char(0x1F1E6, 0x1F1EB), parts[1])
		assert.eq(utf8.char(0x1F1E6, 0x1F1FD), parts[2])
		assert.eq(utf8.char(0x1F1E6, 0x1F1F1), parts[3])
		assert.eq(utf8.char(0x1F1E9, 0x1F1FF), parts[4])
		assert.eq(utf8.char(0x1F1E6, 0x1F1F8), parts[5])
		assert.eq(utf8.char(0x1F1E6, 0x1F1E9), parts[6])
		assert.eq(utf8.char(0x1F1E6, 0x1F1F4), parts[7])
	end)

	suite:case("longRegionalIndicatorChainOdd", function(assert)
		local input = utf8.char(
			0x1F1E6,
			0x1F1EB,
			0x1F1E6,
			0x1F1FD,
			0x1F1E6,
			0x1F1F1,
			0x1F1E9,
			0x1F1FF,
			0x1F1E6,
			0x1F1F8,
			0x1F1E6,
			0x1F1E9,
			0x1F1E6
		)
		local parts = segmenter.splitWords(input)

		assert.eq(7, #parts)
		assert.eq(utf8.char(0x1F1E6, 0x1F1EB), parts[1])
		assert.eq(utf8.char(0x1F1E6, 0x1F1FD), parts[2])
		assert.eq(utf8.char(0x1F1E6, 0x1F1F1), parts[3])
		assert.eq(utf8.char(0x1F1E9, 0x1F1FF), parts[4])
		assert.eq(utf8.char(0x1F1E6, 0x1F1F8), parts[5])
		assert.eq(utf8.char(0x1F1E6, 0x1F1E9), parts[6])
		assert.eq(utf8.char(0x1F1E6), parts[7])
	end)

	suite:case("regionalIndicatorWithLetters", function(assert)
		local input = utf8.char(0x1F1E6)
			.. "a"
			.. utf8.char(0x1F1EB, 0x1F1E6)
			.. utf8.char(0x1F1FD)
			.. "a"
			.. utf8.char(0x1F1E6, 0x1F1F1, 0x1F1E9, 0x1F1FF, 0x1F1E6, 0x1F1F8, 0x1F1E6, 0x1F1E9, 0x1F1E6)
		local parts = segmenter.splitWords(input)

		assert.eq(10, #parts)
		assert.eq(utf8.char(0x1F1E6), parts[1])
		assert.eq("a", parts[2])
		assert.eq(utf8.char(0x1F1EB, 0x1F1E6), parts[3])
		assert.eq(utf8.char(0x1F1FD), parts[4])
		assert.eq("a", parts[5])
		assert.eq(utf8.char(0x1F1E6, 0x1F1F1), parts[6])
		assert.eq(utf8.char(0x1F1E9, 0x1F1FF), parts[7])
		assert.eq(utf8.char(0x1F1E6, 0x1F1F8), parts[8])
		assert.eq(utf8.char(0x1F1E6, 0x1F1E9), parts[9])
		assert.eq(utf8.char(0x1F1E6), parts[10])
	end)

	suite:case("emojiWithModifier", function(assert)
		local input = utf8.char(0x1F60C, 0x1F44E, 0x1F3FC)
		local parts = segmenter.splitWords(input)

		assert.eq(2, #parts)
		assert.eq(utf8.char(0x1F60C), parts[1])
		assert.eq(utf8.char(0x1F44E, 0x1F3FC), parts[2])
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

	suite:case("asciiPunctuationSegments", function(assert)
		local input = "Hello, world!"
		local parts = segmenter.splitWords(input)

		assert.eq({ "Hello", ",", " ", "world", "!" }, parts)
	end)

	suite:case("asciiWordLikeExamples", function(assert)
		local input = "Hello, world! can't e.g. var1 123,456 foo_bar example.com 127.0.0.1:9090"
		local words = collectWordLike(input)

		assert.eq({
			"Hello",
			"world",
			"can't",
			"e.g",
			"var1",
			"123,456",
			"foo_bar",
			"example.com",
			"127.0.0.1",
			"9090",
		}, words)
	end)
end)

test.suite("AsciiFastPathParity", function(suite)
	suite:case("asciiSamples", function(assert)
		local samples = {
			"",
			"Hello, world!",
			"can't",
			"e.g.",
			"var1",
			"123,456",
			"foo_bar",
			"example.com",
			"127.0.0.1:9090",
			"Hello!  Next",
		}

		math.randomseed(12345)
		for _ = 1, 50 do
			local length = math.random(0, 40)
			local buffer = table.create(length)
			for index = 1, length do
				buffer[index] = string.char(math.random(0x20, 0x7E))
			end
			table.insert(samples, table.concat(buffer))
		end

		for _, sample in samples do
			local fast = collectSegments(wordRuntime.wordSegments(sample))
			local slow = collectSegments(wordRuntime.wordSegmentsUnicode(sample))
			assert.eq(fast, slow)
		end
	end)
end)

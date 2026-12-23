const test = require("@std/test")

const segmenter = require("@unicode-segmentation")
const testData = require("./test-data")
const types = require("@unicode-segmentation/types")
const wordRuntime = require("@unicode-segmentation/word")

const function collectWordLike(input: string): { string }
	const segments = segmenter.words(input)
	const output = {}
	for _, entry in segments do
		if entry.isWordLike then
			table.insert(output, entry.segment)
		end
	end
	return output
end

test.suite("WordBreakTest", function(suite)
	for index, entry in testData.word do
		suite:case(`case_{index}`, function(assert)
			const result = segmenter.splitWords(entry.input)
			assert.eq(entry.expected, result)
		end)
	end
end)

test.suite("WordEdgeCases", function(suite)
	suite:case("crlfPair", function(assert)
		const input = "\r\n"
		const parts = segmenter.splitWords(input)

		assert.eq(1, #parts)
		assert.eq(input, parts[1])
	end)

	suite:case("zwjEmojiSequence", function(assert)
		const input = utf8.char(0x1F469, 0x200D, 0x1F4BB)
		const segments = segmenter.words(input)

		assert.eq(1, #segments)
		assert.eq(true, segments[1].isWordLike == false)
	end)

	suite:case("hebrewQuotes", function(assert)
		-- WB7a: a single quote stays with the Hebrew letter before it. WB7b and WB7c: a double quote needs one on each side.
		assert.eq({ "\u{5D0}'" }, segmenter.splitWords("\u{5D0}'"))
		assert.eq({ '\u{5D0}"\u{5D1}' }, segmenter.splitWords('\u{5D0}"\u{5D1}'))
		assert.eq({ "\u{5D0}", '"', "a" }, segmenter.splitWords('\u{5D0}"a'))
		assert.eq({ "a", '"', "b" }, segmenter.splitWords('a"b'))
	end)

	suite:case("midNumeric", function(assert)
		const input = "3.14"
		const parts = segmenter.splitWords(input)

		assert.eq(1, #parts)
	end)

	-- MidNum and MidNumLet join digits (WB11, WB12), and not letters where they are only MidNum.
	suite:case("everyAsciiMidNumber", function(assert)
		for _, mark in { ".", ",", ";", "'" } do
			assert.eq({ `1{mark}2` }, segmenter.splitWords(`1{mark}2`))
		end
		assert.eq({ "1", ":", "2" }, segmenter.splitWords("1:2"))
		assert.eq({ "a", ";", "b" }, segmenter.splitWords("a;b"))
		assert.eq({ "a:b" }, segmenter.splitWords("a:b"))
	end)

	suite:case("regionalIndicatorPairs", function(assert)
		const first, second = utf8.char(0x1F1FA, 0x1F1F8), utf8.char(0x1F1E8, 0x1F1E6)
		assert.eq({ first, second }, segmenter.splitWords(first .. second))
	end)

	suite:case("longRegionalIndicatorChainEven", function(assert)
		const input = utf8.char(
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
		const parts = segmenter.splitWords(input)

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
		const input = utf8.char(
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
		const parts = segmenter.splitWords(input)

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
		const input = utf8.char(0x1F1E6)
			.. "a"
			.. utf8.char(0x1F1EB, 0x1F1E6)
			.. utf8.char(0x1F1FD)
			.. "a"
			.. utf8.char(0x1F1E6, 0x1F1F1, 0x1F1E9, 0x1F1FF, 0x1F1E6, 0x1F1F8, 0x1F1E6, 0x1F1E9, 0x1F1E6)
		const parts = segmenter.splitWords(input)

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
		const input = utf8.char(0x1F60C, 0x1F44E, 0x1F3FC)
		const parts = segmenter.splitWords(input)

		assert.eq(2, #parts)
		assert.eq(utf8.char(0x1F60C), parts[1])
		assert.eq(utf8.char(0x1F44E, 0x1F3FC), parts[2])
	end)

	suite:case("wsegSpaceWithExtend", function(assert)
		const input = " " .. utf8.char(0x0301) .. " "
		const parts = segmenter.splitWords(input)

		assert.eq(2, #parts)
	end)

	suite:case("wordLikeFlag", function(assert)
		const segments = segmenter.words("hi!")

		assert.eq(true, segments[1].isWordLike)
		assert.eq(false, segments[2].isWordLike)
	end)

	suite:case("wordLikeWithMarks", function(assert)
		-- Letters without a Word_Break class, such as Hiragana and Thai ones, stay word-like when a mark follows.
		for _, input in { "\u{304B}", "\u{304B}\u{3099}", "\u{E17}\u{E35}", "\u{E17}\u{E35}\u{E48}" } do
			const segments = segmenter.words(input)
			assert.eq(1, #segments)
			assert.eq(true, segments[1].isWordLike)
		end
		assert.eq(false, segmenter.words("!\u{301}")[1].isWordLike)
		-- U+00B8 CEDILLA is an ALetter but not alphabetic. The colon and its alphabetic mark are a word of their own.
		const segments = segmenter.words("\u{B8}:\u{345}")
		assert.eq({ false, true }, { segments[1].isWordLike, segments[2].isWordLike })
	end)

	-- WB3c joins ZWJ and an emoji. U+24C2 CIRCLED LATIN CAPITAL LETTER M is an emoji and an ALetter, so WB5 to WB13b
	-- apply after it.
	-- WB6 needs a letter after the colon. Without one, the colon and its alphabetic mark are a segment of their own.
	suite:case("wordLikeMarkAfterAColon", function(assert)
		const flags: { string } = {}
		for _, word in segmenter.words("\u{2C2}:\u{345} ") do
			table.insert(flags, `{#word.segment} {word.isWordLike}`)
		end
		assert.eq(table.concat(flags, ", "), "2 false, 3 true, 1 false")
	end)

	suite:case("zwjThenPictographicLetter", function(assert)
		for _, input in
			{ "\u{200D}\u{24C2}a", "a\u{200D}\u{24C2}a", "a'\u{200D}\u{24C2}1", "\u{1F469}\u{200D}\u{24C2}_a" }
		do
			const segments = segmenter.words(input)
			assert.eq(1, #segments)
			assert.eq(true, segments[1].isWordLike)
		end
	end)

	-- WB6 and WB12 look past the ZWJ, and an emoji is not what they look for.
	suite:case("zwjPictographicAfterMidLetter", function(assert)
		assert.eq({ "a", "'\u{200D}\u{1F4BB}" }, segmenter.splitWords("a'\u{200D}\u{1F4BB}"))
		assert.eq({ "1", ".\u{200D}\u{24C2}" }, segmenter.splitWords("1.\u{200D}\u{24C2}"))
		assert.eq({ "\u{5D0}", '"\u{200D}\u{24C2}' }, segmenter.splitWords('\u{5D0}"\u{200D}\u{24C2}'))
	end)

	suite:case("underscoreNotWordLike", function(assert)
		const segments = segmenter.words("_")

		assert.eq(1, #segments)
		assert.eq(false, segments[1].isWordLike)
	end)

	suite:case("asciiPunctuationSegments", function(assert)
		const input = "Hello, world!"
		const parts = segmenter.splitWords(input)

		assert.eq({ "Hello", ",", " ", "world", "!" }, parts)
	end)

	suite:case("asciiWordLikeExamples", function(assert)
		const input = "Hello, world! can't e.g. var1 123,456 foo_bar example.com 127.0.0.1:9090"
		const words = collectWordLike(input)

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

--- Each word with its offset and whether it is word-like.
const function describe(segments: { types.WordSegment }): string
	const parts: { string } = {}
	for _, entry in segments do
		table.insert(parts, `{entry.index}{if entry.isWordLike then "w" else ""}:{entry.segment}`)
	end
	return table.concat(parts, "|")
end

-- ASCII text takes a path of its own, which must give what the general path does.
test.suite("AsciiFastPathParity", function(suite)
	suite:case("every pair between letters, digits and marks", function(assert)
		for first = 0, 127 do
			for second = 0, 127 do
				const pair = string.char(first, second)
				const text = `a{pair}b {pair}1{pair}2_{pair}`
				const fast = describe(wordRuntime.wordSegments(text))
				if fast ~= describe(wordRuntime.wordSegmentsUnicode(text)) then
					assert.eq(string.format("%02X %02X: %s", first, second, fast), "the general path's words")
					return
				end
			end
		end
	end)

	suite:case("random texts", function(assert)
		local state = 12345
		const function random(limit: number): number
			state = state * 48271 % 2147483647
			return state * limit // 2147483647
		end
		for _ = 1, 5000 do
			const bytes: { string } = {}
			for _ = 1, random(24) + 1 do
				table.insert(bytes, string.char(random(128)))
			end
			const text = table.concat(bytes)
			assert.eq(describe(wordRuntime.wordSegments(text)), describe(wordRuntime.wordSegmentsUnicode(text)))
		end
	end)
end)

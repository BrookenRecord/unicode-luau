--- What every function does with text that is not UTF-8, and with numbers that are not code points.

const test = require("@std/test")

const segmenter = require("@unicode-segmentation")

const INVALID: { [string]: string } = {
	["a stray continuation byte"] = "a\x80b",
	["a stray continuation byte after a letter"] = "\u{E9}\x80",
	["a stray continuation byte first"] = "\x80a",
	["a cut sequence"] = "a\xE2\x82",
	["a cut sequence before a letter"] = "\xE2\x82a",
	["a byte that no sequence has"] = "\u{E9}\xFF",
	["an overlong sequence"] = "\xC0\x80",
	["a surrogate"] = "\xED\xA0\x80",
	["above U+10FFFF"] = "\xF4\x90\x80\x80",
}

test.suite("InvalidUtf8", function(suite)
	const functions: { [string]: (string) -> number } = {
		graphemes = segmenter.countGraphemes,
		words = segmenter.countWords,
		sentences = segmenter.countSentences,
	}
	for name, segment in functions do
		for description, text in INVALID do
			suite:case(`{name}: {description}`, function(assert)
				assert.eq((pcall(segment, text)), false)
			end)
		end
	end
end)

test.suite("CodePointsOutsideTheRange", function(suite)
	suite:case("have the default category", function(assert)
		for _, codepoint in { -1, 0x110000, 0x7FFFFFFF } do
			assert.eq(segmenter.graphemeCategory(codepoint), segmenter.GraphemeCategory.Any)
			assert.eq(segmenter.wordCategory(codepoint), segmenter.WordCategory.Any)
			assert.eq(segmenter.sentenceCategory(codepoint), segmenter.SentenceCategory.Any)
		end
	end)
end)

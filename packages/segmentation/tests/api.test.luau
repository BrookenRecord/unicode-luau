--- The public API of unicode-segmentation, as it was in 1.0.0. Upgrading must not change it, so a failure here means a
--- breaking change, not a test to update.

const test = require("@std/test")

const segmenter = require("@unicode-segmentation")

-- `lute check` type-checks this file, so these fail it if an exported type disappears or changes shape.
const SEGMENT: segmenter.Segment = { segment = "a", index = 1 }
const WORD_SEGMENT: segmenter.WordSegment = { segment = "a", index = 1, isWordLike = true }
const SENTENCE_SEGMENT: segmenter.SentenceSegment = { segment = "a", index = 1 }

const EXPORTS = {
	GraphemeCategory = "table",
	SentenceCategory = "table",
	WordCategory = "table",
	countGraphemes = "function",
	countSentences = "function",
	countWords = "function",
	graphemeCategory = "function",
	graphemes = "function",
	sentenceCategory = "function",
	sentences = "function",
	splitGraphemes = "function",
	splitSentences = "function",
	splitWords = "function",
	wordCategory = "function",
	words = "function",
}

const CATEGORIES: { [string]: { string } } = {
	GraphemeCategory = {
		"Any",
		"CR",
		"Control",
		"Extend",
		"Extended_Pictographic",
		"L",
		"LF",
		"LV",
		"LVT",
		"Prepend",
		"Regional_Indicator",
		"SpacingMark",
		"T",
		"V",
		"ZWJ",
	},
	WordCategory = {
		"Any",
		"ALetter",
		"CR",
		"Double_Quote",
		"Extend",
		"ExtendNumLet",
		"Format",
		"Hebrew_Letter",
		"Katakana",
		"LF",
		"MidLetter",
		"MidNum",
		"MidNumLet",
		"Newline",
		"Numeric",
		"Regional_Indicator",
		"Single_Quote",
		"WSegSpace",
		"ZWJ",
	},
	SentenceCategory = {
		"Any",
		"ATerm",
		"CR",
		"Close",
		"Extend",
		"Format",
		"LF",
		"Lower",
		"Numeric",
		"OLetter",
		"SContinue",
		"STerm",
		"Sep",
		"Sp",
		"Upper",
	},
}

--- Sorted `name: type` pairs, so that a difference shows in one line.
const function sortedPairs(types: { [string]: string }): string
	const parts: { string } = {}
	for key, kind in types do
		table.insert(parts, `{key}: {kind}`)
	end
	table.sort(parts)
	return table.concat(parts, ", ")
end

const function typesOf(value: { [string]: unknown }): { [string]: string }
	const types: { [string]: string } = {}
	for key, entry in value do
		types[key] = typeof(entry)
	end
	return types
end

test.suite("PublicApi", function(suite)
	suite:case("exports the same names", function(assert)
		const exported = segmenter :: { [string]: unknown }
		assert.eq(sortedPairs(typesOf(exported)), sortedPairs(EXPORTS))
	end)

	suite:case("is frozen", function(assert)
		assert.that(table.isfrozen(segmenter))
		for name in CATEGORIES do
			assert.that(table.isfrozen((segmenter :: { [string]: unknown })[name] :: {}))
		end
	end)

	suite:case("keeps every category value", function(assert)
		for name, expected in CATEGORIES do
			const categories = (segmenter :: { [string]: unknown })[name] :: { [string]: number }
			const actual: { string } = {}
			for category, value in categories do
				actual[value + 1] = category
			end
			assert.eq(table.concat(actual, ", "), table.concat(expected, ", "))
		end
	end)

	suite:case("returns segments of the exported shapes", function(assert)
		assert.eq(segmenter.graphemes("a")[1].segment, SEGMENT.segment)
		assert.eq(segmenter.words("a")[1].isWordLike, WORD_SEGMENT.isWordLike)
		assert.eq(segmenter.sentences("a")[1].index, SENTENCE_SEGMENT.index)
	end)
end)

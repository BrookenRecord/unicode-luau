--- The segmentation fuzzers: grapheme clusters, words and sentences, compared with ICU (`fuzz/icu`).
---
--- The result is the 1-based byte offset of each segment, separated by commas. The tests of the package check
--- `isWordLike`, which is not a part of UAX #29.

const findsWordsWithoutDictionary = require("./dictionary-scripts").findsWordsWithoutDictionary
const inputs = require("./fuzz-inputs")
const segmentation = require("@unicode-segmentation")

type Kinds = (codepoint: number) -> string

--- The value of a Unicode file and Extended_Pictographic, and for grapheme clusters Indic_Conjunct_Break.
const function kinds(file: string, usesConjuncts: boolean): Kinds
	const values = inputs.readValues(file)
	const pictographic = inputs.readValues("emoji/emoji-data.txt", "Extended_Pictographic")
	const conjunct = inputs.readValues("DerivedCoreProperties.txt", "InCB")
	return function(codepoint: number): string
		const parts = { values[codepoint] }
		if pictographic[codepoint] == "Extended_Pictographic" then
			table.insert(parts, "pictographic")
		end
		if usesConjuncts and conjunct[codepoint] ~= "None" then
			table.insert(parts, conjunct[codepoint])
		end
		return table.concat(parts, " ")
	end
end

const function pool(kindOf: Kinds, accepts: ((number) -> boolean)?, extras: { number }): { number }
	const result: { number } = {}
	for _, codepoint in
		inputs.representatives(function(codepoint): string
			return if accepts and not accepts(codepoint) then "excluded" else kindOf(codepoint)
		end, extras)
	do
		if accepts == nil or accepts(codepoint) then
			table.insert(result, codepoint)
		end
	end
	return result
end

--- Around the swept code point. Together the contexts of a target give every class a result of its own.
const GRAPHEME_CONTEXTS = {
	{ "\u{A9}", "\u{200D}\u{A9}" },
	{ "\u{1160}", "\u{11A8}\u{AC00}" },
	{ "\u{1100}", "\u{200D}" },
	{ "\u{903}\u{D}", "\u{A}" },
	{ "\u{600}\u{903}", "\u{1160}" },
	{ "\u{1100}\u{1F1E6}", "" },
	{ "\u{915}\u{94D}", "\u{0}" },
	{ "\u{1160}\u{915}", "\u{915}" },
	{ "\u{200D}\u{A9}", "\u{A9}\u{600}" },
	{ "\u{1100}\u{11A8}", "\u{200D}\u{A9}" },
	{ "\u{915}\u{94D}", "\u{915}\u{1160}" },
}

const WORD_CONTEXTS = {
	{ "'\u{3031}", "\u{AD}0" },
	{ "\u{200D}", "':" },
	{ "\u{3031}\u{5D0}", "\u{1F1E6}\u{B}" },
	{ "\u{2139}'", "\u{A}\u{22}" },
	{ ".\u{D}", " \u{200D}" },
	{ "\u{AD}", "\u{A9}\u{3031}" },
	{ "\u{5D0}", "\u{2139}\u{200D}" },
	{ "0", "0" },
	{ "\u{5D0}", "\u{5D0}\u{A}" },
}

const SENTENCE_CONTEXTS = {
	{ "a!", "\u{22}a" },
	{ "\u{85}\u{D}", "A" },
	{ "!.", "\u{A}" },
	{ "\u{9}\u{AD}", ".A" },
	{ ".\u{9}", "" },
	{ ".", "a" },
}

const GRAPHEME_CORPUS = {
	"",
	"a\u{301}\r\n\u{1F469}\u{200D}\u{1F4BB}\u{1F1FA}\u{1F1F8}\u{1F1E8}",
	-- GB9c: a virama joins two consonants, unless ZWNJ or a spacing mark is between them.
	"\u{915}\u{94D}\u{937} \u{915}\u{94D}\u{200D}\u{937} \u{915}\u{94D}\u{200C}\u{937} \u{915}\u{94D}\u{903}\u{937}",
	"\u{600}\u{915}\u{94D}\u{937} \u{D4E}\u{D15}\u{D4D}\u{D15}",
}

const WORD_CORPUS = {
	"",
	"Hello, world! can't e.g. 123,456 foo_bar 3.14 a:b \u{5D0}\"\u{5D1} \u{5D0}'",
	"\u{200D}\u{24C2}a a'\u{200D}\u{24C2}a a'\u{200D}\u{1F4BB} 1.\u{200D}\u{24C2} \u{5D0}\"\u{200D}\u{24C2}",
}

const SENTENCE_CORPUS = {
	"",
	'Hello!  Next. 3.14 e.g. the U.S. is (here.) "Yes." no\u{2029}Next\r\nLast',
}

const function offsets(segments: { read { read index: number } }): string
	const result: { string } = {}
	for position, segment in segments do
		result[position] = tostring(segment.index)
	end
	return table.concat(result, ",")
end

return table.freeze({
	grapheme = table.freeze({
		source = function(): inputs.Source
			const kindOf = kinds("auxiliary/GraphemeBreakProperty.txt", true)
			return {
				corpus = GRAPHEME_CORPUS,
				kindOf = kindOf,
				pool = pool(kindOf, nil, { 0x0061, 0x0301, 0x1F469 }),
				sweep = inputs.inContexts(GRAPHEME_CONTEXTS, "\n"),
			}
		end,
		describe = function(text: string): { string }
			return { offsets(segmentation.graphemes(text)) }
		end,
	}),
	word = table.freeze({
		source = function(): inputs.Source
			const kindOf = kinds("auxiliary/WordBreakProperty.txt", false)
			const accepts = findsWordsWithoutDictionary()
			return {
				corpus = inputs.concat(WORD_CORPUS, inputs.asciiPairs()),
				kindOf = kindOf,
				pool = pool(kindOf, accepts, { 0x0020, 0x0061, 0x0301, 0x1F469 }),
				accepts = accepts,
				sweep = inputs.inContexts(WORD_CONTEXTS, "\n"),
			}
		end,
		describe = function(text: string): { string }
			return { offsets(segmentation.words(text)) }
		end,
	}),
	sentence = table.freeze({
		source = function(): inputs.Source
			const kindOf = inputs.readValues("auxiliary/SentenceBreakProperty.txt")
			const function sentenceKind(codepoint: number): string
				return kindOf[codepoint]
			end
			return {
				corpus = SENTENCE_CORPUS,
				kindOf = sentenceKind,
				pool = pool(sentenceKind, nil, { 0x0061, 0x0020 }),
				sweep = inputs.inContexts(SENTENCE_CONTEXTS, "\n"),
			}
		end,
		describe = function(text: string): { string }
			return { offsets(segmentation.sentences(text)) }
		end,
	}),
})

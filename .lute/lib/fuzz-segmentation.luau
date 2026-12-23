--- The segmentation fuzzers: grapheme clusters, words and sentences, compared with ICU (`fuzz/icu`).
---
--- The result is the 1-based byte offset of each segment, separated by commas, with `w` after those of word-like ones.
---
--- The pools come from the Unicode files and not from the package's tables, so that a distinction the package does not
--- make is still tried.

const config = require("./config")
const findsWordsWithoutDictionary = require("./dictionary-scripts").findsWordsWithoutDictionary
const fs = require("@std/fs")
const inputs = require("./fuzz-inputs")
const parseProperties = require("./parse-properties").parseProperties
const segmentation = require("@unicode-segmentation")

--- The value that a Unicode file gives each code point it lists, of the properties in `only` or of all.
const function readValues(file: string, only: { string }?): { [number]: string }
	const values: { [number]: string } = {}
	const path = `{config.UNICODE_DATA_DIR}/{file}`
	for value, ranges in parseProperties(fs.readFileToString(path), only) do
		for _, range in ranges do
			for codepoint = range.from, range.to do
				values[codepoint] = value
			end
		end
	end
	return values
end

--- One code point for each combination of the values of a Unicode file, Indic_Conjunct_Break, Extended_Pictographic
--- and whether it makes a word word-like.
const function pool(file: string, accepts: ((number) -> boolean)?, extras: { number }): { number }
	const values = readValues(file)
	const conjunct = readValues("DerivedCoreProperties.txt", { "InCB" })
	const pictographic = readValues("emoji/emoji-data.txt", { "Extended_Pictographic" })
	const alphabetic = readValues("DerivedCoreProperties.txt", { "Alphabetic" })
	const result: { number } = {}
	const candidates = inputs.representatives(function(codepoint): unknown
		if accepts and not accepts(codepoint) then
			return "excluded"
		end
		return `{values[codepoint]} {conjunct[codepoint]} {pictographic[codepoint]} {alphabetic[codepoint]}`
	end, extras)
	for _, codepoint in candidates do
		if accepts == nil or accepts(codepoint) then
			table.insert(result, codepoint)
		end
	end
	return result
end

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

const function wordOffsets(text: string): string
	const result: { string } = {}
	for position, segment in segmentation.words(text) do
		result[position] = if segment.isWordLike then `{segment.index}w` else tostring(segment.index)
	end
	return table.concat(result, ",")
end

return table.freeze({
	grapheme = table.freeze({
		source = function(): inputs.Source
			return {
				corpus = GRAPHEME_CORPUS,
				pool = pool("auxiliary/GraphemeBreakProperty.txt", nil, { 0x0061, 0x0301, 0x1F469 }),
				-- Next to a letter, itself, and what each rule joins.
				sweep = function(c)
					return `a{c}{c}\u{1F469}\u{200D}{c}\u{915}\u{94D}{c}\u{94D}\u{937}\u{1100}{c}\u{1161}{c}\u{11A8}`
				end,
			}
		end,
		describe = function(text: string): { string }
			return { offsets(segmentation.graphemes(text)) }
		end,
	}),
	word = table.freeze({
		source = function(): inputs.Source
			return {
				corpus = WORD_CORPUS,
				pool = pool(
					"auxiliary/WordBreakProperty.txt",
					findsWordsWithoutDictionary,
					{ 0x0020, 0x0061, 0x0301, 0x1F469 }
				),
				accepts = findsWordsWithoutDictionary,
				sweep = function(c)
					return `a{c}a{c}{c}1{c}1 {c} \u{5D0}{c}\u{5D0}_{c}\u{200D}{c}`
				end,
			}
		end,
		describe = function(text: string): { string }
			return { wordOffsets(text) }
		end,
	}),
	sentence = table.freeze({
		source = function(): inputs.Source
			return {
				corpus = SENTENCE_CORPUS,
				pool = pool("auxiliary/SentenceBreakProperty.txt", nil, { 0x0061, 0x0020 }),
				sweep = function(c)
					return `a.{c}A. {c}a! {c}A{c}.{c}B? {c}{c} A`
				end,
			}
		end,
		describe = function(text: string): { string }
			return { offsets(segmentation.sentences(text)) }
		end,
	}),
})

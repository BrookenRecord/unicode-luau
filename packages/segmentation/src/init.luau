const core = require("@self/core")
const grapheme = require("@self/grapheme")
const graphemeData = require("@self/generated/grapheme-data")
const sentence = require("@self/sentence")
const sentenceData = require("@self/generated/sentence-data")
const types = require("@self/types")
const word = require("@self/word")
const wordData = require("@self/generated/word-data")

export type Segment = types.Segment
export type WordSegment = types.WordSegment
export type SentenceSegment = types.SentenceSegment

--- The category Any, which numbers that are not code points have too.
const DEFAULT_CATEGORY = 0

const segmenter = {}

--- Segments text into extended grapheme clusters.
function segmenter.graphemes(input: string): { Segment }
	return grapheme.graphemeSegments(input)
end

--- Splits text into grapheme cluster strings.
function segmenter.splitGraphemes(input: string): { string }
	return grapheme.splitGraphemes(input)
end

--- Counts grapheme clusters in the given text.
function segmenter.countGraphemes(input: string): number
	return grapheme.countGraphemes(input)
end

--- Looks up the Grapheme_Cluster_Break category for a codepoint.
function segmenter.graphemeCategory(codepoint: number): number
	return if codepoint < 0 then DEFAULT_CATEGORY else core.lookupGraphemeCategory(codepoint)
end

segmenter.GraphemeCategory = graphemeData.categories

--- Segments text into word boundary segments.
function segmenter.words(input: string): { WordSegment }
	return word.wordSegments(input)
end

--- Splits text into word boundary strings.
function segmenter.splitWords(input: string): { string }
	return word.splitWords(input)
end

--- Counts word boundary segments in the given text.
function segmenter.countWords(input: string): number
	return word.countWords(input)
end

--- Looks up the Word_Break category for a codepoint.
function segmenter.wordCategory(codepoint: number): number
	return if codepoint < 0 then DEFAULT_CATEGORY else core.lookupWordCategory(codepoint)
end

segmenter.WordCategory = wordData.categories

--- Segments text into sentence boundary segments.
function segmenter.sentences(input: string): { Segment }
	return sentence.sentenceSegments(input)
end

--- Splits text into sentence boundary strings.
function segmenter.splitSentences(input: string): { string }
	return sentence.splitSentences(input)
end

--- Counts sentence boundary segments in the given text.
function segmenter.countSentences(input: string): number
	return sentence.countSentences(input)
end

--- Looks up the Sentence_Break category for a codepoint.
function segmenter.sentenceCategory(codepoint: number): number
	return if codepoint < 0 then DEFAULT_CATEGORY else core.lookupSentenceCategory(codepoint)
end

segmenter.SentenceCategory = sentenceData.categories

return table.freeze(segmenter)

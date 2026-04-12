local core = require("@self/core")
local grapheme = require("@self/grapheme")
local graphemeData = require("@self/generated/grapheme-data")
local word = require("@self/word")
local wordData = require("@self/generated/word-data")

export type Segment = {
	segment: string,
	index: number,
}

export type WordSegment = {
	segment: string,
	index: number,
	isWordLike: boolean,
}

local segmenter = {}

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
	return core.lookupGraphemeCategory(codepoint)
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
	return core.lookupWordCategory(codepoint)
end

segmenter.WordCategory = wordData.categories

return table.freeze(segmenter)

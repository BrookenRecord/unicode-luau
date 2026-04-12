local core = require("@self/core")
local grapheme = require("@self/grapheme")
local graphemeData = require("@self/generated/grapheme-data")

export type Segment = {
	segment: string,
	index: number,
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

return table.freeze(segmenter)

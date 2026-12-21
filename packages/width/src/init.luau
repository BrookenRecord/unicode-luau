--- unicode-width: how many columns text takes in a monospace grid, such as a terminal or a code editor. Only what this
--- module returns is public.
---
--- The CJK variants count East_Asian_Width=Ambiguous characters as two columns, as CJK terminals and fonts do. Every
--- function raises an error on invalid UTF-8.

const clusters = require("@self/clusters")
const types = require("@self/types")
const width = require("@self/width")

export type ClusterSegment = types.ClusterSegment

const api = {}

--- The width of the text in columns, by the rules of Rust's unicode-width crate. Emoji sequences, flags and some
--- ligatures count as one character. Controls count one column each, and CR LF one in all.
function api.width(text: string): number
	return width.stringWidth(text, false)
end

--- Like `width`, but ambiguous characters take two columns.
function api.widthCjk(text: string): number
	return width.stringWidth(text, true)
end

--- The width of one code point on its own: 0, 1, 2 or 3 columns, or nil for a control character (U+0000 to U+001F
--- and U+007F to U+009F).
function api.codepointWidth(codepoint: number): number?
	return width.codepointWidth(codepoint, false)
end

--- Like `codepointWidth`, but ambiguous characters take two columns.
function api.codepointWidthCjk(codepoint: number): number?
	return width.codepointWidth(codepoint, true)
end

--- The width of the text as terminals that lay text out by grapheme cluster count it: each cluster takes the width
--- `width` gives it alone, at most 2 columns. Requires unicode-segmentation on its first call.
function api.clusterWidth(text: string): number
	return clusters.totalWidth(text, false)
end

--- Like `clusterWidth`, but ambiguous characters take two columns.
function api.clusterWidthCjk(text: string): number
	return clusters.totalWidth(text, true)
end

--- The text's grapheme clusters, each with its 1-based byte offset and its width as `clusterWidth` counts it. Their
--- widths give the column of each cluster, for moving a cursor or aligning text.
function api.clusters(text: string): { ClusterSegment }
	return clusters.clusters(text, false)
end

--- Like `clusters`, but ambiguous characters take two columns.
function api.clustersCjk(text: string): { ClusterSegment }
	return clusters.clusters(text, true)
end

return table.freeze(api)

--!optimize 2

--- Widths by grapheme cluster, as terminals that lay text out by cluster give them: each cluster takes the width that
--- `width` gives it alone, at most 2. A cluster never shares its cells with the next one, so rules that join code
--- points across clusters, such as Khmer coeng signs, do not apply.

const types = require("./types")
const width = require("./width")

type Segmentation = typeof(require("@unicode-segmentation"))

type ClusterSegment = types.ClusterSegment

const MAX_CLUSTER_WIDTH = 2

-- unicode-segmentation loads its word and sentence data with its grapheme data, so it loads on the first call here,
-- not when this package does.
local segmentation: Segmentation? = nil

const function graphemes(text: string): { read { read segment: string, read index: number } }
	width.checkUtf8(text)
	const loaded = segmentation
	if loaded then
		return loaded.graphemes(text)
	end
	const loaded = require("@unicode-segmentation")
	segmentation = loaded
	return loaded.graphemes(text)
end

@native
const function clusterWidth(text: string, first: number, last: number, cjk: boolean): number
	return math.clamp(width.rangeWidth(text, first, last, cjk), 0, MAX_CLUSTER_WIDTH)
end

--- The sum of the widths of the text's grapheme clusters.
@native
const function totalWidth(text: string, cjk: boolean): number
	local total = 0
	for _, cluster in graphemes(text) do
		total += clusterWidth(text, cluster.index, cluster.index + #cluster.segment - 1, cjk)
	end
	return total
end

--- The text's grapheme clusters, each with its width.
@native
const function clusters(text: string, cjk: boolean): { ClusterSegment }
	const segments = graphemes(text)
	const result = table.create<<ClusterSegment>>(#segments)
	for position, cluster in segments do
		const index = cluster.index
		result[position] = {
			segment = cluster.segment,
			index = index,
			width = clusterWidth(text, index, index + #cluster.segment - 1, cjk),
		}
	end
	return result
end

return table.freeze({
	totalWidth = totalWidth,
	clusters = clusters,
})

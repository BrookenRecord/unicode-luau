--- A grapheme cluster and the columns it takes.
export type ClusterSegment = {
	--- The cluster's text.
	segment: string,
	--- The 1-based byte offset of the cluster in the text.
	index: number,
	--- 0, 1 or 2.
	width: number,
}

return nil

export type Range = {
	from: number,
	to: number,
	category: number,
}

export type Segment = {
	segment: string,
	index: number,
}

export type WordSegment = {
	segment: string,
	index: number,
	isWordLike: boolean,
}

export type SentenceSegment = Segment
export type GraphemeSegment = Segment

return nil

--- A line break opportunity. The next line may start at `index`, a 1-based byte offset in the text.
export type LineBreak = {
	index: number,
	--- True when the line must end here: after a hard line break (BK, CR, LF, NL), and at the end of the text.
	isMandatory: boolean,
}

--- The text between two line break opportunities. `index` is the 1-based byte offset of its start.
export type LineSegment = {
	segment: string,
	index: number,
	--- True when the break after this segment is mandatory.
	isMandatory: boolean,
}

return nil

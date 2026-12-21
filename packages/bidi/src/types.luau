--- The direction of a paragraph: left to right, right to left, or `"auto"` to take it from the first strong character
--- (rules P2 and P3), which is left to right when there is none.
export type Direction = "ltr" | "rtl" | "auto"

--- A paragraph of the text: from the 1-based byte offset `index` to `finish`, the last byte of its paragraph separator
--- if it has one. `level` is its embedding level: 0 for left to right, 1 for right to left.
export type Paragraph = {
	read index: number,
	read finish: number,
	read level: number,
}

--- Characters that are displayed together, from the byte offset `index` to `finish`, both inclusive. They read right to
--- left when `level` is odd.
export type VisualRun = {
	index: number,
	finish: number,
	level: number,
}

--- The result of `analyze`: the text, its paragraphs, and the resolved levels that the other functions read.
export type BidiInfo = {
	read text: string,
	read paragraphs: { read Paragraph },
}

--- What `analyze` keeps for each `BidiInfo`. Character `n` (1-based) is at offset `n - 1` of each buffer.
export type State = {
	text: string,
	--- The number of characters.
	count: number,
	--- u32: the byte offset where each character starts.
	offsets: buffer,
	--- u8: each character's Bidi_Class.
	classes: buffer,
	--- u8: each character's level after rule I2, before the rules that depend on lines.
	levels: buffer,
	--- The first and last character of each paragraph, and its level.
	paragraphFirst: { number },
	paragraphLast: { number },
	paragraphLevel: { number },
}

return nil

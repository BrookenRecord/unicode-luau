const analyze = require("@self/analyze")
const lines = require("@self/lines")
const types = require("@self/types")

export type Direction = types.Direction
export type Paragraph = types.Paragraph
export type VisualRun = types.VisualRun
export type BidiInfo = types.BidiInfo

--- The state behind each `BidiInfo`. Weak keys, so that it goes when the info does.
const states: { [BidiInfo]: types.State } = {}
setmetatable(states, { __mode = "k" })

const function stateOf(info: BidiInfo): types.State
	const state = states[info]
	if state then
		return state
	end
	error("expected a BidiInfo from bidi.analyze", 0)
end

const api = {}

--- Resolves the embedding levels of the text, by every rule of UAX #9 that does not depend on lines. `direction` is
--- the direction of each paragraph, `"auto"` by default: from its first strong character, and left to right if it has
--- none. Errors on invalid UTF-8.
function api.analyze(text: string, direction: Direction?): BidiInfo
	const resolvedDirection: Direction = direction or "auto"
	if resolvedDirection ~= "ltr" and resolvedDirection ~= "rtl" and resolvedDirection ~= "auto" then
		error(`direction must be "ltr", "rtl" or "auto"; got {tostring(direction)}`, 2)
	end
	const state = analyze.analyze(text, resolvedDirection)

	const paragraphs = table.create<<Paragraph>>(#state.paragraphFirst)
	for position, first in state.paragraphFirst do
		const last = state.paragraphLast[position]
		paragraphs[position] = table.freeze({
			index = buffer.readu32(state.offsets, (first - 1) * 4),
			finish = if last == state.count then #text else buffer.readu32(state.offsets, last * 4) - 1,
			level = state.paragraphLevel[position],
		})
	end

	const info: BidiInfo = table.freeze({ text = text, paragraphs = table.freeze(paragraphs) })
	states[info] = state
	return info
end

--- The embedding level of the character that holds byte `index`, before the rules that depend on lines. Odd levels
--- are right to left.
function api.levelAt(info: BidiInfo, index: number): number
	return lines.levelAt(stateOf(info), index)
end

--- The line from byte `from` to byte `to`, both inclusive, as runs of characters from left to right. The characters of
--- a run with an odd level read right to left. A line lies inside one paragraph; `to = from - 1` is an empty line.
function api.visualRuns(info: BidiInfo, from: number, to: number): { VisualRun }
	return lines.visualRuns(stateOf(info), from, to)
end

--- The byte offset of each character of the line from byte `from` to byte `to`, from left to right. Explicit
--- formatting characters and other characters that rule X9 removes are left out.
function api.visualOrder(info: BidiInfo, from: number, to: number): { number }
	return lines.visualOrder(stateOf(info), from, to)
end

--- The direction of the first paragraph of the text from its first strong character (rules P2 and P3), or nil when
--- it has none.
function api.baseDirection(text: string): ("ltr" | "rtl")?
	return analyze.baseDirection(text)
end

--- The Bidi_Class of a code point. Compare it with `BidiClass`.
function api.bidiClass(codepoint: number): number
	return analyze.bidiClass(codepoint)
end

--- The Bidi_Mirroring_Glyph of a code point: the character to display in its place in right-to-left text (rule L4),
--- or nil when it has none.
function api.mirror(codepoint: number): number?
	return analyze.mirror[codepoint]
end

--- The Bidi_Class values, by their short value names: `BidiClass.L`, `BidiClass.AL` and so on.
api.BidiClass = analyze.classes

return table.freeze(api)

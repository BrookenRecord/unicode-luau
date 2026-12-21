const linebreak = require("@self/linebreak")
const types = require("@self/types")

export type LineBreak = types.LineBreak
export type LineSegment = types.LineSegment

const api = {}

--- Every line break opportunity in the text, in order. Each gives the 1-based byte offset where the next line may
--- start; the last is `#input + 1`. The empty string has none.
function api.breaks(input: string): { LineBreak }
	return linebreak.breaks(input)
end

--- The text between line break opportunities, each with the offset of its start and whether the break after it is
--- mandatory.
function api.segments(input: string): { LineSegment }
	return linebreak.segments(input)
end

--- The text between line break opportunities, as strings.
function api.split(input: string): { string }
	return linebreak.split(input)
end

--- The Line_Break class of a code point, before LB1 resolves it. Compare it with `LineBreakClass`.
function api.lineBreakClass(codepoint: number): number
	return linebreak.lineBreakClass(codepoint)
end

--- The Line_Break classes, by their short value names: `LineBreakClass.AL`, `LineBreakClass.SA` and so on.
api.LineBreakClass = linebreak.classes

return table.freeze(api)

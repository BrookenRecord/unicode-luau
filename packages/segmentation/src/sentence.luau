--!optimize 2

const core = require("./core")
const sentenceData = require("./generated/sentence-data")
const types = require("./types")

type Segment = types.SentenceSegment

const categories = sentenceData.categories

const SC_ATERM = categories.ATerm
const SC_CR = categories.CR
const SC_CLOSE = categories.Close
const SC_EXTEND = categories.Extend
const SC_FORMAT = categories.Format
const SC_LF = categories.LF
const SC_LOWER = categories.Lower
const SC_NUMERIC = categories.Numeric
const SC_OLETTER = categories.OLetter
const SC_SCONTINUE = categories.SContinue
const SC_STERM = categories.STerm
const SC_SEP = categories.Sep
const SC_SP = categories.Sp
const SC_UPPER = categories.Upper

const STATE_SOT = 0
const STATE_EOT = 1
const STATE_OTHER = 2
const STATE_CR = 3
const STATE_LF = 4
const STATE_SEP = 5
const STATE_ATERM = 6
const STATE_UPPERLOWER = 7
const STATE_CLOSEPLUS = 8
const STATE_SPPLUS = 9
const STATE_STERM = 10

type State = { number }

@native
const function nextByteIndex(input: string, index: number): number
	const nextIndex = utf8.offset(input, 2, index)
	if nextIndex == nil then
		return #input + 1
	end
	return nextIndex
end

@native
const function stateNext(state: State, category: number): State
	if state[4] == STATE_CLOSEPLUS and category == SC_CLOSE then
		return state
	end

	if state[4] == STATE_SPPLUS and category == SC_SP then
		return state
	end

	local nextPart = STATE_OTHER
	if category == SC_CR then
		nextPart = STATE_CR
	elseif category == SC_LF then
		nextPart = STATE_LF
	elseif category == SC_SEP then
		nextPart = STATE_SEP
	elseif category == SC_ATERM then
		nextPart = STATE_ATERM
	elseif category == SC_UPPER or category == SC_LOWER then
		nextPart = STATE_UPPERLOWER
	elseif category == SC_CLOSE then
		nextPart = STATE_CLOSEPLUS
	elseif category == SC_SP then
		nextPart = STATE_SPPLUS
	elseif category == SC_STERM then
		nextPart = STATE_STERM
	end

	return {
		state[2],
		state[3],
		state[4],
		nextPart,
	}
end

@native
const function stateEnd(state: State): State
	return { state[2], state[3], state[4], STATE_EOT }
end

@native
const function stateMatch1(state: State, part: number): boolean
	return state[4] == part
end

@native
const function stateMatch2(state: State, part1: number, part2: number): boolean
	return state[3] == part1 and state[4] == part2
end

--- Whether the state is ATerm Close* Sp*, the left side of SB8.
@native
const function matchSB8Before(state: State): boolean
	local index = state[4] == STATE_SPPLUS and 3 or 4
	if state[index] == STATE_CLOSEPLUS then
		index -= 1
	end
	return state[index] == STATE_ATERM
end

--- The right side of SB8, ( ¬(OLetter | Upper | Lower | ParaSep | SATerm) )* Lower: the index of the first character
--- from `index` on that is one of these, or the index after the text, and whether that character is Lower.
@native
const function lookAheadSB8(input: string, index: number): (number, boolean)
	local position = index
	while position <= #input do
		const category = core.lookupSentenceCategory(utf8.codepoint(input, position))
		if category == SC_LOWER then
			return position, true
		elseif
			category == SC_OLETTER
			or category == SC_UPPER
			or category == SC_SEP
			or category == SC_CR
			or category == SC_LF
			or category == SC_STERM
			or category == SC_ATERM
		then
			return position, false
		end
		position = nextByteIndex(input, position)
	end
	return position, false
end

@native
const function matchSB8a(state: State): boolean
	local index = state[4] == STATE_SPPLUS and 3 or 4
	if state[index] == STATE_CLOSEPLUS then
		index -= 1
	end

	return state[index] == STATE_STERM or state[index] == STATE_ATERM
end

@native
const function matchSB9(state: State): boolean
	const index = state[4] == STATE_CLOSEPLUS and 3 or 4
	return state[index] == STATE_STERM or state[index] == STATE_ATERM
end

@native
const function matchSB11(state: State): boolean
	local index: number
	if state[4] == STATE_SEP or state[4] == STATE_CR or state[4] == STATE_LF then
		index = 3
	else
		index = 4
	end

	if state[index] == STATE_SPPLUS then
		index -= 1
	end

	if state[index] == STATE_CLOSEPLUS then
		index -= 1
	end

	return state[index] == STATE_STERM or state[index] == STATE_ATERM
end

--- Segments text into sentence boundary segments with byte offsets.
@native
const function segment(input: string): { Segment }
	if input == "" then
		return {}
	end

	const breaks = {}
	local state: State = { STATE_SOT, STATE_SOT, STATE_SOT, STATE_SOT }
	local lastByte = 1
	local lookAheadEnd = 0
	local isLowerAhead = false

	for byteIndex, codepoint in utf8.codes(input) do
		const positionBefore = byteIndex
		const stateBefore = state
		const category = core.lookupSentenceCategory(codepoint)

		state = stateNext(state, category)

		local boundary = false
		local revertState = false

		repeat
			if stateMatch1(stateBefore, STATE_SOT) then
				boundary = true
				break
			end

			-- SB3: CR × LF
			if category == SC_LF and stateMatch1(stateBefore, STATE_CR) then
				break
			end

			-- SB4: Break after separators.
			if
				stateMatch1(stateBefore, STATE_SEP)
				or stateMatch1(stateBefore, STATE_CR)
				or stateMatch1(stateBefore, STATE_LF)
			then
				boundary = true
				break
			end

			-- SB5: Ignore Extend/Format.
			if category == SC_EXTEND or category == SC_FORMAT then
				revertState = true
				break
			end

			-- SB6: ATerm × Numeric.
			if category == SC_NUMERIC and stateMatch1(stateBefore, STATE_ATERM) then
				break
			end

			-- SB7: (Upper|Lower) ATerm × Upper.
			if category == SC_UPPER and stateMatch2(stateBefore, STATE_UPPERLOWER, STATE_ATERM) then
				break
			end

			-- SB8: ATerm Close* Sp* × Lower with lookahead.
			if matchSB8Before(stateBefore) then
				-- A look ahead from anywhere before the character that decided the last one ends there too.
				if positionBefore > lookAheadEnd then
					lookAheadEnd, isLowerAhead = lookAheadSB8(input, positionBefore)
				end
				if isLowerAhead then
					break
				end
			end

			-- SB8a: SATerm Close* Sp* × (SContinue | SATerm).
			if
				(category == SC_SCONTINUE or category == SC_STERM or category == SC_ATERM)
				and matchSB8a(stateBefore)
			then
				break
			end

			-- SB9: SATerm Close* × (Close | Sp | Sep | CR | LF).
			if
				(
					category == SC_CLOSE
					or category == SC_SP
					or category == SC_SEP
					or category == SC_CR
					or category == SC_LF
				) and matchSB9(stateBefore)
			then
				break
			end

			-- SB10: SATerm Close* Sp* × (Sp | Sep | CR | LF).
			if
				(category == SC_SP or category == SC_SEP or category == SC_CR or category == SC_LF)
				and matchSB8a(stateBefore)
			then
				break
			end

			-- SB11: SATerm Close* Sp* Sep? ÷
			if matchSB11(stateBefore) then
				boundary = true
			end
		until true

		if revertState then
			state = stateBefore
		end

		if boundary then
			table.insert(breaks, positionBefore)
		end

		lastByte = nextByteIndex(input, byteIndex)
	end

	if not stateMatch1(state, STATE_SOT) and not stateMatch1(state, STATE_EOT) then
		state = stateEnd(state)
		table.insert(breaks, lastByte)
	end

	if #breaks < 2 then
		return {}
	end

	const segments = table.create<<Segment>>(#breaks - 1)
	for index = 1, #breaks - 1 do
		const startIndex = breaks[index]
		const endIndex = breaks[index + 1] - 1
		segments[index] = {
			segment = string.sub(input, startIndex, endIndex),
			index = startIndex,
		}
	end

	return segments
end

--- Splits text into sentence boundary strings.
const function split(input: string): { string }
	const segments = segment(input)
	const output = table.create<<string>>(#segments)

	for index, entry in segments do
		output[index] = entry.segment
	end

	return output
end

--- Counts the number of sentence boundary segments.
const function count(input: string): number
	const segments = segment(input)
	return #segments
end

return table.freeze({
	sentenceSegments = segment,
	splitSentences = split,
	countSentences = count,
})

--!optimize 2

--- The rules of UAX #9 that depend on lines: L1 resets the levels of separators and trailing whitespace, and L2
--- reorders the line into visual order. A line is a range of bytes inside one paragraph.

const analyze = require("./analyze")
const types = require("./types")

type State = types.State
type VisualRun = types.VisualRun

const classes = analyze.classes
const B = classes.B
const FSI = classes.FSI
const LRI = classes.LRI
const PDI = classes.PDI
const RLI = classes.RLI
const S = classes.S
const WS = classes.WS

--- L1: whitespace, isolate formatting characters, and the characters X9 removes, which section 5.2 of UAX #9 treats
--- as whitespace here.
const RESET_BEFORE_SEPARATOR = bit32.bor(
	analyze.REMOVED_BY_X9,
	bit32.lshift(1, WS),
	bit32.lshift(1, FSI),
	bit32.lshift(1, LRI),
	bit32.lshift(1, RLI),
	bit32.lshift(1, PDI)
)

-- The level runs of the last line, in logical order and then in visual order. Reused by every call; nothing yields
-- between filling and reading them.
const runFirst: { number } = {}
const runLast: { number } = {}
const runLevel: { number } = {}
const order: { number } = {}

--- The character that holds byte `index`.
@native
const function characterAt(state: State, index: number): number
	const offsets = state.offsets
	local low = 1
	local high = state.count
	while low < high do
		const mid = (low + high + 1) // 2
		if buffer.readu32(offsets, (mid - 1) * 4) <= index then
			low = mid
		else
			high = mid - 1
		end
	end
	return low
end

--- The paragraph that holds character `character`.
const function paragraphAt(state: State, character: number): number
	const last = state.paragraphLast
	local low = 1
	local high = #last
	while low < high do
		const mid = (low + high) // 2
		if last[mid] < character then
			low = mid + 1
		else
			high = mid
		end
	end
	return low
end

const function checkIndex(state: State, index: number, name: string)
	if index ~= index // 1 or index < 1 or index > #state.text then
		error(`{name} must be a byte offset in the text, from 1 to {#state.text}; got {index}`, 0)
	end
end

--- The level of the character at byte `index`, before L1.
const function levelAt(state: State, index: number): number
	checkIndex(state, index, "index")
	return buffer.readu8(state.levels, characterAt(state, index) - 1)
end

--- L1 and L2 for the line from byte `from` to byte `to`. Fills the run arrays, and returns how many runs there are, or
--- 0 for an empty line.
@native
const function reorder(state: State, from: number, to: number): number
	if to == from - 1 then
		return 0
	end
	checkIndex(state, from, "from")
	checkIndex(state, to, "to")
	if to < from then
		error(`to ({to}) must not be less than from ({from}) - 1`, 0)
	end

	const first = characterAt(state, from)
	const last = characterAt(state, to)
	const paragraph = paragraphAt(state, first)
	if last > state.paragraphLast[paragraph] then
		error(`the line from {from} to {to} is in more than one paragraph`, 0)
	end
	const paragraphLevel = state.paragraphLevel[paragraph]
	const levels = state.levels
	const lineClasses = state.classes

	-- L1, from the end of the line back: separators, and whitespace before them or at the end of the line, take the
	-- paragraph level. Runs are collected backwards, then turned around.
	local runs = 0
	local reset = true
	for character = last, first, -1 do
		const class = buffer.readu8(lineClasses, character - 1)
		local level = buffer.readu8(levels, character - 1)
		if class == S or class == B then
			reset = true
			level = paragraphLevel
		elseif reset and bit32.btest(RESET_BEFORE_SEPARATOR, bit32.lshift(1, class)) then
			level = paragraphLevel
		else
			reset = false
		end

		if runs > 0 and runLevel[runs] == level then
			runFirst[runs] = character
		else
			runs += 1
			runFirst[runs] = character
			runLast[runs] = character
			runLevel[runs] = level
		end
	end

	local highest = 0
	local lowestOdd = math.huge
	for run = 1, runs do
		order[run] = runs - run + 1
		const level = runLevel[run]
		highest = math.max(highest, level)
		if level % 2 == 1 then
			lowestOdd = math.min(lowestOdd, level)
		end
	end

	-- L2: from the highest level down to the lowest odd level, reverse each sequence of runs at that level or higher.
	for level = highest, lowestOdd, -1 do
		local run = 1
		while run <= runs do
			if runLevel[order[run]] < level then
				run += 1
				continue
			end
			local finish = run
			while finish < runs and runLevel[order[finish + 1]] >= level do
				finish += 1
			end
			local low = run
			local high = finish
			while low < high do
				order[low], order[high] = order[high], order[low]
				low += 1
				high -= 1
			end
			run = finish + 1
		end
	end

	return runs
end

--- The byte after character `character`.
const function endOf(state: State, character: number): number
	if character == state.count then
		return #state.text + 1
	end
	return buffer.readu32(state.offsets, character * 4)
end

--- The runs of the line from byte `from` to byte `to`, both inclusive, from left to right.
const function visualRuns(state: State, from: number, to: number): { VisualRun }
	const runs = reorder(state, from, to)
	const result = table.create<<VisualRun>>(runs)
	const offsets = state.offsets
	for position = 1, runs do
		const run = order[position]
		result[position] = {
			index = buffer.readu32(offsets, (runFirst[run] - 1) * 4),
			finish = endOf(state, runLast[run]) - 1,
			level = runLevel[run],
		}
	end
	return result
end

--- The byte offset of each character of the line from byte `from` to byte `to`, from left to right, without the
--- characters X9 removes.
@native
const function visualOrder(state: State, from: number, to: number): { number }
	const runs = reorder(state, from, to)
	const result: { number } = {}
	const offsets = state.offsets
	const lineClasses = state.classes
	const removed = analyze.REMOVED_BY_X9
	for position = 1, runs do
		const run = order[position]
		const first = runFirst[run]
		const last = runLast[run]
		const rightToLeft = runLevel[run] % 2 == 1
		for step = 0, last - first do
			const character = if rightToLeft then last - step else first + step
			if not bit32.btest(removed, bit32.lshift(1, buffer.readu8(lineClasses, character - 1))) then
				table.insert(result, buffer.readu32(offsets, (character - 1) * 4))
			end
		end
	end
	return result
end

return table.freeze({
	levelAt = levelAt,
	visualRuns = visualRuns,
	visualOrder = visualOrder,
})

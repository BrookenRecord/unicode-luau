--!optimize 2

--- The rules of UAX #9 that do not depend on lines: P1 to P3 find the paragraphs and their levels, X1 to X10 apply the
--- explicit formatting characters and split each paragraph into isolating run sequences, and W1 to I2 resolve each
--- sequence's character types into levels.
---
--- Characters that X9 removes stay in place. The rules from X10 on walk the other characters, so they never see them,
--- and each takes the level of the character before it at the end.

const bidiData = require("./generated/bidi-data")
const types = require("./types")
const unicodeCore = require("@unicode-core")

type Direction = types.Direction
type State = types.State

-- The table format is unicode-core's. The constants are repeated as literals so that Luau folds them into the code.
const BYTES_PER_RANGE = 8
const CODEPOINT_MASK = 0x1FFFFF
const CATEGORY_SHIFT = 21

const rangeTable = unicodeCore.rangeTable
assert(BYTES_PER_RANGE == rangeTable.BYTES_PER_RANGE, "unicode-core packs range tables differently")
assert(CODEPOINT_MASK == rangeTable.CODEPOINT_MASK, "unicode-core packs range tables differently")
assert(CATEGORY_SHIFT == rangeTable.CATEGORY_SHIFT, "unicode-core packs range tables differently")

const RANGES = bidiData.rangeData
const ASCII = bidiData.asciiData
const CLASS_MASK = bidiData.CLASS_MASK
const OPEN_BRACKET = bidiData.flags.OPEN_BRACKET
const CLOSE_BRACKET = bidiData.flags.CLOSE_BRACKET
const PAIRED_BRACKET = bidiData.pairedBracket
const CANONICAL_BRACKET = bidiData.canonicalBracket

const classes = bidiData.classes
const AL = classes.AL
const AN = classes.AN
const B = classes.B
const BN = classes.BN
const CS = classes.CS
const EN = classes.EN
const ES = classes.ES
const ET = classes.ET
const FSI = classes.FSI
const L = classes.L
const LRE = classes.LRE
const LRI = classes.LRI
const LRO = classes.LRO
const NSM = classes.NSM
const ON = classes.ON
const PDF = classes.PDF
const PDI = classes.PDI
const R = classes.R
const RLE = classes.RLE
const RLI = classes.RLI
const RLO = classes.RLO
const S = classes.S
const WS = classes.WS

const CR = 0x000D
const LF = 0x000A

--- No class: no strong type found, or no directional override.
const NONE = -1

--- BD2: the deepest embedding level that explicit formatting characters can reach.
const MAX_DEPTH = 125
--- BD16: the size of the stack of opening brackets.
const MAX_OPEN_BRACKETS = 63

--- Sets of classes, as bit masks: `bit32.btest(set, bit32.lshift(1, class))`.
const function setOf(...: number): number
	local result = 0
	for _, class in { ... } do
		result = bit32.bor(result, bit32.lshift(1, class))
	end
	return result
end

--- X9: the characters that the rules from X10 on ignore.
const REMOVED_BY_X9 = setOf(RLE, LRE, RLO, LRO, PDF, BN)
const ISOLATE_INITIATOR = setOf(LRI, RLI, FSI)
--- W1: what an NSM after these becomes ON.
const ISOLATE_CONTROL = setOf(LRI, RLI, FSI, PDI)
--- BD1 and N1: neutral and isolate formatting characters.
const NEUTRAL = setOf(B, S, WS, ON, LRI, RLI, FSI, PDI)
--- Without any of these, every level of a left-to-right paragraph is 0: W7 turns each EN into L.
const NEEDS_RESOLVING = setOf(R, AL, AN, RLE, LRE, RLO, LRO, PDF, LRI, RLI, FSI, PDI)

@native
const function isIn(set: number, class: number): boolean
	return bit32.btest(set, bit32.lshift(1, class))
end

--- A copy of `rangeTable.lookupCategoryWithAscii`. Luau inlines functions only within a module.
--- `tests/lookup.test.luau` checks that the copy agrees with unicode-core for every code point.
@native
const function lookup(codepoint: number): number
	if codepoint < 128 then
		return buffer.readu8(ASCII, codepoint)
	end

	local low = 0
	local high = buffer.len(RANGES) // BYTES_PER_RANGE - 1
	while low <= high do
		const mid = (low + high) // 2
		const offset = mid * BYTES_PER_RANGE
		const toAndCategory = buffer.readu32(RANGES, offset + 4)
		if codepoint < buffer.readu32(RANGES, offset) then
			high = mid - 1
		elseif codepoint > bit32.band(toAndCategory, CODEPOINT_MASK) then
			low = mid + 1
		else
			return bit32.rshift(toAndCategory, CATEGORY_SHIFT)
		end
	end

	return 0
end

-- The working state of the last analysis, indexed by character. It is reused by every call, so that a call allocates
-- little besides its result; in exchange it keeps the size of the longest text so far. Nothing yields between filling
-- and reading it.
const codepoints: { number } = {}
const starts: { number } = {}
--- The value from the data: the class and the bracket flags.
const values: { number } = {}
--- The class from the data.
const original: { number } = {}
--- The class as the rules change it.
const current: { number } = {}
const levels: { number } = {}
--- BD9: the matching PDI of each isolate initiator, or 0. Set only for isolate initiators.
const matchingPdi: { number } = {}

-- X1 to X8: the directional status stack.
const stackLevel: { number } = {}
const stackOverride: { number } = {}
const stackIsolate: { boolean } = {}

-- X10: the characters of a paragraph that X9 keeps, its level runs as ranges of `kept`, and the isolating run sequence
-- being resolved.
const kept: { number } = {}
const runFrom: { number } = {}
const runTo: { number } = {}
--- The explicit level of each run. Resolving a sequence changes the levels of its characters, and the sos and eos of
--- later sequences must read the levels from before.
const runLevel: { number } = {}
const runUsed: { boolean } = {}
--- The level run that starts with a character, by character. Stale entries are checked against `runFrom`.
const runStartingAt: { number } = {}
const sequence: { number } = {}

-- N0: open brackets, and the bracket pairs found, as positions in `sequence`.
const openerClose: { number } = {}
const openerPosition: { number } = {}
const pairOpen: { number } = {}
const pairClose: { number } = {}

@native
const function nextOdd(level: number): number
	return if level % 2 == 0 then level + 1 else level + 2
end

@native
const function nextEven(level: number): number
	return if level % 2 == 0 then level + 2 else level + 1
end

--- P2 and P3: the class of the first L, R or AL from `first` to `last`, skipping each isolate initiator up to its
--- matching PDI, as L or R; NONE if there is none.
@native
const function firstStrong(first: number, last: number): number
	local depth = 0
	for index = first, last do
		const class = original[index]
		if isIn(ISOLATE_INITIATOR, class) then
			depth += 1
		elseif class == PDI then
			if depth > 0 then
				depth -= 1
			end
		elseif depth == 0 then
			if class == L then
				return L
			elseif class == R or class == AL then
				return R
			end
		end
	end
	return NONE
end

--- BD9: pairs each PDI with the nearest isolate initiator before it that is not yet paired, within the paragraph.
@native
const function matchIsolates(first: number, last: number)
	-- `sequence` serves as the stack of open isolate initiators.
	local open = 0
	for index = first, last do
		const class = original[index]
		if isIn(ISOLATE_INITIATOR, class) then
			matchingPdi[index] = 0
			open += 1
			sequence[open] = index
		elseif class == PDI and open > 0 then
			matchingPdi[sequence[open]] = index
			open -= 1
		end
	end
end

--- X5c: P2 and P3 for the text between an FSI and its matching PDI, or the end of the paragraph. It jumps over the
--- isolates inside. So each character is read only for the innermost isolate around it, however deep they are nested.
@native
const function isolateDirection(initiator: number, last: number): number
	local index = initiator + 1
	while index <= last do
		const class = original[index]
		if class == L then
			return L
		elseif class == R or class == AL then
			return R
		elseif class == PDI then
			return NONE
		elseif isIn(ISOLATE_INITIATOR, class) then
			index = matchingPdi[index]
			if index == 0 then
				return NONE
			end
		end
		index += 1
	end
	return NONE
end

--- X1 to X8: the explicit level of each character, and the class that a directional override gives it.
@native
const function explicitLevels(first: number, last: number, paragraphLevel: number)
	local depth = 1
	stackLevel[1] = paragraphLevel
	stackOverride[1] = NONE
	stackIsolate[1] = false
	local overflowIsolates = 0
	local overflowEmbeddings = 0
	local validIsolates = 0

	for index = first, last do
		const class = original[index]
		const level = stackLevel[depth]
		const override = stackOverride[depth]

		if class == RLE or class == LRE or class == RLO or class == LRO then
			-- X2 to X5.
			const newLevel = if class == RLE or class == RLO then nextOdd(level) else nextEven(level)
			if newLevel <= MAX_DEPTH and overflowIsolates == 0 and overflowEmbeddings == 0 then
				depth += 1
				stackLevel[depth] = newLevel
				stackOverride[depth] = if class == RLO then R elseif class == LRO then L else NONE
				stackIsolate[depth] = false
			elseif overflowIsolates == 0 then
				overflowEmbeddings += 1
			end
			levels[index] = level
		elseif isIn(ISOLATE_INITIATOR, class) then
			-- X5a to X5c.
			levels[index] = level
			if override ~= NONE then
				current[index] = override
			end
			const rightToLeft = if class == FSI then isolateDirection(index, last) == R else class == RLI
			const newLevel = if rightToLeft then nextOdd(level) else nextEven(level)
			if newLevel <= MAX_DEPTH and overflowIsolates == 0 and overflowEmbeddings == 0 then
				validIsolates += 1
				depth += 1
				stackLevel[depth] = newLevel
				stackOverride[depth] = NONE
				stackIsolate[depth] = true
			else
				overflowIsolates += 1
			end
		elseif class == PDI then
			-- X6a.
			if overflowIsolates > 0 then
				overflowIsolates -= 1
			elseif validIsolates > 0 then
				overflowEmbeddings = 0
				while not stackIsolate[depth] do
					depth -= 1
				end
				depth -= 1
				validIsolates -= 1
			end
			levels[index] = stackLevel[depth]
			if stackOverride[depth] ~= NONE then
				current[index] = stackOverride[depth]
			end
		elseif class == PDF then
			-- X7.
			if overflowIsolates == 0 then
				if overflowEmbeddings > 0 then
					overflowEmbeddings -= 1
				elseif not stackIsolate[depth] and depth >= 2 then
					depth -= 1
				end
			end
			levels[index] = level
		elseif class == B then
			-- X8: a paragraph separator ends every embedding, override and isolate.
			levels[index] = paragraphLevel
		else
			-- X6. BN is removed by X9, so the override does not matter for it.
			levels[index] = level
			if override ~= NONE and class ~= BN then
				current[index] = override
			end
		end
	end
end

--- The strong direction that N0 and N1 read: L, or R for R, EN and AN; NONE for any other class.
@native
const function strongDirection(class: number): number
	if class == L then
		return L
	elseif class == R or class == EN or class == AN then
		return R
	end
	return NONE
end

--- N0: a bracket takes the direction its pair resolves to, and so do the characters after it that were NSM before W1.
@native
const function setBracket(position: number, length: number, resolved: number)
	current[sequence[position]] = resolved
	for after = position + 1, length do
		const index = sequence[after]
		if original[index] ~= NSM then
			break
		end
		current[index] = resolved
	end
end

--- BD16 and N0 for the sequence of `length` characters, whose embedding direction is `embedding`.
@native
const function resolveBrackets(length: number, startOfSequence: number, embedding: number)
	local open = 0
	local pairs = 0
	for position = 1, length do
		const index = sequence[position]
		if current[index] ~= ON then
			continue
		end
		const value = values[index]
		if bit32.btest(value, OPEN_BRACKET) then
			if open == MAX_OPEN_BRACKETS then
				-- BD16 returns an empty list then, without the pairs found so far.
				pairs = 0
				break
			end
			open += 1
			const closing = PAIRED_BRACKET[codepoints[index]]
			openerClose[open] = CANONICAL_BRACKET[closing] or closing
			openerPosition[open] = position
		elseif bit32.btest(value, CLOSE_BRACKET) then
			const codepoint = codepoints[index]
			const closing = CANONICAL_BRACKET[codepoint] or codepoint
			for opener = open, 1, -1 do
				if openerClose[opener] == closing then
					-- Keep the pairs sorted by their opening bracket.
					pairs += 1
					local slot = pairs
					const opening = openerPosition[opener]
					while slot > 1 and pairOpen[slot - 1] > opening do
						pairOpen[slot] = pairOpen[slot - 1]
						pairClose[slot] = pairClose[slot - 1]
						slot -= 1
					end
					pairOpen[slot] = opening
					pairClose[slot] = position
					open = opener - 1
					break
				end
			end
		end
	end

	for pair = 1, pairs do
		const opening = pairOpen[pair]
		const closing = pairClose[pair]

		-- N0 b and c: a strong type inside the pair.
		local inside = NONE
		for position = opening + 1, closing - 1 do
			const direction = strongDirection(current[sequence[position]])
			if direction == embedding then
				inside = embedding
				break
			elseif direction ~= NONE then
				inside = direction
			end
		end
		if inside == NONE then
			-- N0 d: the pair is left to N1 and N2.
			continue
		end

		local resolved = embedding
		if inside ~= embedding then
			-- N0 c: only the opposite direction inside. It wins if the context before the pair has it too.
			local context = startOfSequence
			for position = opening - 1, 1, -1 do
				const direction = strongDirection(current[sequence[position]])
				if direction ~= NONE then
					context = direction
					break
				end
			end
			if context == inside then
				resolved = inside
			end
		end

		setBracket(opening, length, resolved)
		setBracket(closing, length, resolved)
	end
end

--- W1 to I2 for the isolating run sequence in `sequence`.
@native
const function resolveSequence(length: number, level: number, startOfSequence: number, endOfSequence: number)
	-- W1: NSM takes the type of the character before it, or ON after an isolate initiator or PDI.
	local previous = startOfSequence
	for position = 1, length do
		const index = sequence[position]
		if current[index] == NSM then
			current[index] = if isIn(ISOLATE_CONTROL, previous) then ON else previous
		end
		previous = current[index]
	end

	-- W2: EN after AL, with only weak types between, is AN. W3: AL is R.
	local strong = startOfSequence
	for position = 1, length do
		const index = sequence[position]
		const class = current[index]
		if class == L or class == R then
			strong = class
		elseif class == AL then
			strong = AL
			current[index] = R
		elseif class == EN and strong == AL then
			current[index] = AN
		end
	end

	-- W4: a single ES between two EN is EN, and a single CS between two numbers of the same type is that type.
	for position = 2, length - 1 do
		const index = sequence[position]
		const class = current[index]
		if class == ES or class == CS then
			const before = current[sequence[position - 1]]
			if before == current[sequence[position + 1]] then
				if before == EN or (before == AN and class == CS) then
					current[index] = before
				end
			end
		end
	end

	-- W5: a sequence of ET next to an EN is EN. W6: other separators and terminators are ON.
	local position = 1
	while position <= length do
		const class = current[sequence[position]]
		if class == ET then
			local last = position
			while last < length and current[sequence[last + 1]] == ET do
				last += 1
			end
			const nextToNumber = (position > 1 and current[sequence[position - 1]] == EN)
				or (last < length and current[sequence[last + 1]] == EN)
			for each = position, last do
				current[sequence[each]] = if nextToNumber then EN else ON
			end
			position = last + 1
		else
			if class == ES or class == CS then
				current[sequence[position]] = ON
			end
			position += 1
		end
	end

	-- W7: EN after L, with only weak types between, is L.
	strong = startOfSequence
	for each = 1, length do
		const index = sequence[each]
		const class = current[index]
		if class == L or class == R then
			strong = class
		elseif class == EN and strong == L then
			current[index] = L
		end
	end

	const embedding = if level % 2 == 0 then L else R
	resolveBrackets(length, startOfSequence, embedding)

	-- N1: neutrals between two characters of the same direction take it. N2: other neutrals take the embedding
	-- direction.
	position = 1
	while position <= length do
		if not isIn(NEUTRAL, current[sequence[position]]) then
			position += 1
			continue
		end
		local last = position
		while last < length and isIn(NEUTRAL, current[sequence[last + 1]]) do
			last += 1
		end
		const before = if position == 1 then startOfSequence else strongDirection(current[sequence[position - 1]])
		const after = if last == length then endOfSequence else strongDirection(current[sequence[last + 1]])
		const resolved = if before == after and before ~= NONE then before else embedding
		for each = position, last do
			current[sequence[each]] = resolved
		end
		position = last + 1
	end

	-- I1 and I2.
	const odd = level % 2 == 1
	for each = 1, length do
		const index = sequence[each]
		const class = current[index]
		if odd then
			if class == L or class == EN or class == AN then
				levels[index] = level + 1
			end
		elseif class == R then
			levels[index] = level + 1
		elseif class == AN or class == EN then
			levels[index] = level + 2
		end
	end
end

--- X9 and X10: splits the paragraph into isolating run sequences (BD13) and resolves each.
@native
const function resolveRuns(first: number, last: number, paragraphLevel: number)
	local keptCount = 0
	for index = first, last do
		if not isIn(REMOVED_BY_X9, original[index]) then
			keptCount += 1
			kept[keptCount] = index
		end
	end

	-- BD7: level runs.
	local runs = 0
	for position = 1, keptCount do
		if position == 1 or levels[kept[position]] ~= levels[kept[position - 1]] then
			runs += 1
			runFrom[runs] = position
			runLevel[runs] = levels[kept[position]]
			runUsed[runs] = false
			runStartingAt[kept[position]] = runs
		end
		runTo[runs] = position
	end

	for run = 1, runs do
		if runUsed[run] then
			continue
		end

		-- BD13: a level run that ends with an isolate initiator continues with the level run of its matching PDI.
		local length = 0
		local lastRun = run
		while true do
			runUsed[lastRun] = true
			for position = runFrom[lastRun], runTo[lastRun] do
				length += 1
				sequence[length] = kept[position]
			end
			const lastIndex = kept[runTo[lastRun]]
			if not isIn(ISOLATE_INITIATOR, original[lastIndex]) then
				break
			end
			const pdi = matchingPdi[lastIndex]
			if pdi == 0 then
				break
			end
			const nextRun = runStartingAt[pdi]
			if nextRun == nil or nextRun <= lastRun or nextRun > runs or kept[runFrom[nextRun]] ~= pdi then
				break
			end
			lastRun = nextRun
		end

		-- X10: sos and eos from the levels on either side, not counting characters that X9 removes.
		const level = runLevel[run]
		const before = if run > 1 then runLevel[run - 1] else paragraphLevel
		const lastIndex = kept[runTo[lastRun]]
		const after = if isIn(ISOLATE_INITIATOR, original[lastIndex]) or lastRun == runs
			then paragraphLevel
			else runLevel[lastRun + 1]
		const startOfSequence = if math.max(level, before) % 2 == 1 then R else L
		const endOfSequence = if math.max(level, after) % 2 == 1 then R else L

		resolveSequence(length, level, startOfSequence, endOfSequence)
	end

	-- Characters that X9 removed take the level of the character before them.
	for index = first, last do
		if isIn(REMOVED_BY_X9, original[index]) then
			levels[index] = if index > first then levels[index - 1] else paragraphLevel
		end
	end
end

--- Resolves the levels of the paragraph from `first` to `last`, and returns its level.
@native
const function resolveParagraph(first: number, last: number, direction: Direction): number
	local paragraphLevel = 0
	if direction == "rtl" then
		paragraphLevel = 1
	elseif direction == "auto" then
		paragraphLevel = if firstStrong(first, last) == R then 1 else 0
	end

	local simple = paragraphLevel == 0
	if simple then
		for index = first, last do
			if isIn(NEEDS_RESOLVING, original[index]) then
				simple = false
				break
			end
		end
	end
	if simple then
		for index = first, last do
			levels[index] = 0
		end
		return 0
	end

	matchIsolates(first, last)
	explicitLevels(first, last, paragraphLevel)
	resolveRuns(first, last, paragraphLevel)
	return paragraphLevel
end

--- Runs every rule up to I2 on the text.
@native
const function analyze(text: string, direction: Direction): State
	local count = 0
	for index, codepoint in utf8.codes(text) do
		count += 1
		const value = lookup(codepoint)
		const class = bit32.band(value, CLASS_MASK)
		codepoints[count] = codepoint
		starts[count] = index
		values[count] = value
		original[count] = class
		current[count] = class
	end

	const paragraphFirst: { number } = {}
	const paragraphLast: { number } = {}
	const paragraphLevel: { number } = {}
	-- P1: each paragraph ends after a paragraph separator, which belongs to it. CR LF is one separator, as in UAX #14.
	local first = 1
	for index = 1, count do
		const separator = original[index] == B and not (codepoints[index] == CR and codepoints[index + 1] == LF)
		if separator or index == count then
			table.insert(paragraphFirst, first)
			table.insert(paragraphLast, index)
			table.insert(paragraphLevel, resolveParagraph(first, index, direction))
			first = index + 1
		end
	end

	const offsets = buffer.create(count * 4)
	const classBuffer = buffer.create(count)
	const levelBuffer = buffer.create(count)
	for index = 1, count do
		buffer.writeu32(offsets, (index - 1) * 4, starts[index])
		buffer.writeu8(classBuffer, index - 1, original[index])
		buffer.writeu8(levelBuffer, index - 1, levels[index])
	end

	return {
		text = text,
		count = count,
		offsets = offsets,
		classes = classBuffer,
		levels = levelBuffer,
		paragraphFirst = paragraphFirst,
		paragraphLast = paragraphLast,
		paragraphLevel = paragraphLevel,
	}
end

--- P2 and P3 on the first paragraph of the text: "ltr" or "rtl", or nil when it has no strong character.
@native
const function baseDirection(text: string): ("ltr" | "rtl")?
	local depth = 0
	for _, codepoint in utf8.codes(text) do
		const class = bit32.band(lookup(codepoint), CLASS_MASK)
		if class == B then
			break
		elseif isIn(ISOLATE_INITIATOR, class) then
			depth += 1
		elseif class == PDI then
			if depth > 0 then
				depth -= 1
			end
		elseif depth == 0 then
			if class == L then
				return "ltr"
			elseif class == R or class == AL then
				return "rtl"
			end
		end
	end
	return nil
end

--- The Bidi_Class of a code point. A number that is not a code point has the default class.
const function bidiClass(codepoint: number): number
	if codepoint < 0 then
		return L
	end
	return bit32.band(lookup(codepoint), CLASS_MASK)
end

return table.freeze({
	analyze = analyze,
	baseDirection = baseDirection,
	bidiClass = bidiClass,
	lookup = lookup,
	classes = classes,
	mirror = bidiData.mirror,
	REMOVED_BY_X9 = REMOVED_BY_X9,
})

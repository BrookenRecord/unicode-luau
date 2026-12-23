--!optimize 2

--- The line breaking algorithm of UAX #14: the rules LB1 to LB31, applied in order at each position.
---
--- Two passes. The first decodes the text into units: a character and the CM and ZWJ characters that LB9 attaches to
--- it. No rule breaks inside a unit, which is all LB9 does. The second walks the boundaries between units, keeping the
--- look-behind that the rules need, and reads look-ahead from the units after the boundary.

const lineBreakData = require("./generated/line-break-data")
const types = require("./types")
const unicodeCore = require("@unicode-core")

type LineBreak = types.LineBreak
type LineSegment = types.LineSegment

-- The table format is unicode-core's. The constants are repeated as literals so that Luau folds them into the code.
const BYTES_PER_RANGE = 8
const CODEPOINT_MASK = 0x1FFFFF
const CATEGORY_SHIFT = 21

const rangeTable = unicodeCore.rangeTable
assert(BYTES_PER_RANGE == rangeTable.BYTES_PER_RANGE, "unicode-core packs range tables differently")
assert(CODEPOINT_MASK == rangeTable.CODEPOINT_MASK, "unicode-core packs range tables differently")
assert(CATEGORY_SHIFT == rangeTable.CATEGORY_SHIFT, "unicode-core packs range tables differently")

const RANGES = lineBreakData.rangeData
const ASCII = lineBreakData.asciiData
const CLASS_MASK = lineBreakData.CLASS_MASK

const classes = lineBreakData.classes
const AI = classes.AI
const AK = classes.AK
const AL = classes.AL
const AP = classes.AP
const AS = classes.AS
const B2 = classes.B2
const BA = classes.BA
const BB = classes.BB
const BK = classes.BK
const CB = classes.CB
const CJ = classes.CJ
const CL = classes.CL
const CM = classes.CM
const CP = classes.CP
const CR = classes.CR
const EB = classes.EB
const EM = classes.EM
const EX = classes.EX
const GL = classes.GL
const H2 = classes.H2
const H3 = classes.H3
const HH = classes.HH
const HL = classes.HL
const HY = classes.HY
const ID = classes.ID
const IN = classes.IN
const IS = classes.IS
const JL = classes.JL
const JT = classes.JT
const JV = classes.JV
const LF = classes.LF
const NL = classes.NL
const NS = classes.NS
const NU = classes.NU
const OP = classes.OP
const PO = classes.PO
const PR = classes.PR
const QU = classes.QU
const RI = classes.RI
const SA = classes.SA
const SG = classes.SG
const SP = classes.SP
const SY = classes.SY
const VF = classes.VF
const VI = classes.VI
const WJ = classes.WJ
const XX = classes.XX
const ZW = classes.ZW
const ZWJ = classes.ZWJ

--- Stands for the start of the text before the first unit (`sot`), and for the end after the last (`eot`).
const SOT = -1
const EOT = -2

const flags = lineBreakData.flags
const EAST_ASIAN = flags.EAST_ASIAN
const INITIAL_QUOTE = flags.INITIAL_QUOTE
const FINAL_QUOTE = flags.FINAL_QUOTE
const UNASSIGNED_PICTOGRAPHIC = flags.UNASSIGNED_PICTOGRAPHIC
const MARK = flags.MARK
--- The flags a unit keeps from its first character.
const UNIT_FLAGS = bit32.bor(EAST_ASIAN, INITIAL_QUOTE, FINAL_QUOTE, UNASSIGNED_PICTOGRAPHIC)
--- Flags of units only, above the data's 11 bits. LB28a names U+25CC DOTTED CIRCLE, and LB8a reads the last character.
const DOTTED_CIRCLE = 0x800
const ENDS_WITH_ZWJ = 0x1000

const DOTTED_CIRCLE_CODEPOINT = 0x25CC

const NO_BREAK = 0
const BREAK = 1
const MANDATORY = 2

--- The LB25 state of the units up to a boundary.
const NUMBER_NONE = 0
--- After `NU (SY | IS)*`.
const NUMBER_OPEN = 1
--- After `NU (SY | IS)* (CL | CP)`.
const NUMBER_CLOSED = 2

--- LB1: AI, SG and XX resolve to AL, CJ to NS, and SA to CM if it is Mn or Mc and to AL otherwise. Indexed by a
--- data value plus one, for every value the 11 bits can hold.
const RESOLVED: { number } = table.create(2048, 0)
for value = 0, 2047 do
	const class = bit32.band(value, CLASS_MASK)
	RESOLVED[value + 1] = if class == AI
			or class == SG
			or class == XX
		then AL
		elseif class == CJ then NS
		elseif class == SA then (if bit32.band(value, MARK) ~= 0 then CM else AL)
		else class
end
table.freeze(RESOLVED)

--- Builds a set of classes for the rules to test with one index.
const function set(...: number): { [number]: boolean }
	const result: { [number]: boolean } = {}
	for _, class in { ... } do
		result[class] = true
	end
	return table.freeze(result)
end

--- LB9: CM and ZWJ attach to any class but these.
const NO_ATTACH = set(BK, CR, LF, NL, SP, ZW)
--- LB15a: what may come before an opening quotation mark, besides `sot`.
const BEFORE_INITIAL_QUOTE = set(BK, CR, LF, NL, OP, QU, GL, SP, ZW)
--- LB15b: what may follow a closing quotation mark, besides `eot`.
const AFTER_FINAL_QUOTE = set(SP, GL, WJ, CL, QU, CP, EX, IS, SY, BK, CR, LF, NL, ZW)
--- LB20a: what may come before a hyphen that starts a word, besides `sot`.
const BEFORE_WORD_HYPHEN = set(BK, CR, LF, NL, SP, ZW, CB, GL)
const KOREAN = set(JL, JV, JT, H2, H3)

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

-- The units of the last text, and its breaks. They are reused by every call, so that a call allocates only its
-- result; in exchange they keep the size of the longest text so far. Nothing yields between filling and reading them.
const unitStart: { number } = {}
const unitClass: { number } = {}
const unitFlags: { number } = {}
const breakIndex: { number } = {}
const breakMandatory: { boolean } = {}

--- Fills the unit arrays from the text and returns the number of units.
@native
const function decode(input: string): number
	local count = 0
	for index, codepoint in utf8.codes(input) do
		const value = lookup(codepoint)
		const class = RESOLVED[value + 1]
		if class == CM or class == ZWJ then
			-- LB9: X (CM | ZWJ)* → X, where X is any class but BK, CR, LF, NL, SP and ZW.
			if count > 0 and not NO_ATTACH[unitClass[count]] then
				const current = unitFlags[count]
				unitFlags[count] = if class == ZWJ
					then bit32.bor(current, ENDS_WITH_ZWJ)
					else bit32.band(current, bit32.bnot(ENDS_WITH_ZWJ))
				continue
			end
			-- LB10: any other CM or ZWJ is AL. It keeps none of its own properties.
			count += 1
			unitStart[count] = index
			unitClass[count] = AL
			unitFlags[count] = if class == ZWJ then ENDS_WITH_ZWJ else 0
			continue
		end
		count += 1
		unitStart[count] = index
		unitClass[count] = class
		unitFlags[count] = if codepoint == DOTTED_CIRCLE_CODEPOINT
			then bit32.bor(bit32.band(value, UNIT_FLAGS), DOTTED_CIRCLE)
			else bit32.band(value, UNIT_FLAGS)
	end
	return count
end

@native
const function isEastAsian(unitFlag: number): boolean
	return bit32.band(unitFlag, EAST_ASIAN) ~= 0
end

--- `(AK | ◌ | AS)` in LB28a.
@native
const function isAksaraStart(class: number, unitFlag: number): boolean
	return class == AK or class == AS or bit32.band(unitFlag, DOTTED_CIRCLE) ~= 0
end

--- `(AK | ◌)` in LB28a.
@native
const function isAksara(class: number, unitFlag: number): boolean
	return class == AK or bit32.band(unitFlag, DOTTED_CIRCLE) ~= 0
end

--- Fills the break arrays from the text and returns the number of breaks. Each break is the byte index where a line
--- may start, so the first unit, which follows `sot`, has none (LB2), and the end of the text has one (LB3).
@native
const function collect(input: string): number
	const count = decode(input)
	if count == 0 then
		return 0
	end

	local breaks = 0
	-- The unit before the one at the boundary, and its flags.
	local before = SOT
	local beforeFlags = 0
	-- The class of the last unit that is not SP, for the rules with `SP*`. SOT if there is none.
	local beforeSpaces = SOT
	-- LB15a: whether that unit is an opening quotation mark that follows `sot` or a class in BEFORE_INITIAL_QUOTE.
	local beforeSpacesOpensQuote = false
	local number = NUMBER_NONE
	-- The number of RI units that end at the boundary, for LB30a.
	local regional = 0

	for position = 1, count - 1 do
		-- The boundary is between unit `position` (a) and unit `position + 1` (b). c and d follow b.
		const a = unitClass[position]
		const aFlags = unitFlags[position]
		const b = unitClass[position + 1]
		const bFlags = unitFlags[position + 1]
		const c = if position + 2 <= count then unitClass[position + 2] else EOT
		const cFlags = if position + 2 <= count then unitFlags[position + 2] else 0

		if a ~= SP then
			beforeSpacesOpensQuote = a == QU
				and bit32.band(aFlags, INITIAL_QUOTE) ~= 0
				and (before == SOT or BEFORE_INITIAL_QUOTE[before] == true)
			beforeSpaces = a
		end
		number = if a == NU
			then NUMBER_OPEN
			elseif (a == SY or a == IS) and number == NUMBER_OPEN then NUMBER_OPEN
			elseif (a == CL or a == CP) and number == NUMBER_OPEN then NUMBER_CLOSED
			else NUMBER_NONE
		regional = if a == RI then regional + 1 else 0

		local result = BREAK
		-- LB4: BK !
		if a == BK then
			result = MANDATORY
		-- LB5: CR × LF, CR !, LF !, NL !
		elseif a == CR then
			result = if b == LF then NO_BREAK else MANDATORY
		elseif a == LF or a == NL then
			result = MANDATORY
		-- LB6: × ( BK | CR | LF | NL )
		elseif b == BK or b == CR or b == LF or b == NL then
			result = NO_BREAK
		-- LB7: × SP, × ZW
		elseif b == SP or b == ZW then
			result = NO_BREAK
		-- LB8: ZW SP* ÷
		elseif beforeSpaces == ZW then
			result = BREAK
		-- LB8a: ZWJ ×
		elseif bit32.band(aFlags, ENDS_WITH_ZWJ) ~= 0 then
			result = NO_BREAK
		-- LB11: × WJ, WJ ×
		elseif a == WJ or b == WJ then
			result = NO_BREAK
		-- LB12: GL ×
		elseif a == GL then
			result = NO_BREAK
		-- LB12a: [^SP BA HY HH] × GL
		elseif b == GL and a ~= SP and a ~= BA and a ~= HY and a ~= HH then
			result = NO_BREAK
		-- LB13: × CL, × CP, × EX, × SY
		elseif b == CL or b == CP or b == EX or b == SY then
			result = NO_BREAK
		-- LB14: OP SP* ×
		elseif beforeSpaces == OP then
			result = NO_BREAK
		-- LB15a: ( sot | BK | CR | LF | NL | OP | QU | GL | SP | ZW ) [\p{Pi}&QU] SP* ×
		elseif beforeSpacesOpensQuote then
			result = NO_BREAK
		-- LB15b: × [\p{Pf}&QU] ( SP | GL | WJ | CL | QU | CP | EX | IS | SY | BK | CR | LF | NL | ZW | eot )
		elseif b == QU and bit32.band(bFlags, FINAL_QUOTE) ~= 0 and (c == EOT or AFTER_FINAL_QUOTE[c] == true) then
			result = NO_BREAK
		-- LB15c: SP ÷ IS NU
		elseif a == SP and b == IS and c == NU then
			result = BREAK
		-- LB15d: × IS
		elseif b == IS then
			result = NO_BREAK
		-- LB16: ( CL | CP ) SP* × NS
		elseif b == NS and (beforeSpaces == CL or beforeSpaces == CP) then
			result = NO_BREAK
		-- LB17: B2 SP* × B2
		elseif b == B2 and beforeSpaces == B2 then
			result = NO_BREAK
		-- LB18: SP ÷
		elseif a == SP then
			result = BREAK
		-- LB19: × [ QU - \p{Pi} ], [ QU - \p{Pf} ] ×
		elseif
			(b == QU and bit32.band(bFlags, INITIAL_QUOTE) == 0)
			or (a == QU and bit32.band(aFlags, FINAL_QUOTE) == 0)
		then
			result = NO_BREAK
		-- LB19a: [^$EastAsian] × QU, × QU ( [^$EastAsian] | eot ), QU × [^$EastAsian], ( sot | [^$EastAsian] ) QU ×
		elseif
			(b == QU and (not isEastAsian(aFlags) or c == EOT or not isEastAsian(cFlags)))
			or (a == QU and (not isEastAsian(bFlags) or before == SOT or not isEastAsian(beforeFlags)))
		then
			result = NO_BREAK
		-- LB20: ÷ CB, CB ÷
		elseif a == CB or b == CB then
			result = BREAK
		-- LB20a: ( sot | BK | CR | LF | NL | SP | ZW | CB | GL ) ( HY | HH ) × ( AL | HL )
		elseif
			(a == HY or a == HH)
			and (b == AL or b == HL)
			and (before == SOT or BEFORE_WORD_HYPHEN[before] == true)
		then
			result = NO_BREAK
		-- LB21: × BA, × HH, × HY, × NS, BB ×
		elseif b == BA or b == HH or b == HY or b == NS or a == BB then
			result = NO_BREAK
		-- LB21a: HL ( HY | HH ) × [^HL]
		elseif (a == HY or a == HH) and before == HL and b ~= HL then
			result = NO_BREAK
		-- LB21b: SY × HL
		elseif a == SY and b == HL then
			result = NO_BREAK
		-- LB22: × IN
		elseif b == IN then
			result = NO_BREAK
		-- LB23: ( AL | HL ) × NU, NU × ( AL | HL )
		elseif ((a == AL or a == HL) and b == NU) or (a == NU and (b == AL or b == HL)) then
			result = NO_BREAK
		-- LB23a: PR × ( ID | EB | EM ), ( ID | EB | EM ) × PO
		elseif (a == PR and (b == ID or b == EB or b == EM)) or ((a == ID or a == EB or a == EM) and b == PO) then
			result = NO_BREAK
		-- LB24: ( PR | PO ) × ( AL | HL ), ( AL | HL ) × ( PR | PO )
		elseif ((a == PR or a == PO) and (b == AL or b == HL)) or ((a == AL or a == HL) and (b == PR or b == PO)) then
			result = NO_BREAK
		-- LB25: NU ( SY | IS )* ( CL | CP )? × ( PO | PR ), and NU ( SY | IS )* × NU
		elseif (b == PO or b == PR) and number ~= NUMBER_NONE then
			result = NO_BREAK
		elseif b == NU and number == NUMBER_OPEN then
			result = NO_BREAK
		-- LB25: ( PO | PR ) × OP IS? NU, ( PO | PR ) × NU
		elseif
			(a == PO or a == PR)
			and (
				b == NU
				or (b == OP and (c == NU or (c == IS and position + 3 <= count and unitClass[position + 3] == NU)))
			)
		then
			result = NO_BREAK
		-- LB25: HY × NU, IS × NU
		elseif (a == HY or a == IS) and b == NU then
			result = NO_BREAK
		-- LB26: JL × ( JL | JV | H2 | H3 ), ( JV | H2 ) × ( JV | JT ), ( JT | H3 ) × JT
		elseif
			(a == JL and (b == JL or b == JV or b == H2 or b == H3))
			or ((a == JV or a == H2) and (b == JV or b == JT))
			or ((a == JT or a == H3) and b == JT)
		then
			result = NO_BREAK
		-- LB27: ( JL | JV | JT | H2 | H3 ) × PO, PR × ( JL | JV | JT | H2 | H3 )
		elseif (KOREAN[a] and b == PO) or (a == PR and KOREAN[b]) then
			result = NO_BREAK
		-- LB28: ( AL | HL ) × ( AL | HL )
		elseif (a == AL or a == HL) and (b == AL or b == HL) then
			result = NO_BREAK
		-- LB28a: AP × ( AK | ◌ | AS ), ( AK | ◌ | AS ) × ( VF | VI ),
		-- ( AK | ◌ | AS ) VI × ( AK | ◌ ), ( AK | ◌ | AS ) × ( AK | ◌ | AS ) VF
		elseif
			(a == AP and isAksaraStart(b, bFlags))
			or (isAksaraStart(a, aFlags) and (b == VF or b == VI))
			or (a == VI and before ~= SOT and isAksaraStart(before, beforeFlags) and isAksara(b, bFlags))
			or (isAksaraStart(a, aFlags) and isAksaraStart(b, bFlags) and c == VF)
		then
			result = NO_BREAK
		-- LB29: IS × ( AL | HL )
		elseif a == IS and (b == AL or b == HL) then
			result = NO_BREAK
		-- LB30: ( AL | HL | NU ) × [OP-$EastAsian], [CP-$EastAsian] × ( AL | HL | NU )
		elseif
			((a == AL or a == HL or a == NU) and b == OP and not isEastAsian(bFlags))
			or (a == CP and not isEastAsian(aFlags) and (b == AL or b == HL or b == NU))
		then
			result = NO_BREAK
		-- LB30a: sot ( RI RI )* RI × RI, [^RI] ( RI RI )* RI × RI
		elseif a == RI and b == RI and regional % 2 == 1 then
			result = NO_BREAK
		-- LB30b: EB × EM, [\p{Extended_Pictographic}&\p{Cn}] × EM
		elseif b == EM and (a == EB or bit32.band(aFlags, UNASSIGNED_PICTOGRAPHIC) ~= 0) then
			result = NO_BREAK
		end
		-- LB31: ALL ÷ ALL, the default above.

		if result ~= NO_BREAK then
			breaks += 1
			breakIndex[breaks] = unitStart[position + 1]
			breakMandatory[breaks] = result == MANDATORY
		end

		before = a
		beforeFlags = aFlags
	end

	-- LB3: ! eot
	breaks += 1
	breakIndex[breaks] = #input + 1
	breakMandatory[breaks] = true
	return breaks
end

--- Every line break opportunity in the text.
const function breaks(input: string): { LineBreak }
	const count = collect(input)
	const result = table.create<<LineBreak>>(count)
	for position = 1, count do
		result[position] = { index = breakIndex[position], isMandatory = breakMandatory[position] }
	end
	return result
end

--- The text between line break opportunities.
const function segments(input: string): { LineSegment }
	const count = collect(input)
	const result = table.create<<LineSegment>>(count)
	local start = 1
	for position = 1, count do
		const index = breakIndex[position]
		result[position] = {
			segment = string.sub(input, start, index - 1),
			index = start,
			isMandatory = breakMandatory[position],
		}
		start = index
	end
	return result
end

--- The text between line break opportunities, as strings.
const function split(input: string): { string }
	const count = collect(input)
	const result = table.create<<string>>(count)
	local start = 1
	for position = 1, count do
		const index = breakIndex[position]
		result[position] = string.sub(input, start, index - 1)
		start = index
	end
	return result
end

--- The Line_Break class of a code point, as LineBreak.txt gives it, before LB1 resolves it. A number that is not a
--- code point has the default class.
const function lineBreakClass(codepoint: number): number
	if codepoint < 0 then
		return classes.XX
	end
	return bit32.band(lookup(codepoint), CLASS_MASK)
end

return table.freeze({
	breaks = breaks,
	segments = segments,
	split = split,
	lineBreakClass = lineBreakClass,
	lookup = lookup,
	classes = classes,
})

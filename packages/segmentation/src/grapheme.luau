--!optimize 2

const core = require("./core")
const graphemeData = require("./generated/grapheme-data")
const types = require("./types")

type Segment = types.GraphemeSegment

const categories = graphemeData.categories
const GC_ANY = categories.Any
const GC_CR = categories.CR
const GC_CONTROL = categories.Control
const GC_EXTEND = categories.Extend
const GC_EXTENDED_PICTOGRAPHIC = categories.Extended_Pictographic
const GC_L = categories.L
const GC_LF = categories.LF
const GC_LV = categories.LV
const GC_LVT = categories.LVT
const GC_PREPEND = categories.Prepend
const GC_REGIONAL_INDICATOR = categories.Regional_Indicator
const GC_SPACINGMARK = categories.SpacingMark
const GC_T = categories.T
const GC_V = categories.V
const GC_ZWJ = categories.ZWJ

const INDIC_START = 0x0915

--- Segments text into extended grapheme clusters with byte offsets.
@native
const function segment(input: string): { Segment }
	const segments = {}
	local segmentStart: number? = nil
	local catBefore = GC_ANY
	local risCount = 0
	local emojiBase = false
	local emojiZwj = false
	local consonant = false
	local linker = false
	local headCodepoint = 0

	for index, codepoint in utf8.codes(input) do
		if segmentStart == nil then
			segmentStart = index
			catBefore = core.lookupGraphemeCategory(codepoint)
			headCodepoint = codepoint
			emojiBase = catBefore == GC_EXTENDED_PICTOGRAPHIC
			emojiZwj = false
			continue
		end

		const catAfter = core.lookupGraphemeCategory(codepoint)
		local boundary = true

		-- GB3: CR × LF
		if catBefore == GC_CR then
			boundary = catAfter ~= GC_LF
		-- GB4, GB5: Break around controls.
		elseif
			catBefore == GC_CONTROL
			or catBefore == GC_LF
			or catAfter == GC_CR
			or catAfter == GC_CONTROL
			or catAfter == GC_LF
		then
			boundary = true
		else
			local noBreak = false

			-- GB9, GB9a, GB9b: Extend/ZWJ/SpacingMark and Prepend stay in cluster.
			if catAfter == GC_EXTEND or catAfter == GC_ZWJ or catAfter == GC_SPACINGMARK or catBefore == GC_PREPEND then
				noBreak = true
			-- GB11: ExtPic Extend* ZWJ × ExtPic
			elseif catBefore == GC_ZWJ and catAfter == GC_EXTENDED_PICTOGRAPHIC then
				boundary = not emojiZwj
			-- GB12, GB13: RI × RI
			elseif catBefore == GC_REGIONAL_INDICATOR and catAfter == GC_REGIONAL_INDICATOR then
				boundary = risCount % 2 == 1
				risCount += 1
			-- GB6: L × (L | V | LV | LVT)
			elseif catBefore == GC_L then
				boundary = not (catAfter == GC_L or catAfter == GC_V or catAfter == GC_LV or catAfter == GC_LVT)
			else
				-- GB7, GB8, GB9c: Hangul continuations and Indic conjuncts.
				noBreak = ((catBefore == GC_LV or catBefore == GC_V) and (catAfter == GC_V or catAfter == GC_T))
					or ((catBefore == GC_LVT or catBefore == GC_T) and catAfter == GC_T)
					or (catAfter == GC_ANY and consonant and linker and core.isIndicConsonant(codepoint))
			end

			if noBreak then
				boundary = false
			end
		end

		if boundary then
			table.insert(segments, {
				segment = string.sub(input, segmentStart, index - 1),
				index = segmentStart,
			})

			emojiBase = catAfter == GC_EXTENDED_PICTOGRAPHIC
			emojiZwj = false
			risCount = 0
			consonant = false
			linker = false
			segmentStart = index
			headCodepoint = codepoint
		else
			if codepoint >= INDIC_START then
				if not consonant and catBefore == GC_ANY then
					consonant = core.isIndicConsonant(headCodepoint)
				end

				if consonant then
					if catAfter == GC_EXTEND then
						linker = linker or core.isIndicLinker(codepoint)
					elseif catAfter ~= GC_ZWJ then
						linker = false
					end
				else
					linker = false
				end
			end

			if catAfter == GC_ZWJ then
				emojiZwj = emojiBase
				emojiBase = false
			elseif catAfter == GC_EXTENDED_PICTOGRAPHIC then
				emojiBase = true
				emojiZwj = false
			elseif catAfter == GC_EXTEND then
				emojiZwj = false
			else
				emojiBase = false
				emojiZwj = false
			end
		end

		catBefore = catAfter
	end

	if segmentStart == nil then
		return segments
	end

	table.insert(segments, {
		segment = string.sub(input, segmentStart),
		index = segmentStart,
	})

	return segments
end

--- Splits text into grapheme cluster strings.
const function split(input: string): { string }
	const segments = segment(input)
	const output = table.create<<string>>(#segments)

	for index, entry in segments do
		output[index] = entry.segment
	end

	return output
end

--- Counts the number of grapheme clusters in text.
const function count(input: string): number
	return #segment(input)
end

return table.freeze({
	graphemeSegments = segment,
	splitGraphemes = split,
	countGraphemes = count,
})

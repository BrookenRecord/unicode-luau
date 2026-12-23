--- Properties that every result must have, checked on random text. The text is built from one code point of each
--- distinct value in the line break table, so that every class and flag occurs, with a generator of its own so that
--- tests in the same worker do not share random state.

const test = require("@std/test")

const lineBreakData = require("@unicode-linebreak/generated/line-break-data")
const linebreak = require("@unicode-linebreak")
const rangeTable = require("@unicode-core").rangeTable

const MAX_CODEPOINT = 0x10FFFF
const CASES = 3000
const MAX_LENGTH = 12

const classes = lineBreakData.classes

--- The first code point of each distinct value: every class with every combination of flags that occurs.
const function representatives(): { number }
	const seen: { [number]: boolean } = {}
	const result: { number } = {}
	for codepoint = 0, MAX_CODEPOINT do
		if codepoint >= 0xD800 and codepoint <= 0xDFFF then
			continue
		end
		const value = rangeTable.lookupCategoryWithAscii(lineBreakData.asciiData, lineBreakData.rangeData, codepoint)
		if not seen[value] then
			seen[value] = true
			table.insert(result, codepoint)
		end
	end
	-- Code points that rules name, or that behave unlike the rest of their class.
	for _, codepoint in { 0x25CC, 0x0D, 0x0A, 0x20, 0x200B, 0x200D, 0x2060, 0x301 } do
		table.insert(result, codepoint)
	end
	return result
end

--- The MINSTD generator, so that the cases are the same on every run. Products stay exact, below 2^47.
const function newRandom(seed: number): (number) -> number
	local state = seed
	return function(limit: number): number
		state = state * 48271 % 2147483647
		return state * limit // 2147483647 + 1
	end
end

const function randomTexts(): { string }
	const pool = representatives()
	const random = newRandom(14)
	const texts: { string } = {}
	for index = 1, CASES do
		const codepoints: { number } = {}
		for _ = 1, random(MAX_LENGTH) do
			table.insert(codepoints, pool[random(#pool)])
		end
		texts[index] = utf8.char(table.unpack(codepoints))
	end
	return texts
end

const TEXTS = randomTexts()

--- Whether the code point that ends at `index - 1` must end a line.
const function endsHardLine(input: string, index: number): boolean
	if index > #input then
		return true
	end
	const last = utf8.offset(input, -1, index) or error("no code point before the break")
	const class = linebreak.lineBreakClass(utf8.codepoint(input, last))
	if class == classes.CR then
		return utf8.codepoint(input, index) ~= 0x0A
	end
	return class == classes.BK or class == classes.LF or class == classes.NL
end

test.suite("LineBreakInvariants", function(suite)
	suite:case("breaksIncreaseAndEndTheText", function(assert)
		for _, input in TEXTS do
			const breaks = linebreak.breaks(input)
			local previous = 1
			for _, entry in breaks do
				assert.that(entry.index > previous)
				-- Each break falls at the start of a code point, or at the end of the text.
				assert.that(entry.index == #input + 1 or utf8.len(input, entry.index) ~= nil)
				previous = entry.index
			end
			assert.eq(breaks[#breaks].index, #input + 1)
		end
	end)

	suite:case("mandatoryOnlyAfterHardBreaks", function(assert)
		for _, input in TEXTS do
			for _, entry in linebreak.breaks(input) do
				assert.eq(entry.isMandatory, endsHardLine(input, entry.index))
			end
		end
	end)

	suite:case("hardBreaksAreAlwaysBreaks", function(assert)
		for _, input in TEXTS do
			local hard = 0
			for index, _ in utf8.codes(input) do
				if index > 1 and endsHardLine(input, index) then
					hard += 1
				end
			end
			local mandatory = 0
			for _, entry in linebreak.breaks(input) do
				if entry.isMandatory and entry.index <= #input then
					mandatory += 1
				end
			end
			assert.eq(mandatory, hard)
		end
	end)

	suite:case("breaksSegmentsAndSplitAgree", function(assert)
		for _, input in TEXTS do
			const breaks = linebreak.breaks(input)
			const segments = linebreak.segments(input)
			const split = linebreak.split(input)
			assert.eq(#segments, #breaks)
			assert.eq(#split, #breaks)
			local start = 1
			for position, segment in segments do
				assert.eq(segment.index, start)
				assert.eq(segment.segment, split[position])
				assert.eq(segment.isMandatory, breaks[position].isMandatory)
				start = breaks[position].index
			end
			assert.eq(table.concat(split), input)
		end
	end)

	suite:case("noBreakSplitsAPairOfCRLF", function(assert)
		for _, input in TEXTS do
			for _, entry in linebreak.breaks(input) do
				if entry.index > 1 and entry.index <= #input then
					assert.that(
						not (string.byte(input, entry.index - 1) == 0x0D and string.byte(input, entry.index) == 0x0A)
					)
				end
			end
		end
	end)

	suite:case("resultsDoNotDependOnEarlierCalls", function(assert)
		-- The module reuses its arrays between calls; a short text after a long one must not see the long one's units.
		const long = table.concat(TEXTS)
		for _, input in { "a b", "", "\u{4E00}\u{4E00}", "1 %" } do
			const before = linebreak.split(input)
			linebreak.split(long)
			assert.eq(linebreak.split(input), before)
		end
	end)
end)

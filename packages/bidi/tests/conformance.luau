--- Checks one conformance case through the public API, for both test files.

const bidi = require("@unicode-bidi")

--- Splits a field on whitespace.
const function words(field: string): { string }
	const result: { string } = {}
	for word in string.gmatch(field, "%S+") do
		table.insert(result, word)
	end
	return result
end

--- Runs the case and returns nil if it passes, or what differs. `expectedLevels` has a level or `x` for each code
--- point, and `expectedOrder` the indices of the code points from left to right, from 0, without those that are `x`.
const function check(
	codepoints: { number },
	direction: bidi.Direction,
	expectedParagraphLevel: number?,
	expectedLevels: { string },
	expectedOrder: { string }
): string?
	local text = ""
	const offsets: { number } = {}
	const characterAt: { [number]: number } = {}
	for position, codepoint in codepoints do
		offsets[position] = #text + 1
		characterAt[#text + 1] = position - 1
		text ..= utf8.char(codepoint)
	end

	const info = bidi.analyze(text, direction)
	if expectedParagraphLevel and info.paragraphs[1].level ~= expectedParagraphLevel then
		return `paragraph level {info.paragraphs[1].level}, expected {expectedParagraphLevel}`
	end

	const levelOfByte: { [number]: number } = {}
	for _, run in bidi.visualRuns(info, 1, #text) do
		for byte = run.index, run.finish do
			levelOfByte[byte] = run.level
		end
	end
	const levels = table.create(#codepoints)
	for position, expected in expectedLevels do
		levels[position] = if expected == "x" then "x" else tostring(levelOfByte[offsets[position]])
	end
	const actualLevels = table.concat(levels, " ")
	if actualLevels ~= table.concat(expectedLevels, " ") then
		return `levels {actualLevels}, expected {table.concat(expectedLevels, " ")}`
	end

	const order = {}
	for _, index in bidi.visualOrder(info, 1, #text) do
		table.insert(order, tostring(characterAt[index]))
	end
	const actualOrder = table.concat(order, " ")
	if actualOrder ~= table.concat(expectedOrder, " ") then
		return `order {actualOrder}, expected {table.concat(expectedOrder, " ")}`
	end
	return nil
end

return table.freeze({ check = check, words = words })

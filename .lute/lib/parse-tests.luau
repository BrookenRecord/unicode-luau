const function isSurrogate(codepoint: number): boolean
	return codepoint >= 0xD800 and codepoint <= 0xDFFF
end

const function codepointsToString(codepoints: { number }): string
	const parts = table.create(#codepoints)
	for index, codepoint in codepoints do
		parts[index] = utf8.char(codepoint)
	end

	return table.concat(parts)
end

const function parseTokens(data: string): { { input: string, expected: { string } } }
	const cases = {}

	for rawLine in data:gmatch("[^\n]+") do
		-- Grapheme, word and sentence cases start with ÷; line break cases start with × (LB2: sot ×).
		if not (rawLine:match("^÷") or rawLine:match("^×")) then
			continue
		end

		local line = rawLine:match("^(.-)#") or rawLine
		line = line:gsub("^%s+", ""):gsub("%s+$", "")

		if line == "" then
			continue
		end

		const segments: { { number } } = {}
		local current: { number } = {}
		local skipCase = false

		for token in line:gmatch("%S+") do
			if token == "÷" then
				if #current > 0 then
					table.insert(segments, current)
					current = {}
				end
			elseif token == "×" then
				continue
			else
				const codepoint = tonumber(token, 16)
				if codepoint == nil or isSurrogate(codepoint) then
					skipCase = true
					break
				end
				table.insert(current, codepoint)
			end
		end

		if skipCase then
			continue
		end

		if #current > 0 then
			table.insert(segments, current)
		end

		if #segments == 0 then
			continue
		end

		const expected = table.create<<string>>(#segments)
		for index, segment in segments do
			expected[index] = codepointsToString(segment)
		end

		const input = table.concat(expected)
		table.insert(cases, {
			input = input,
			expected = expected,
		})
	end

	return cases
end

return {
	parseTestData = parseTokens,
}

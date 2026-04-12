local function isSurrogate(codepoint: number): boolean
	return codepoint >= 0xD800 and codepoint <= 0xDFFF
end

local function codepointsToString(codepoints: { number }): string
	local parts = table.create(#codepoints)
	for index, codepoint in codepoints do
		parts[index] = utf8.char(codepoint)
	end

	return table.concat(parts)
end

local function parseTokens(data: string): { { input: string, expected: { string } } }
	local cases = {}

	for rawLine in data:gmatch("[^\n]+") do
		if not rawLine:match("^÷") then
			continue
		end

		local line = rawLine:match("^(.-)#") or rawLine
		line = line:gsub("^%s+", ""):gsub("%s+$", "")

		if line == "" then
			continue
		end

		local segments = {}
		local current = {}
		local started = false
		local skipCase = false

		for token in line:gmatch("%S+") do
			if token == "÷" then
				if started and #current > 0 then
					table.insert(segments, current)
					current = {}
				else
					started = true
				end
			elseif token == "×" then
				continue
			else
				local codepoint = tonumber(token, 16)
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

		local expected = table.create(#segments)
		for index, segment in segments do
			expected[index] = codepointsToString(segment)
		end

		local input = table.concat(expected)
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

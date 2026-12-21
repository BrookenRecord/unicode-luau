const function trim(value: string): string
	return (value:gsub("^%s+", ""):gsub("%s+$", ""))
end

const function parseRangeToken(token: string): (number | nil, number | nil)
	local rangeStart, rangeEnd = token:match("^(%x+)%.%.(%x+)$")
	if rangeStart == nil then
		rangeStart = token:match("^(%x+)$")
		rangeEnd = rangeStart
	end

	if rangeStart == nil or rangeEnd == nil then
		return nil, nil
	end

	return tonumber(rangeStart, 16), tonumber(rangeEnd, 16)
end

const function mergeRanges(ranges: { { from: number, to: number } }): { { from: number, to: number } }
	table.sort(ranges, function(a: { from: number, to: number }, b: { from: number, to: number }): boolean
		if a.from == b.from then
			return a.to < b.to
		end

		return a.from < b.from
	end)

	const merged = {}
	for _, range in ranges do
		const last = merged[#merged]
		if last and range.from <= (last.to + 1) then
			if range.to > last.to then
				last.to = range.to
			end
		else
			table.insert(merged, { from = range.from, to = range.to })
		end
	end

	return merged
end

const function isInteresting(interesting: { string }?, propKey: string, propName: string): boolean
	if not interesting then
		return true
	end

	for _, name in interesting do
		if name == propKey or name == propName then
			return true
		end
	end

	return false
end

const function parseProperties(
	data: string,
	interestingProps: { string }?
): { [string]: { { from: number, to: number } } }
	const props: { [string]: { { from: number, to: number } } } = {}

	for rawLine in data:gmatch("[^\n]+") do
		local line = rawLine:match("^(.-)#") or rawLine
		line = trim(line)
		if line == "" then
			continue
		end

		local rangeToken, propToken, valueToken = line:match("^([^;]+);%s*([^;]+);?%s*([^;]*)")
		if rangeToken == nil or propToken == nil then
			continue
		end

		rangeToken = trim(rangeToken)
		propToken = trim(propToken)
		valueToken = trim(valueToken or "")

		const rangeStart, rangeEnd = parseRangeToken(rangeToken)
		if rangeStart == nil or rangeEnd == nil then
			continue
		end

		local propKey = propToken
		local propValue = propToken
		if valueToken and valueToken ~= "" then
			propKey = propToken .. "=" .. valueToken
			propValue = valueToken
		end

		if not isInteresting(interestingProps, propKey, propToken) then
			continue
		end

		props[propValue] = props[propValue] or {}
		table.insert(props[propValue], { from = rangeStart, to = rangeEnd })
	end

	for key, ranges in props do
		props[key] = mergeRanges(ranges)
	end

	return props
end

return {
	parseProperties = parseProperties,
}

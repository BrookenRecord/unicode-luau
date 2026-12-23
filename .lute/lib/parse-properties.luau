--- Reads a Unicode file and groups its ranges by property value.

const parseUcd = require("./parse-ucd")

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

	for _, entry in parseUcd.parse(data).entries do
		const propToken = entry.fields[1]
		local propKey = propToken
		local propValue = propToken
		if const value = entry.fields[2] then
			propKey = `{propToken}={value}`
			propValue = value
		end

		if not isInteresting(interestingProps, propKey, propToken) then
			continue
		end

		props[propValue] = props[propValue] or {}
		table.insert(props[propValue], { from = entry.from, to = entry.to })
	end

	for key, ranges in props do
		props[key] = mergeRanges(ranges)
	end

	return props
end

return {
	parseProperties = parseProperties,
}

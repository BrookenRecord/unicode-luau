--- Reads a Unicode Character Database file in the common format: one `range ; field ; field ...` entry per line, with
--- `#` comments. Keeps every field, and also reads the `# @missing: range ; value` lines that give the value of code
--- points the file does not list (UAX #44, section 4.2.10).

export type Entry = {
	from: number,
	to: number,
	fields: { string },
}

export type File = {
	entries: { Entry },
	--- In the order the file gives them. A later line overrides an earlier one where their ranges overlap.
	missing: { Entry },
}

const function trim(value: string): string
	return (string.gsub(string.gsub(value, "^%s+", ""), "%s+$", ""))
end

const function parseRange(token: string): (number?, number?)
	const first, last = string.match(token, "^(%x+)%.%.(%x+)$")
	if first and last then
		return tonumber(first, 16), tonumber(last, 16)
	end
	const single = string.match(token, "^(%x+)$")
	if single then
		const codepoint = tonumber(single, 16)
		return codepoint, codepoint
	end
	return nil, nil
end

const function parseEntry(text: string, line: number): Entry?
	const fields: { string } = {}
	for field in string.gmatch(`{text};`, "([^;]*);") do
		table.insert(fields, trim(field))
	end
	if #fields < 2 or fields[1] == "" then
		return nil
	end
	const from, to = parseRange(fields[1])
	if from == nil or to == nil then
		error(`line {line}: "{fields[1]}" is not a code point or a range`, 0)
	end
	table.remove(fields, 1)
	return { from = from, to = to, fields = fields }
end

const function parse(data: string): File
	const entries: { Entry } = {}
	const missing: { Entry } = {}
	local line = 0
	for rawLine in string.gmatch(data, "([^\n]*)\n?") do
		line += 1
		const missingText = string.match(rawLine, "^#%s*@missing:%s*(.*)$")
		if missingText then
			const entry = parseEntry(missingText, line)
			if entry then
				table.insert(missing, entry)
			end
			continue
		end
		const text = trim(string.match(rawLine, "^([^#]*)") or "")
		if text == "" then
			continue
		end
		const entry = parseEntry(text, line)
		if entry then
			table.insert(entries, entry)
		end
	end
	return { entries = entries, missing = missing }
end

export type Alias = {
	short: string,
	long: string,
	--- Other names, such as `Qaac` for Coptic.
	others: { string },
}

--- Reads `PropertyValueAliases.txt` and returns, in file order, the values of one property, such as `"sc"`.
const function parseValueAliases(data: string, property: string): { Alias }
	const aliases: { Alias } = {}
	for rawLine in string.gmatch(data, "[^\n]+") do
		const text = trim(string.match(rawLine, "^([^#]*)") or "")
		if text == "" then
			continue
		end
		const fields: { string } = {}
		for field in string.gmatch(`{text};`, "([^;]*);") do
			table.insert(fields, trim(field))
		end
		if fields[1] == property and #fields >= 3 then
			table.insert(aliases, { short = fields[2], long = fields[3], others = { table.unpack(fields, 4) } })
		end
	end
	return aliases
end

return table.freeze({ parse = parse, parseValueAliases = parseValueAliases })

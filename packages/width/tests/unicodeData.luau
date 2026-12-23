--- Reads the official Unicode files in `unicode-data/` for the tests. The conformance files are too large to generate
--- into modules, so the tests parse them as Unicode publishes them.

const fs = require("@std/fs")
const path = require("@std/path")
const process = require("@std/process")

--- The repository root: the nearest directory above the working directory that holds `rokit.toml`.
const function findRoot(): string
	local current = path.format(process.cwd())
	while not fs.exists(path.resolve(current, "rokit.toml")) do
		const parent = path.dirname(current)
		if parent == current then
			error("Run the tests inside the unicode-luau repository", 0)
		end
		current = parent
	end
	return current
end

--- The contents of a file in `unicode-data/`, such as `"BidiTest.txt"`.
const function read(relativePath: string): string
	return fs.readFileToString(path.format(path.join(findRoot(), "unicode-data", relativePath)))
end

--- The lines of a file in `unicode-data/`, without comments, each with its line number.
const function lines(relativePath: string): { { number: number, text: string } }
	const result: { { number: number, text: string } } = {}
	local number = 0
	for line in string.gmatch(read(relativePath), "([^\n]*)\n?") do
		number += 1
		const text = string.match(string.match(line, "^([^#]*)") or "", "^%s*(.-)%s*$") or ""
		if text ~= "" then
			table.insert(result, { number = number, text = text })
		end
	end
	return result
end

const MAX_CODEPOINT = 0x10FFFF

const function fieldsOf(text: string): { string }
	const fields = string.split(text, ";")
	for position, field in fields do
		fields[position] = string.match(field, "^%s*(.-)%s*$") or ""
	end
	return fields
end

--- The value that a file gives each code point, from its entries and, for those it does not list, its `@missing` lines.
--- With `property`, reads only the lines of that property, and a line without a value gives the property's name.
---
--- This does not use the parsers of `.lute/`, so that a mistake in them cannot hide from the tests.
const function values(relativePath: string, property: string?): { [number]: string }
	const result: { [number]: string } = {}
	const function apply(where: string, text: string)
		const fields = fieldsOf(text)
		const first, last = string.match(fields[1], "^(%x+)%.*(%x*)$")
		const from = tonumber(first, 16) or error(`{relativePath} {where}: no code point`)
		local value = fields[2]
		if property then
			if value ~= property then
				return
			end
			value = fields[3] or property
		end
		for codepoint = from, tonumber(last, 16) or from do
			result[codepoint] = value
		end
	end
	local number = 0
	for line in string.gmatch(read(relativePath), "([^\n]*)\n?") do
		number += 1
		if const missing = string.match(line, "^# @missing: ([^#]*)") then
			apply(`line {number}`, missing)
		end
	end
	for _, line in lines(relativePath) do
		apply(`line {line.number}`, line.text)
	end
	return result
end

--- Returns the first code point where `actual` and `expected` differ, with both, or nil.
const function firstDifference(
	actual: (codepoint: number) -> unknown,
	expected: (codepoint: number) -> unknown
): string?
	for codepoint = 0, MAX_CODEPOINT do
		const got, want = actual(codepoint), expected(codepoint)
		if got ~= want then
			return string.format("U+%04X: %s, expected %s", codepoint, tostring(got), tostring(want))
		end
	end
	return nil
end

return table.freeze({ read = read, lines = lines, values = values, firstDifference = firstDifference })

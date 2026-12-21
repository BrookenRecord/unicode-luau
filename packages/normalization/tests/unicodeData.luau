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

--- The contents of a file in `unicode-data/`, such as `"NormalizationTest.txt"`.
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

return table.freeze({ read = read, lines = lines })

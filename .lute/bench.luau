--- `lute run bench [text]`: times segmentation, line breaking, bidi, normalization, case mapping and width in three modes and prints a table.
--- With an argument, only the cases whose name contains it run.
---
--- - interpreted: a copy of the packages with every `@native` attribute removed.
--- - as written: the packages as they are, with `@native` on the functions that need it.
--- - all native: a copy in which every module starts with `--!native`.
---
--- "As written" should be about as fast as "all native". If it is not, a hot function lacks `@native`.

const command = require("./lib/command")
const fs = require("@std/fs")
const io = require("@std/io")
const path = require("@std/path")
const process = require("@std/process")
const system = require("@std/system")

--- How many processes time each mode. They differ more from each other than the samples in one process do.
const ROUNDS = 7

const BENCHES = {
	"packages/segmentation/benches/segment.luau",
	"packages/linebreak/benches/linebreak.luau",
	"packages/bidi/benches/bidi.luau",
	"packages/normalization/benches/normalization.luau",
	"packages/casemap/benches/casemap.luau",
	"packages/width/benches/width.luau",
}

type Transform = (source: string) -> string

const function withoutNative(source: string): string
	-- An attribute stands on its own line before `function` or `local function`.
	const withoutAttributes = string.gsub(source, "\n[ \t]*@native[ \t]*\n", "\n")
	return (string.gsub(`\n{withoutAttributes}`, "\n%-%-!native[^\n]*", ""):sub(2))
end

const function allNative(source: string): string
	return `--!native\n{withoutNative(source)}`
end

--- Copies the Luau files of a directory, changing each one.
const function copyWith(from: string, to: string, transform: Transform)
	fs.createDirectory(to, { makeParents = true })
	for _, entry in fs.listDirectory(from) do
		const source, target = `{from}/{entry.name}`, `{to}/{entry.name}`
		if entry.type == "dir" then
			copyWith(source, target, transform)
		elseif string.find(entry.name, "%.luau$") then
			fs.writeStringToFile(target, transform(fs.readFileToString(source)))
		end
	end
end

const function copyRepository(root: string, to: string, transform: Transform)
	copyWith(`{root}/packages`, `{to}/packages`, transform)
	-- The aliases between packages.
	fs.writeStringToFile(`{to}/.config.luau`, fs.readFileToString(`{root}/.config.luau`))
end

type Result = { name: string, value: number }

--- Runs a script in a new process and reads the lines it prints: a name, a tab and a number.
const function run(script: string, ...: string): { Result }
	const result = process.run({ command.LUTE, script, ... })
	if not result.ok then
		error(`{script} failed:\n{result.stdout}{result.stderr}`, 0)
	end
	const results: { Result } = {}
	for name, value in string.gmatch(result.stdout, "([^\t\n]+)\t([^\n]+)") do
		table.insert(results, { name = name, value = tonumber(value) or error(`{script} printed {value}`, 0) })
	end
	return results
end

--- The median of some times, and the lowest and the highest, in milliseconds.
const function summarize(times: { number }): string
	table.sort(times)
	const median = times[(#times + 1) // 2]
	return string.format("%7.2f (%.2f-%.2f)", median / 1000, times[1] / 1000, times[#times] / 1000)
end

type Mode = { label: string, directory: string, times: { [string]: { number } } }

const function bench(modes: { Mode }, filter: string?)
	const arguments = if filter then { filter } else {}
	const names: { string } = {}
	for round = 1, ROUNDS do
		io.ewrite(`Round {round} of {ROUNDS}\n`)
		-- In turns, so that whatever else the computer does affects every mode.
		for _, mode in modes do
			for _, script in BENCHES do
				for _, result in run(`{mode.directory}/{script}`, table.unpack(arguments)) do
					const times = mode.times[result.name] or {}
					mode.times[result.name] = times
					table.insert(times, result.value)
					if not table.find(names, result.name) then
						table.insert(names, result.name)
					end
				end
			end
		end
		if #names == 0 then
			error(`No benchmark has "{filter}" in its name`, 0)
		end
	end

	print(`\nMilliseconds for about 16 KB of text: median (lowest-highest) of {ROUNDS} processes\n`)
	local header = string.format("%-44s", "")
	for _, mode in modes do
		header ..= string.format(" %-24s", `   {mode.label}`)
	end
	print(header)
	for _, name in names do
		local line = string.format("%-44s", name)
		for _, mode in modes do
			line ..= string.format(" %-24s", summarize(mode.times[name]))
		end
		print(line)
	end
end

-- The first argument is the path of this script.
const args = { ... }
const filter = if #args > 1 then table.concat(args, " ", 2) else nil
const root = command.findRoot()
-- Interrupting the command leaves these directories behind. The system clears its temporary files in time.
const scratch = path.format(path.join(system.tmpdir(), `unicode-luau-bench-{process.pid()}`))
const succeeded, problem = pcall(function()
	copyRepository(root, `{scratch}/interpreted`, withoutNative)
	copyRepository(root, `{scratch}/native`, allNative)
	bench({
		{ label = "interpreted", directory = `{scratch}/interpreted`, times = {} },
		{ label = "as written", directory = root, times = {} },
		{ label = "all native", directory = `{scratch}/native`, times = {} },
	}, filter)
end)
if fs.exists(scratch) then
	fs.removeDirectory(scratch, { recursive = true })
end
if not succeeded then
	io.ewrite(`{tostring(problem)}\n`)
	process.exit(1)
end

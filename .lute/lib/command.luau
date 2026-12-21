--- Shared by the commands in `.lute/`.

const fs = require("@std/fs")
const io = require("@std/io")
const path = require("@std/path")
const process = require("@std/process")

const command = {}

--- Every path the repository commands cover. Hidden paths are listed because StyLua skips them otherwise.
command.SOURCES = table.freeze({ ".config.luau", ".lute", "packages" })

--- The Lute executable running this script, so that nested commands use the same version.
command.LUTE = path.format(process.execPath())

--- Finds the repository root from any directory inside it.
function command.findRoot(): string
	local current = path.format(process.cwd())
	while not fs.exists(path.resolve(current, "rokit.toml")) do
		const parent = path.dirname(current)
		if parent == current then
			error("Run this command inside the unicode-luau repository", 0)
		end
		current = parent
	end
	return current
end

--- Runs a program from the repository root with its output shown, and returns whether it succeeded.
const function run(label: string, args: { string }): boolean
	-- Standard error is unbuffered, so labels stay in order with the output of the programs they introduce.
	io.ewrite(`> {label}\n`)
	const options: process.ProcessRunOptions = { cwd = command.findRoot(), stdio = "inherit" }
	const started, result = pcall(process.run, args, options)
	if not started then
		io.ewrite(`Could not start {args[1]}: {tostring(result)}\n`)
		return false
	end
	return result.ok
end

export type Step = { label: string, args: { string } }

--- Runs every step even when an earlier one fails, then exits non-zero if any did.
function command.runAll(steps: { read Step })
	const failed: { string } = {}
	for _, step in steps do
		if not run(step.label, step.args) then
			table.insert(failed, step.label)
		end
	end
	if #failed > 0 then
		io.ewrite(`\nFailed: {table.concat(failed, ", ")}\n`)
		process.exit(1)
	end
end

return table.freeze(command)

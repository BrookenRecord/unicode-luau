--- `lute run fuzz <target> [exhaustive|sweep] [length] [seed]`: compares a Luau package with another implementation of the
--- same algorithm, on every sequence of representative code points up to `length` long (3 by default), on every code
--- point, and on random texts. `sweep` leaves the sequences out. A seed repeats the random texts of an earlier run.
---
--- The references are Unicode's own implementation for `bidi` (`fuzz/bidi-reference`), Rust's unicode-width crate for
--- `width` (`fuzz/width-rust`), whose rules the package follows, and ICU for all others (`fuzz/icu`). `bidi` needs a C
--- compiler, `width` needs `cargo`, and the others need a C compiler, pkg-config and an ICU with this repository's
--- Unicode version.
---
--- The references are never changed, corrected or excused to make a run pass. When one differs from a package, find out
--- from the text of the standard which is right.

const fs = require("@std/fs")
const path = require("@std/path")
const process = require("@std/process")
const system = require("@std/system")

const config = require("./lib/config")
const fuzzBidi = require("./lib/fuzz-bidi")
const fuzzCasemap = require("./lib/fuzz-casemap")
const fuzzLine = require("./lib/fuzz-line")
const fuzzNormalization = require("./lib/fuzz-normalization")
const fuzzSegmentation = require("./lib/fuzz-segmentation")
const fuzzWidth = require("./lib/fuzz-width")
const inputs = require("./lib/fuzz-inputs")

type Mode = "exhaustive" | "sweep" | "random"

type Target = {
	read source: () -> inputs.Source,
	--- The results of the package for a text.
	read describe: (text: string) -> { string },
}

const RANDOM_TEXTS = 100000
const RANDOM_LENGTH = 16

const TARGETS: { [string]: Target } = {
	grapheme = fuzzSegmentation.grapheme,
	word = fuzzSegmentation.word,
	sentence = fuzzSegmentation.sentence,
	line = fuzzLine,
	bidi = fuzzBidi,
	normalization = fuzzNormalization,
	casemap = fuzzCasemap.casemap,
	titlecase = fuzzCasemap.titlecase,
	width = fuzzWidth,
}

--- For a package that differs from its reference on purpose: returns the text for which the reference must give what the
--- package gives for `text`. It is `text` itself where the two do not differ.
const FOR_REFERENCE: { [string]: (text: string) -> string } = { width = fuzzWidth.forReference }

const args = { ... }
if args[1] and (args[1] == "fuzz" or string.sub(args[1], -5) == ".luau") then
	table.remove(args, 1)
end
if args[1] == "--" then
	table.remove(args, 1)
end

const targetName = table.remove(args, 1) or ""
const target = TARGETS[targetName]
if target == nil then
	const names: { string } = {}
	for name in TARGETS do
		table.insert(names, name)
	end
	table.sort(names)
	print(`usage: lute run fuzz <{table.concat(names, "|")}> [exhaustive|sweep] [length] [seed]`)
	process.exit(2)
end

local runExhaustive = true
if args[1] == "sweep" or args[1] == "exhaustive" then
	runExhaustive = table.remove(args, 1) == "exhaustive"
end
const maxLen = tonumber(args[1]) or 3
const seed = tonumber(args[2]) or os.time()

const function quote(value: string): string
	return `"{string.gsub(value, '"', '\\"')}"`
end

const function formatDuration(seconds: number): string
	return string.format("%.2fs", seconds)
end

const function log(message: string)
	print(message)
end

const function runStep(label: string, callback: () -> ())
	log(`[fuzz] {label}`)
	const start = os.clock()
	const ok, err = pcall(callback)
	const elapsed = os.clock() - start
	if not ok then
		log(`[fuzz] {label} failed after {formatDuration(elapsed)}`)
		log(tostring(err))
		process.exit(1)
	end
	log(`[fuzz] {label} ok ({formatDuration(elapsed)})`)
end

--- Ends the run. A process that a signal ended has an exit code of 0 too, so callers look at `ok`.
const function fail(label: string, result: process.ProcessResult, elapsed: number)
	log(`[fuzz] {label} failed ({result.signal or `exit {result.exitcode}`}) after {formatDuration(elapsed)}`)
	if result.stdout ~= "" then
		print(result.stdout)
	end
	if result.stderr ~= "" then
		print(result.stderr)
	end
	process.exit(1)
end

const function runCommand(label: string, command: string, cwd: string): process.ProcessResult
	log(`[fuzz] {label}: {command}`)
	const start = os.clock()
	const result = process.system(command, { cwd = cwd })
	const elapsed = os.clock() - start
	if not result.ok then
		fail(label, result, elapsed)
	end
	log(`[fuzz] {label} ok ({formatDuration(elapsed)})`)
	return result
end

const function runDiff(label: string, leftPath: string, rightPath: string, diffPath: string, cwd: string): boolean
	const command = `diff -u {quote(leftPath)} {quote(rightPath)} > {quote(diffPath)}`
	log(`[fuzz] {label}: {command}`)
	const start = os.clock()
	const result = process.system(command, { cwd = cwd })
	const elapsed = os.clock() - start

	if result.ok then
		log(`[fuzz] {label} match ({formatDuration(elapsed)})`)
		return true
	end
	-- diff exits with 1 when the files differ, and with 2 when it could not compare them.
	if result.exitcode == 1 and result.signal == nil then
		log(`[fuzz] {label} mismatch ({formatDuration(elapsed)})`)
		log(`[fuzz] diff saved to {diffPath}`)
		return false
	end
	fail(label, result, elapsed)
	return false
end

const rootPath = process.cwd()
const root = path.format(rootPath)

const runId = `{os.time()}-{math.floor(os.clock() * 1000000)}`
const tempDir = path.join(system.tmpdir(), `unicode-luau-{targetName}-fuzz-{runId}`)
fs.createDirectory(tempDir, { makeParents = true })

const function pathString(value: path.Path): string
	return path.format(value)
end

const tempDirPath = pathString(tempDir)
log(`[fuzz] target: {targetName}`)
log(`[fuzz] temp dir: {tempDirPath}`)
log(`[fuzz] exhaustive sequences: {runExhaustive and "yes" or "no"} (maxLen={maxLen})`)
log(`[fuzz] random texts: seed {seed}`)

--- Builds the C program of a directory under `fuzz/` and returns its path.
const function buildProgram(directory: string): string
	const script = pathString(path.join(rootPath, "fuzz", directory, "build.sh"))
	const program = pathString(path.join(rootPath, "fuzz", directory, "target", directory))
	runCommand(`build-{directory}`, `sh {quote(script)} {quote(program)}`, root)
	return program
end

--- Returns the command that runs ICU.
const function buildIcu(): string
	const program = buildProgram("icu")
	const version = string.gsub(runCommand("icu-version", `{quote(program)} --version`, root).stdout, "%s+$", "")
	if version ~= config.UNICODE_VERSION then
		log(`[fuzz] this ICU implements Unicode {version}, and the packages {config.UNICODE_VERSION}`)
		process.exit(1)
	end
	return `{quote(program)} {targetName}`
end

const function cargo(project: string): string
	const manifest = pathString(path.join(rootPath, "fuzz", project, "Cargo.toml"))
	return `cargo run --quiet --release --manifest-path {quote(manifest)}`
end

const reference = if targetName == "width"
	then cargo("width-rust")
	elseif targetName == "bidi" then `{quote(buildProgram("bidi-reference"))} {quote(`{config.UNICODE_DATA_DIR}/`)}`
	else buildIcu()
const source = target.source()

const function countLines(filePath: string): number
	const count = tonumber((string.match(runCommand("count", `wc -l < {quote(filePath)}`, root).stdout, "%d+")))
	return assert(count, "wc prints a number")
end

const function runCase(mode: Mode): boolean
	const casesPath = pathString(path.join(tempDir, `cases-{mode}.txt`))
	const referencePath = pathString(path.join(tempDir, `reference-{mode}.txt`))
	const luauPath = pathString(path.join(tempDir, `luau-{mode}.txt`))
	const diffPath = pathString(path.join(tempDir, `diff-{mode}.txt`))

	runStep(`generate-{mode}`, function()
		const options: inputs.Options = if mode == "exhaustive"
			then { mode = "exhaustive", maxLen = maxLen }
			elseif mode == "sweep" then { mode = "sweep" }
			else { mode = "random", count = RANDOM_TEXTS, maxLen = RANDOM_LENGTH, seed = seed }
		inputs.writeLines(casesPath, function(writeLine)
			inputs.generate(options, source, writeLine)
		end)
	end)
	log(`[fuzz] {mode} cases: {casesPath}`)

	local sentPath = casesPath
	const forReference = FOR_REFERENCE[targetName]
	if forReference then
		sentPath = pathString(path.join(tempDir, `sent-{mode}.txt`))
		const changed = inputs.rewriteFile(casesPath, sentPath, forReference)
		log(`[fuzz] {mode}: {changed} texts rewritten for the reference, where the package differs from it on purpose`)
	end
	runCommand(`reference-{mode}`, `{reference} < {quote(sentPath)} > {quote(referencePath)}`, root)
	log(`[fuzz] {mode} reference output: {referencePath}`)
	const cases, answers = countLines(casesPath), countLines(referencePath)
	if cases == 0 or cases ~= answers then
		log(`[fuzz] {mode}: the reference gave {answers} answers for {cases} texts`)
		process.exit(1)
	end
	log(`[fuzz] {mode}: {cases} texts`)

	runStep(`luau-{mode}`, function()
		inputs.processFile(casesPath, luauPath, target.describe, forReference)
	end)
	log(`[fuzz] {mode} luau output: {luauPath}`)

	return runDiff(mode, referencePath, luauPath, diffPath, root)
end

local allOk = true

for _, mode in { "exhaustive", "sweep", "random" } :: { Mode } do
	if mode == "exhaustive" and not runExhaustive then
		continue
	end
	if not runCase(mode) then
		allOk = false
	end
end

if allOk then
	fs.removeDirectory(tempDir, { recursive = true })
	log("[fuzz] all comparisons passed")
else
	process.exit(1)
end

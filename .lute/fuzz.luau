--- `lute run fuzz <target> [exhaustive|sweep] [length] [seed]`: compares a Luau package with another implementation of the
--- same algorithm, on every sequence of representative code points up to `length` long (3 by default), on every code
--- point, and on random texts. `sweep` leaves the sequences out. A seed repeats the random texts of an earlier run.
---
--- `grapheme`, `word`, `sentence`, `line`, `bidi`, `normalization` and `casemap` are compared with ICU (`fuzz/icu`),
--- which needs a C compiler, pkg-config and an ICU with this repository's Unicode version. `width` is compared with
--- Rust's unicode-width crate (`fuzz/width-rust`), whose rules the package follows, and needs `cargo`.
---
--- ICU makes rare mistakes in bidi: after a closing bracket with a mark, for an unmatched PDI in an override, and in text
--- of several paragraphs. So when a bidi text differs from ICU, Rust's unicode-bidi crate (`fuzz/bidi-rust`, needs
--- `cargo`) is asked too, and the text fails unless the crate gives the package's answer. The crate makes other mistakes,
--- for brackets around isolates, so a long random text can meet one of each and fail although the package is right. CI
--- therefore uses a fixed seed for bidi. Every other target must match its reference.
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
	casemap = fuzzCasemap,
	width = fuzzWidth,
}

--- The Cargo project under `fuzz/` that is asked about texts that differ from the reference, and the arguments
--- that check it against the official test file.
const SECOND_OPINIONS: { [string]: { project: string, selfCheck: string } } = {
	bidi = { project = "bidi-rust", selfCheck = "--conformance unicode-data/BidiCharacterTest.txt" },
}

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

const function runCommand(label: string, command: string, cwd: string)
	log(`[fuzz] {label}: {command}`)
	const start = os.clock()
	const result = process.system(command, { cwd = cwd })
	const elapsed = os.clock() - start
	if result.exitcode ~= 0 then
		log(`[fuzz] {label} failed (exit {result.exitcode}) after {formatDuration(elapsed)}`)
		if result.stdout ~= "" then
			print(result.stdout)
		end
		if result.stderr ~= "" then
			print(result.stderr)
		end
		process.exit(result.exitcode)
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

	if result.exitcode == 0 then
		log(`[fuzz] {label} match ({formatDuration(elapsed)})`)
		return true
	end

	if result.exitcode == 1 then
		log(`[fuzz] {label} mismatch ({formatDuration(elapsed)})`)
		log(`[fuzz] diff saved to {diffPath}`)
		return false
	end

	log(`[fuzz] {label} failed (exit {result.exitcode}) after {formatDuration(elapsed)}`)
	if result.stdout ~= "" then
		print(result.stdout)
	end
	if result.stderr ~= "" then
		print(result.stderr)
	end
	process.exit(result.exitcode)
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

--- Builds `fuzz/icu` and returns the command that runs it.
const function buildIcu(): string
	const script = pathString(path.join(rootPath, "fuzz", "icu", "build.sh"))
	const program = pathString(path.join(rootPath, "fuzz", "icu", "target", "icu-fuzz"))
	runCommand("build-icu", `sh {quote(script)} {quote(program)}`, root)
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

const reference = if targetName == "width" then cargo("width-rust") else buildIcu()
const source = target.source()

const function readLines(filePath: string): { string }
	return string.split(fs.readFileToString(filePath), "\n")
end

--- Whether a second reference gives the package's answer for every text where the first does not.
const function secondOpinionAgrees(casesPath: string, referencePath: string, luauPath: string): boolean
	const second = SECOND_OPINIONS[targetName]
	if second == nil then
		return false
	end
	const command = cargo(second.project)
	const secondPath = pathString(path.join(tempDir, "second-opinion.txt"))
	runCommand("second-opinion-self-check", `{command} -- {second.selfCheck}`, root)
	runCommand("second-opinion", `{command} < {quote(casesPath)} > {quote(secondPath)}`, root)
	const expected, answers = readLines(referencePath), readLines(secondPath)
	local differing, unsupported = 0, 0
	for position, line in readLines(luauPath) do
		if line ~= expected[position] then
			differing += 1
			if line ~= answers[position] then
				unsupported += 1
				log(`[fuzz] both references differ from the package: {line}`)
			end
		end
	end
	log(`[fuzz] {differing} texts differ from ICU, and {unsupported} of them from {second.project} too`)
	return unsupported == 0
end

const function runCase(mode: Mode)
	const casesPath = pathString(path.join(tempDir, `cases-{mode}.txt`))
	const referencePath = pathString(path.join(tempDir, `reference-{mode}.txt`))
	const luauPath = pathString(path.join(tempDir, `luau-{mode}.txt`))
	const diffPath = pathString(path.join(tempDir, `diff-{mode}.txt`))

	runStep(`generate-{mode}`, function()
		const handle = fs.open(casesPath, "w+")
		const options: inputs.Options = if mode == "exhaustive"
			then { mode = "exhaustive", maxLen = maxLen }
			elseif mode == "sweep" then { mode = "sweep" }
			else { mode = "random", count = RANDOM_TEXTS, maxLen = RANDOM_LENGTH, seed = seed }
		inputs.generate(options, source, function(line)
			fs.write(handle, line .. "\n")
		end)
		fs.close(handle)
	end)
	log(`[fuzz] {mode} cases: {casesPath}`)

	runCommand(`reference-{mode}`, `{reference} < {quote(casesPath)} > {quote(referencePath)}`, root)
	log(`[fuzz] {mode} reference output: {referencePath}`)

	runStep(`luau-{mode}`, function()
		inputs.processFile(casesPath, luauPath, target.describe)
	end)
	log(`[fuzz] {mode} luau output: {luauPath}`)

	return runDiff(mode, referencePath, luauPath, diffPath, root)
		or secondOpinionAgrees(casesPath, referencePath, luauPath)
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
	log("[fuzz] all comparisons passed")
else
	process.exit(1)
end

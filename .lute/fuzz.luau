--- `lute run fuzz [word|line|bidi|normalization|casemap|width] [exhaustive] [length]`: compares the Luau packages with a Rust
--- implementation of the same algorithm, on every sequence of representative code points up to `length` long (5 by
--- default) and on every single code point. `word` compares word boundaries with the `unicode-segmentation` crate
--- (`fuzz/word-rust`), and is the default. `line` compares line break opportunities with ICU4X (`fuzz/line-rust`),
--- after checking ICU4X against LineBreakTest.txt, and adds random texts. `bidi` compares embedding levels and visual
--- order with the `unicode-bidi` crate (`fuzz/bidi-rust`), after checking it against BidiCharacterTest.txt, and adds
--- random texts. `normalization` compares NFC, NFD, NFKC and NFKD with ICU4X (`fuzz/normalization-rust`), after
--- checking ICU4X against NormalizationTest.txt, and adds random texts. `casemap` compares lowercase, uppercase, title
--- case and case folding with ICU4X (`fuzz/casemap-rust`), after checking ICU4X against UnicodeData.txt and
--- CaseFolding.txt, and adds random texts. `width` compares string and code point widths with the `unicode-width` crate
--- (`fuzz/width-rust`), and adds random texts.

const fs = require("@std/fs")
const path = require("@std/path")
const process = require("@std/process")
const system = require("@std/system")

const fuzzBidi = require("./lib/fuzz-bidi")
const fuzzCasemap = require("./lib/fuzz-casemap")
const fuzzLine = require("./lib/fuzz-line")
const fuzzNormalization = require("./lib/fuzz-normalization")
const fuzzWidth = require("./lib/fuzz-width")
const fuzzWord = require("./lib/fuzz-word")

type Mode = "exhaustive" | "sweep" | "random"

type Target = {
	--- The Cargo project under `fuzz/`.
	manifest: string,
	generate: (mode: Mode, maxLen: number, seed: number, writeLine: (string) -> ()) -> (),
	processFile: (inputPath: string, outputPath: string) -> (),
	--- Arguments for a run of the Rust program that checks it against the official test file, if it has one.
	selfCheck: { string }?,
	modes: { Mode },
}

const TARGETS: { [string]: Target } = {
	word = {
		manifest = "word-rust",
		generate = function(mode, maxLen, _seed, writeLine)
			if mode == "exhaustive" then
				fuzzWord.generate({ mode = "exhaustive", maxLen = maxLen }, writeLine)
			else
				fuzzWord.generate({ mode = "sweep" }, writeLine)
			end
		end,
		processFile = fuzzWord.processFile,
		modes = { "exhaustive", "sweep" },
	},
	line = {
		manifest = "line-rust",
		generate = function(mode, maxLen, seed, writeLine)
			if mode == "exhaustive" then
				fuzzLine.generate({ mode = "exhaustive", maxLen = maxLen }, writeLine)
			elseif mode == "sweep" then
				fuzzLine.generate({ mode = "sweep" }, writeLine)
			else
				fuzzLine.generate({ mode = "random", count = 20000, maxLen = 16, seed = seed }, writeLine)
			end
		end,
		processFile = fuzzLine.processFile,
		selfCheck = { "--conformance", "unicode-data/auxiliary/LineBreakTest.txt" },
		modes = { "exhaustive", "sweep", "random" },
	},
	bidi = {
		manifest = "bidi-rust",
		generate = function(mode, maxLen, seed, writeLine)
			if mode == "exhaustive" then
				fuzzBidi.generate({ mode = "exhaustive", maxLen = maxLen }, writeLine)
			elseif mode == "sweep" then
				fuzzBidi.generate({ mode = "sweep" }, writeLine)
			else
				fuzzBidi.generate({ mode = "random", count = 20000, maxLen = 16, seed = seed }, writeLine)
			end
		end,
		processFile = fuzzBidi.processFile,
		selfCheck = { "--conformance", "unicode-data/BidiCharacterTest.txt" },
		modes = { "exhaustive", "sweep", "random" },
	},
	normalization = {
		manifest = "normalization-rust",
		generate = function(mode, maxLen, seed, writeLine)
			if mode == "exhaustive" then
				fuzzNormalization.generate({ mode = "exhaustive", maxLen = maxLen }, writeLine)
			elseif mode == "sweep" then
				fuzzNormalization.generate({ mode = "sweep" }, writeLine)
			else
				fuzzNormalization.generate({ mode = "random", count = 20000, maxLen = 16, seed = seed }, writeLine)
			end
		end,
		processFile = fuzzNormalization.processFile,
		selfCheck = { "--conformance", "unicode-data/NormalizationTest.txt" },
		modes = { "exhaustive", "sweep", "random" },
	},
	casemap = {
		manifest = "casemap-rust",
		generate = function(mode, maxLen, seed, writeLine)
			if mode == "exhaustive" then
				fuzzCasemap.generate({ mode = "exhaustive", maxLen = maxLen }, writeLine)
			elseif mode == "sweep" then
				fuzzCasemap.generate({ mode = "sweep" }, writeLine)
			else
				fuzzCasemap.generate({ mode = "random", count = 20000, maxLen = 16, seed = seed }, writeLine)
			end
		end,
		processFile = fuzzCasemap.processFile,
		selfCheck = { "--conformance", "unicode-data" },
		modes = { "exhaustive", "sweep", "random" },
	},
	width = {
		manifest = "width-rust",
		generate = function(mode, maxLen, seed, writeLine)
			if mode == "exhaustive" then
				fuzzWidth.generate({ mode = "exhaustive", maxLen = maxLen }, writeLine)
			elseif mode == "sweep" then
				fuzzWidth.generate({ mode = "sweep" }, writeLine)
			else
				fuzzWidth.generate({ mode = "random", count = 20000, maxLen = 16, seed = seed }, writeLine)
			end
		end,
		processFile = fuzzWidth.processFile,
		modes = { "exhaustive", "sweep", "random" },
	},
}

const args = { ... }
if args[1] and (args[1] == "fuzz" or string.sub(args[1], -5) == ".luau") then
	table.remove(args, 1)
end
if args[1] == "--" then
	table.remove(args, 1)
end

local targetName = "word"
if args[1] and TARGETS[args[1]] then
	targetName = table.remove(args, 1) :: string
end
const target = TARGETS[targetName]

const mode = args[1]
local maxLen = 5
local runExhaustive = true

if mode == "sweep" then
	runExhaustive = false
else
	const parsed = tonumber(mode) or tonumber(args[2])
	if parsed ~= nil then
		maxLen = parsed
	end
end

const seed = os.time()
math.randomseed(seed)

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

const runId = `{os.time()}-{math.random(1000, 9999)}`
const tempDir = path.join(system.tmpdir(), `unicode-luau-{targetName}-fuzz-{runId}`)
fs.createDirectory(tempDir, { makeParents = true })

const function pathString(value: path.Path): string
	return path.format(value)
end

const tempDirPath = pathString(tempDir)
const manifestPath = pathString(path.join(rootPath, "fuzz", target.manifest, "Cargo.toml"))
log(`[fuzz] target: {targetName}`)
log(`[fuzz] temp dir: {tempDirPath}`)
log(`[fuzz] exhaustive sequences: {runExhaustive and "yes" or "no"} (maxLen={maxLen})`)
for _, targetMode in target.modes do
	if targetMode == "random" then
		log(`[fuzz] random texts: seed {seed}`)
	end
end

const cargo = `cargo run --quiet --release --manifest-path {quote(manifestPath)}`

if target.selfCheck then
	const selfCheck = table.concat(target.selfCheck, " ")
	runCommand("rust-self-check", `{cargo} -- {selfCheck}`, root)
end

const function runCase(mode: Mode)
	const casesPath = pathString(path.join(tempDir, `cases-{mode}.txt`))
	const rustPath = pathString(path.join(tempDir, `rust-{mode}.txt`))
	const luauPath = pathString(path.join(tempDir, `luau-{mode}.txt`))
	const diffPath = pathString(path.join(tempDir, `diff-{mode}.txt`))

	runStep(`generate-{mode}`, function()
		const handle = fs.open(casesPath, "w+")
		target.generate(mode, maxLen, seed, function(line)
			fs.write(handle, line .. "\n")
		end)
		fs.close(handle)
	end)
	log(`[fuzz] {mode} cases: {casesPath}`)

	runCommand(`rust-{mode}`, `{cargo} < {quote(casesPath)} > {quote(rustPath)}`, root)
	log(`[fuzz] {mode} rust output: {rustPath}`)

	runStep(`luau-{mode}`, function()
		target.processFile(casesPath, luauPath)
	end)
	log(`[fuzz] {mode} luau output: {luauPath}`)

	return runDiff(mode, rustPath, luauPath, diffPath, root)
end

local allOk = true

for _, mode in target.modes do
	if mode == "exhaustive" and not runExhaustive then
		continue
	end
	if not runCase(mode) then
		allOk = false
	end
end

if allOk then
	log("[fuzz] all comparisons matched")
else
	process.exit(1)
end

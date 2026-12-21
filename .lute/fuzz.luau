-- Run with: lute run fuzz -- exhaustive 5

const fs = require("@std/fs")
const path = require("@std/path")
const process = require("@std/process")
const system = require("@std/system")

const fuzz = require("./lib/fuzz-word")

const args = { ... }
if args[1] and (args[1] == "fuzz" or string.sub(args[1], -5) == ".luau") then
	table.remove(args, 1)
end
if args[1] == "--" then
	table.remove(args, 1)
end

const mode = args[1]
local maxLen = 5
local runExhaustive = true
const runSweep = true

if mode == "sweep" then
	runExhaustive = false
else
	const parsed = tonumber(mode) or tonumber(args[2])
	if parsed ~= nil then
		maxLen = parsed
	end
end

math.randomseed(os.time())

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
const tempDir = path.join(system.tmpdir(), `segmenter-word-fuzz-{runId}`)
fs.createDirectory(tempDir, { makeParents = true })

const function pathString(value: path.Path): string
	return path.format(value)
end

const tempDirPath = pathString(tempDir)
log(`[fuzz] temp dir: {tempDirPath}`)
log(`[fuzz] exhaustive sequences: {runExhaustive and "yes" or "no"} (maxLen={maxLen})`)
log(`[fuzz] codepoint sweep: {runSweep and "yes" or "no"}`)

const function runCase(label: string, options: { mode: "exhaustive" | "sweep", maxLen: number? })
	const casesPath = pathString(path.join(tempDir, `cases-{label}.txt`))
	const rustPath = pathString(path.join(tempDir, `rust-{label}.txt`))
	const luauPath = pathString(path.join(tempDir, `luau-{label}.txt`))
	const diffPath = pathString(path.join(tempDir, `diff-{label}.txt`))

	const manifestPath = pathString(path.join(rootPath, "fuzz", "word-rust", "Cargo.toml"))

	runStep(`generate-{label}`, function()
		const handle = fs.open(casesPath, "w+")
		if options.mode == "exhaustive" then
			fuzz.generate({ mode = "exhaustive", maxLen = options.maxLen }, function(line)
				fs.write(handle, line .. "\n")
			end)
		else
			fuzz.generate({ mode = "sweep" }, function(line)
				fs.write(handle, line .. "\n")
			end)
		end
		fs.close(handle)
	end)
	log(`[fuzz] {label} cases: {casesPath}`)

	const rustCmd = `cargo run --manifest-path {quote(manifestPath)} < {quote(casesPath)} > {quote(rustPath)}`
	runCommand(`rust-{label}`, rustCmd, root)
	log(`[fuzz] {label} rust output: {rustPath}`)

	runStep(`luau-{label}`, function()
		fuzz.processFile(casesPath, luauPath)
	end)
	log(`[fuzz] {label} luau output: {luauPath}`)

	return runDiff(label, rustPath, luauPath, diffPath, root)
end

local allOk = true

if runExhaustive then
	if not runCase("exhaustive", { mode = "exhaustive", maxLen = maxLen }) then
		allOk = false
	end
end

if runSweep then
	if not runCase("sweep", { mode = "sweep" }) then
		allOk = false
	end
end

if allOk then
	log("[fuzz] all comparisons matched")
else
	process.exit(1)
end

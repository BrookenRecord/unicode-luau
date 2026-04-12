-- Run with: lute run fuzz -- exhaustive 5

local fs = require("@std/fs")
local path = require("@std/path")
local process = require("@std/process")
local system = require("@std/system")

local fuzz = require("./lib/fuzz-word")

local args = { ... }
if args[1] and (args[1] == "fuzz" or string.sub(args[1], -5) == ".luau") then
	table.remove(args, 1)
end
if args[1] == "--" then
	table.remove(args, 1)
end

local mode = args[1]
local maxLen = 5
local runExhaustive = true
local runSweep = true

if mode == "sweep" then
	runExhaustive = false
else
	local parsed = tonumber(mode) or tonumber(args[2])
	if parsed ~= nil then
		maxLen = parsed
	end
end

math.randomseed(os.time())

local function quote(value: string): string
	return `"{string.gsub(value, '"', '\\"')}"`
end

local function formatDuration(seconds: number): string
	return string.format("%.2fs", seconds)
end

local function log(message: string)
	print(message)
end

local function runStep(label: string, callback: () -> ())
	log(`[fuzz] {label}`)
	local start = os.clock()
	local pcallAny: any = pcall
	local ok, err = pcallAny(callback)
	local elapsed = os.clock() - start
	if not ok then
		log(`[fuzz] {label} failed after {formatDuration(elapsed)}`)
		log(tostring(err))
		process.exit(1)
	end
	log(`[fuzz] {label} ok ({formatDuration(elapsed)})`)
end

local function runCommand(label: string, command: string, cwd: string)
	log(`[fuzz] {label}: {command}`)
	local start = os.clock()
	local result = process.system(command, { cwd = cwd })
	local elapsed = os.clock() - start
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

local function runDiff(label: string, leftPath: string, rightPath: string, diffPath: string, cwd: string): boolean
	local command = `diff -u {quote(leftPath)} {quote(rightPath)} > {quote(diffPath)}`
	log(`[fuzz] {label}: {command}`)
	local start = os.clock()
	local result = process.system(command, { cwd = cwd })
	local elapsed = os.clock() - start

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

local rootPath = process.cwd()
local root = path.format(rootPath)

local runId = `{os.time()}-{math.random(1000, 9999)}`
local tempDir = path.join(system.tmpdir(), `segmenter-word-fuzz-{runId}`)
fs.createDirectory(tempDir, { makeParents = true })

local function pathString(value: path.Path): string
	return path.format(value)
end

local tempDirPath = pathString(tempDir)
log(`[fuzz] temp dir: {tempDirPath}`)
log(`[fuzz] exhaustive sequences: {runExhaustive and "yes" or "no"} (maxLen={maxLen})`)
log(`[fuzz] codepoint sweep: {runSweep and "yes" or "no"}`)

local function runCase(label: string, options: { mode: "exhaustive" | "sweep", maxLen: number? })
	local casesPath = pathString(path.join(tempDir, `cases-{label}.txt`))
	local rustPath = pathString(path.join(tempDir, `rust-{label}.txt`))
	local luauPath = pathString(path.join(tempDir, `luau-{label}.txt`))
	local diffPath = pathString(path.join(tempDir, `diff-{label}.txt`))

	local manifestPath = pathString(path.join(rootPath, "tools", "word-fuzz-rust", "Cargo.toml"))

	runStep(`generate-{label}`, function()
		local handle = fs.open(casesPath, "w+")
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

	local rustCmd =
		`cargo run --manifest-path {quote(manifestPath)} < {quote(casesPath)} > {quote(rustPath)}`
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

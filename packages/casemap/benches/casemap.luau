--- Times case mapping on a few kinds of text. `lute run bench` runs this several times and combines the results.
--- Prints a line for each case: its name and the median time in microseconds, separated by a tab. The arguments are the
--- path of this script and, optionally, text that the names of the cases to run must contain.

const casemap = require("../src")

local _, filter = ...
if filter == "" then
	filter = nil
end

const SAMPLES = 11
--- About how many bytes each text has, so that one sample takes long enough for the clock.
const TEXT_BYTES = 16 * 1024
--- A line as long as a text field holds, mapped again on every keystroke.
const LINE_BYTES = 80
const LINE_CALLS = 200

--- Pieces of text that each corpus repeats. ASCII takes the shortcut except in title case; accented Latin and Greek
--- change most letters; German has one-to-many mappings; Chinese has no case, so nothing changes.
const CORPORA = {
	{
		name = "ascii prose",
		pieces = {
			"The quick brown fox jumps over the lazy dog. ",
			"It's a well-known fact (isn't it?), costing $12.50. ",
		},
	},
	{
		name = "latin",
		pieces = {
			"Caf\u{E9} cr\u{E8}me br\u{FB}l\u{E9}e, na\u{EF}ve fa\u{E7}ade. ",
			"\u{C5}ngstr\u{F6}m, se\u{F1}or, \u{FC}ber stra\u{DF}e. ",
		},
	},
	{
		name = "greek",
		pieces = {
			"\u{39F}\u{394}\u{3A5}\u{3A3}\u{3A3}\u{395}\u{3A5}\u{3A3} \u{3BA}\u{3B1}\u{3B9} \u{3A0}\u{3B7}\u{3BD}\u{3B5}\u{3BB}\u{3CC}\u{3C0}\u{3B7}. ",
			"\u{393}\u{3B5}\u{3B9}\u{3AC} \u{3C3}\u{3BF}\u{3C5} \u{39A}\u{3CC}\u{3C3}\u{3BC}\u{3B5}. ",
		},
	},
	{
		name = "chinese",
		pieces = {
			"\u{4F60}\u{597D}\u{FF0C}\u{4E16}\u{754C}\u{3002}",
			"\u{6211}\u{4EEC}\u{5B66}\u{4E60}\u{4E2D}\u{6587}\u{3002}",
		},
	},
}

const function buildText(pieces: { string }, bytes: number): string
	const parts = {}
	local length = 0
	local index = 0
	while length < bytes do
		const piece = pieces[index % #pieces + 1]
		table.insert(parts, piece)
		length += #piece
		index += 1
	end
	return table.concat(parts)
end

const function median(times: { number }): number
	table.sort(times)
	return times[(#times + 1) // 2]
end

--- Returns the median time of `run` in microseconds. Each run must return a count, so that the work cannot be skipped.
const function measure(run: () -> number): number
	const expected = run()
	assert(expected > 0, "the benchmark did no work")
	const times = table.create(SAMPLES, 0)
	for index = 1, SAMPLES do
		const start = os.clock()
		const count = run()
		times[index] = (os.clock() - start) * 1e6
		assert(count == expected, "the benchmark gave different results")
	end
	return median(times)
end

const CASES: { { name: string, run: (text: string) -> number } } = {
	{
		name = "lower",
		run = function(text)
			return #casemap.lower(text)
		end,
	},
	{
		name = "upper",
		run = function(text)
			return #casemap.upper(text)
		end,
	},
	{
		name = "title",
		run = function(text)
			return #casemap.title(text)
		end,
	},
	{
		name = "fold",
		run = function(text)
			return #casemap.fold(text)
		end,
	},
}

const function report(name: string, run: () -> number)
	if filter == nil or string.find(name, filter, 1, true) then
		print(`{name}\t{measure(run)}`)
	end
end

for _, corpus in CORPORA do
	const text = buildText(corpus.pieces, TEXT_BYTES)
	for _, case in CASES do
		report(`casemap {corpus.name}: {case.name}`, function()
			return case.run(text)
		end)
	end
end

-- The cost of one short line, as an editor pays on each keystroke: mostly the fixed cost of a call.
const line = buildText(CORPORA[2].pieces, LINE_BYTES)
report(`casemap {CORPORA[2].name}: {LINE_CALLS} lines fold`, function()
	local total = 0
	for _ = 1, LINE_CALLS do
		total += #casemap.fold(line)
	end
	return total
end)

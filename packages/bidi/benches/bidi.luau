--- Times the bidi algorithm on a few kinds of text. `lute run bench` runs this several times and combines the results.
--- Prints a line for each case: its name and the median time in microseconds, separated by a tab. The arguments are the
--- path of this script and, optionally, text that the names of the cases to run must contain.

const bidi = require("../src")

local _, filter = ...
if filter == "" then
	filter = nil
end

const SAMPLES = 11
--- About how many bytes each text has, so that one sample takes long enough for the clock.
const TEXT_BYTES = 16 * 1024
--- A line as long as a text field holds, analyzed and reordered again on every keystroke.
const LINE_BYTES = 80
const LINE_CALLS = 200

--- Pieces of text that each corpus repeats. ASCII takes the left-to-right shortcut; the others run every rule: Hebrew
--- with English words and numbers (W rules, N1), Arabic with digits and brackets (W2, N0), and isolates and embeddings
--- (X1 to X10).
const CORPORA = {
	{
		name = "ascii prose",
		pieces = {
			"The quick brown fox jumps over the lazy dog. ",
			"It's a well-known fact (isn't it?), costing $12.50. ",
		},
	},
	{
		name = "hebrew with english",
		pieces = {
			"\u{05E9}\u{05DC}\u{05D5}\u{05DD} world, ",
			"\u{05D6}\u{05D4} 3.14 \u{05D5}\u{05D2}\u{05DD} 42%. ",
			'\u{05D4}\u{05E1}\u{05E4}\u{05E8} "Bidi" \u{05D8}\u{05D5}\u{05D1}! ',
		},
	},
	{
		name = "arabic with numbers",
		pieces = {
			"\u{0645}\u{0631}\u{062D}\u{0628}\u{0627} (\u{0628}\u{0627}\u{0644}\u{0639}\u{0627}\u{0644}\u{0645}) ",
			"\u{0661}\u{0662}\u{0663} - 456 [\u{0627}\u{0644}\u{0643}\u{062A}\u{0627}\u{0628}]. ",
		},
	},
	{
		name = "isolates",
		pieces = {
			"\u{05D0} \u{2066}user: abc\u{2069} \u{05D1} ",
			"\u{202B}text \u{05D2}\u{202C} \u{2068}\u{05D3}123\u{2069}. ",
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

--- The number of visual runs in every paragraph of the analysis, laid out as one line each.
const function countRuns(info: bidi.BidiInfo): number
	local total = 0
	for _, paragraph in info.paragraphs do
		total += #bidi.visualRuns(info, paragraph.index, paragraph.finish)
	end
	return total
end

const CASES: { { name: string, run: (text: string) -> number } } = {
	{
		name = "analyze",
		run = function(text)
			return #bidi.analyze(text).paragraphs
		end,
	},
	{
		name = "runs",
		run = function(text)
			return countRuns(bidi.analyze(text))
		end,
	},
	{
		name = "order",
		run = function(text)
			return #bidi.visualOrder(bidi.analyze(text), 1, #text)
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
		report(`bidi {corpus.name}: {case.name}`, function()
			return case.run(text)
		end)
	end
end

-- The cost of one short line, as an editor pays on each keystroke: mostly the fixed cost of a call.
for _, corpus in { CORPORA[1], CORPORA[2] } do
	const line = buildText(corpus.pieces, LINE_BYTES)
	report(`bidi {corpus.name}: {LINE_CALLS} lines`, function()
		local total = 0
		for _ = 1, LINE_CALLS do
			total += countRuns(bidi.analyze(line))
		end
		return total
	end)
end

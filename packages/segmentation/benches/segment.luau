--- Times segmentation of a few kinds of text. `lute run bench` runs this several times and combines the results. Prints a
--- line for each case: its name and the median time in microseconds, separated by a tab. The arguments are the path of
--- this script and, optionally, text that the names of the cases to run must contain.

const segmenter = require("../src")

local _, filter = ...
if filter == "" then
	filter = nil
end

const SAMPLES = 11
--- About how many bytes each text has, so that one sample takes long enough for the clock.
const TEXT_BYTES = 16 * 1024

--- Pieces of text that each corpus repeats. Each exercises different rules: ASCII fast paths, combining marks, Indic
--- conjuncts (GB9c), emoji ZWJ sequences and flags (GB11, GB12), ideographs, and sentence terminators.
const CORPORA = {
	{
		name = "ascii prose",
		pieces = {
			"The quick brown fox jumps over the lazy dog. ",
			"It's 3.14 o'clock, isn't it? ",
			'He said "wait"; she didn\'t. ',
			"Version 2.0.1 shipped on 2026-12-21!\n",
		},
	},
	{
		name = "latin with marks",
		pieces = {
			"Crème brûlée, façade, naïve café. ",
			"Ångström e\u{301}te\u{301} Ŝ\u{323}. ",
			"Zürich – Ærø – Øresund. ",
		},
	},
	{
		name = "cjk",
		pieces = {
			"\u{65E5}\u{672C}\u{8A9E}\u{306E}\u{6587}\u{7AE0}\u{3002}",
			"\u{30AB}\u{30BF}\u{30AB}\u{30CA}\u{3068}\u{3072}\u{3089}\u{304C}\u{306A}\u{3002}",
			"\u{4E2D}\u{6587}\u{FF0C}\u{6C49}\u{5B57}\u{3002}",
		},
	},
	{
		name = "emoji",
		pieces = {
			"\u{1F469}\u{200D}\u{1F469}\u{200D}\u{1F467}\u{200D}\u{1F466} ",
			"\u{1F1EF}\u{1F1F5}\u{1F1FA}\u{1F1F8} ",
			"\u{1F44D}\u{1F3FD} \u{2764}\u{FE0F} ",
			"\u{1F3F3}\u{FE0F}\u{200D}\u{1F308} ok! ",
		},
	},
	{
		name = "devanagari",
		pieces = {
			"\u{0928}\u{092E}\u{0938}\u{094D}\u{0924}\u{0947} \u{0926}\u{0941}\u{0928}\u{093F}\u{092F}\u{093E}\u{0964} ",
			"\u{0915}\u{094D}\u{0937}\u{0924}\u{094D}\u{0930}\u{093F}\u{092F} \u{0936}\u{094D}\u{0930}\u{0940}\u{0964} ",
		},
	},
	{
		name = "mixed",
		pieces = {
			"Hello \u{4E16}\u{754C}! ",
			"\u{0645}\u{0631}\u{062D}\u{0628}\u{0627} \u{0628}\u{0627}\u{0644}\u{0639}\u{0627}\u{0644}\u{0645}. ",
			"\u{1F600} caf\u{E9}. ",
			"\u{0928}\u{092E}\u{0938}\u{094D}\u{0924}\u{0947}. ",
			"\u{0E2A}\u{0E27}\u{0E31}\u{0E2A}\u{0E14}\u{0E35} ",
		},
	},
}

const function buildText(pieces: { string }): string
	const parts = {}
	local length = 0
	local index = 0
	while length < TEXT_BYTES do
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
		name = "graphemes",
		run = function(text)
			return #segmenter.graphemes(text)
		end,
	},
	{
		name = "words",
		run = function(text)
			return #segmenter.words(text)
		end,
	},
	{
		name = "sentences",
		run = function(text)
			return #segmenter.sentences(text)
		end,
	},
}

for _, corpus in CORPORA do
	const text = buildText(corpus.pieces)
	for _, case in CASES do
		const name = `{corpus.name}: {case.name}`
		if filter == nil or string.find(name, filter, 1, true) then
			print(`{name}\t{measure(function()
				return case.run(text)
			end)}`)
		end
	end
end

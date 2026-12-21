--- Times normalization on a few kinds of text. `lute run bench` runs this several times and combines the results.
--- Prints a line for each case: its name and the median time in microseconds, separated by a tab. The arguments are the
--- path of this script and, optionally, text that the names of the cases to run must contain.

const normalization = require("../src")

local _, filter = ...
if filter == "" then
	filter = nil
end

const SAMPLES = 11
--- About how many bytes each text has, so that one sample takes long enough for the clock.
const TEXT_BYTES = 16 * 1024
--- A line as long as a text field holds, normalized again on every keystroke.
const LINE_BYTES = 80
const LINE_CALLS = 200

--- Pieces of text that each corpus repeats. ASCII takes the shortcut; accented Latin in NFC passes the quick check;
--- the same text in NFD composes; Vietnamese stacks marks that reorder and compose; Hangul decomposes and composes by
--- arithmetic; and full-width and compatibility characters decompose only in NFKC and NFKD.
const CORPORA = {
	{
		name = "ascii prose",
		pieces = {
			"The quick brown fox jumps over the lazy dog. ",
			"It's a well-known fact (isn't it?), costing $12.50. ",
		},
	},
	{
		name = "latin nfc",
		pieces = {
			"Caf\u{E9} cr\u{E8}me br\u{FB}l\u{E9}e, na\u{EF}ve fa\u{E7}ade. ",
			"\u{C5}ngstr\u{F6}m, se\u{F1}or, \u{FC}ber stra\u{DF}e. ",
		},
	},
	{
		name = "latin nfd",
		pieces = {
			"Cafe\u{301} cre\u{300}me bru\u{302}le\u{301}e, nai\u{308}ve fac\u{327}ade. ",
			"A\u{30A}ngstro\u{308}m, sen\u{303}or, u\u{308}ber stra\u{DF}e. ",
		},
	},
	{
		name = "vietnamese nfd",
		pieces = {
			"Tie\u{302}\u{301}ng Vie\u{323}\u{302}t co\u{301} da\u{302}\u{301}u. ",
			"Ngu\u{31B}o\u{31B}\u{300}i ta ho\u{323}c ma\u{303}i. ",
		},
	},
	{
		name = "hangul",
		pieces = {
			"\u{D55C}\u{AD6D}\u{C5B4} \u{D14D}\u{C2A4}\u{D2B8} ",
			"\u{1100}\u{1161}\u{11A8} \u{1102}\u{1161} \u{1103}\u{1161}\u{11AF}. ",
		},
	},
	{
		name = "compatibility",
		pieces = {
			"\u{FF21}\u{FF42}\u{FF43} \u{FB01}le \u{2460}\u{2461} ",
			"\u{3300} \u{33A1} \u{FF11}\u{FF12}\u{FF13} x\u{B2}. ",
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
		name = "nfc",
		run = function(text)
			return #normalization.nfc(text)
		end,
	},
	{
		name = "nfd",
		run = function(text)
			return #normalization.nfd(text)
		end,
	},
	{
		name = "nfkc",
		run = function(text)
			return #normalization.nfkc(text)
		end,
	},
	{
		name = "isNormalized nfc",
		run = function(text)
			return if normalization.isNormalized(text, "NFC") then 1 else 2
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
		report(`normalization {corpus.name}: {case.name}`, function()
			return case.run(text)
		end)
	end
end

-- The cost of one short line, as an editor pays on each keystroke: mostly the fixed cost of a call.
for _, corpus in { CORPORA[2], CORPORA[3] } do
	const line = buildText(corpus.pieces, LINE_BYTES)
	report(`normalization {corpus.name}: {LINE_CALLS} lines nfc`, function()
		local total = 0
		for _ = 1, LINE_CALLS do
			total += #normalization.nfc(line)
		end
		return total
	end)
end

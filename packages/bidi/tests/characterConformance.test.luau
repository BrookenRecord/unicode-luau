--- Every case of BidiCharacterTest.txt. Never skip or edit a case to make it pass.

const test = require("@std/test")

const conformance = require("./conformance")
const unicodeData = require("./unicodeData")

const CASES_PER_TEST = 1000
const DIRECTIONS: { [string]: "ltr" | "rtl" | "auto" } = { ["0"] = "ltr", ["1"] = "rtl", ["2"] = "auto" }

type Case = { number: number, text: string }

const function run(entry: Case): string?
	const fields = string.split(entry.text, ";")
	const codepoints: { number } = {}
	for _, word in conformance.words(fields[1]) do
		table.insert(codepoints, tonumber(word, 16) or error(`line {entry.number}: "{word}" is not a code point`))
	end
	const direction = DIRECTIONS[fields[2]] or error(`line {entry.number}: unknown direction "{fields[2]}"`)
	return conformance.check(
		codepoints,
		direction,
		tonumber(fields[3]),
		conformance.words(fields[4]),
		conformance.words(fields[5])
	)
end

test.suite("BidiCharacterConformance", function(suite)
	const cases = unicodeData.lines("BidiCharacterTest.txt")

	-- The file states no total, so count the lines that start with a code point.
	suite:case("every case", function(assert)
		const _, count = string.gsub("\n" .. unicodeData.read("BidiCharacterTest.txt"), "\n%x", "")
		assert.that(count > 10000)
		assert.eq(#cases, count)
	end)

	for first = 1, #cases, CASES_PER_TEST do
		const last = math.min(first + CASES_PER_TEST - 1, #cases)
		suite:case(`lines_{cases[first].number}_{cases[last].number}`, function(assert)
			for position = first, last do
				const entry = cases[position]
				if const mismatch = run(entry) then
					assert.eq(`line {entry.number}: {entry.text}: {mismatch}`, "a pass")
					return
				end
			end
		end)
	end
end)

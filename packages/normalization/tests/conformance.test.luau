--- Every case of NormalizationTest.txt, by the invariants its header gives, and the rule that every code point Part 1
--- does not list is unchanged by every form. Never skip or edit a case to make it pass.

const test = require("@std/test")

const normalization = require("@unicode-normalization")
const unicodeData = require("./unicodeData")

type Form = normalization.Form

const CASES_PER_TEST = 1000
const CODEPOINTS_PER_TEST = 0x20000
const MAX_CODEPOINT = 0x10FFFF
const FORMS: { Form } = { "NFC", "NFD", "NFKC", "NFKD" }

type Case = { number: number, columns: { string } }

const function hex(text: string): string
	const parts: { string } = {}
	for _, codepoint in utf8.codes(text) do
		table.insert(parts, string.format("%04X", codepoint))
	end
	return table.concat(parts, " ")
end

const function decodeColumn(field: string, number: number): string
	const codepoints: { number } = {}
	for word in string.gmatch(field, "%S+") do
		table.insert(codepoints, tonumber(word, 16) or error(`line {number}: "{word}" is not a code point`))
	end
	return utf8.char(table.unpack(codepoints))
end

--- The cases of each part, and the code points that Part 1 lists.
const function readCases(): ({ Case }, { [number]: boolean })
	const cases: { Case } = {}
	const partOne: { [number]: boolean } = {}
	local part = ""
	for _, line in unicodeData.lines("NormalizationTest.txt") do
		if string.sub(line.text, 1, 1) == "@" then
			part = line.text
			continue
		end
		const fields = string.split(line.text, ";")
		const columns: { string } = {}
		for position = 1, 5 do
			columns[position] = decodeColumn(fields[position], line.number)
		end
		table.insert(cases, { number = line.number, columns = columns })
		if part == "@Part1" then
			partOne[utf8.codepoint(columns[1])] = true
		end
	end
	return cases, partOne
end

--- `expected` is the column that `form` of each of `sources` gives.
const function expect(columns: { string }, form: Form, expected: number, sources: { number }): string?
	for _, source in sources do
		const actual = normalization.normalize(columns[source], form)
		if actual ~= columns[expected] then
			return `{form}(c{source}) is {hex(actual)}, not c{expected} {hex(columns[expected])}`
		end
	end
	return nil
end

const function run(columns: { string }): string?
	const mismatch = expect(columns, "NFC", 2, { 1, 2, 3 })
		or expect(columns, "NFC", 4, { 4, 5 })
		or expect(columns, "NFD", 3, { 1, 2, 3 })
		or expect(columns, "NFD", 5, { 4, 5 })
		or expect(columns, "NFKC", 4, { 1, 2, 3, 4, 5 })
		or expect(columns, "NFKD", 5, { 1, 2, 3, 4, 5 })
	if mismatch then
		return mismatch
	end
	-- The quick check and `isNormalized` must agree with normalizing.
	for _, column in columns do
		for _, form in FORMS do
			const normalized = normalization.normalize(column, form) == column
			if normalization.isNormalized(column, form) ~= normalized then
				return `isNormalized({hex(column)}, {form}) is not {normalized}`
			end
			const answer = normalization.quickCheck(column, form)
			if (answer == "yes" and not normalized) or (answer == "no" and normalized) then
				return `quickCheck({hex(column)}, {form}) is {answer}`
			end
		end
	end
	return nil
end

test.suite("NormalizationConformance", function(suite)
	const cases, partOne = readCases()

	-- The file states no total, so count the lines that start with a code point.
	suite:case("every case", function(assert)
		const _, count = string.gsub("\n" .. unicodeData.read("NormalizationTest.txt"), "\n%x", "")
		assert.that(count > 10000)
		assert.eq(#cases, count)
	end)

	for first = 1, #cases, CASES_PER_TEST do
		const last = math.min(first + CASES_PER_TEST - 1, #cases)
		suite:case(`lines_{cases[first].number}_{cases[last].number}`, function(assert)
			for position = first, last do
				const entry = cases[position]
				if const mismatch = run(entry.columns) then
					assert.eq(`line {entry.number}: {mismatch}`, "a pass")
					return
				end
			end
		end)
	end

	for first = 0, MAX_CODEPOINT, CODEPOINTS_PER_TEST do
		const last = math.min(first + CODEPOINTS_PER_TEST - 1, MAX_CODEPOINT)
		suite:case(string.format("unlisted_%04X_%04X", first, last), function(assert)
			for codepoint = first, last do
				if partOne[codepoint] or (codepoint >= 0xD800 and codepoint <= 0xDFFF) then
					continue
				end
				const text = utf8.char(codepoint)
				for _, form in FORMS do
					if normalization.normalize(text, form) ~= text then
						assert.eq(string.format("%s(U+%04X)", form, codepoint), "unchanged")
						return
					end
				end
			end
		end)
	end
end)

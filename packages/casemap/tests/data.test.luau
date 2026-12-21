--- Checks every code point against the Unicode files the data comes from: the simple mappings of UnicodeData.txt, the
--- unconditional full mappings of SpecialCasing.txt, the C, S and F foldings of CaseFolding.txt, and the Cased and
--- Case_Ignorable properties of DerivedCoreProperties.txt.

const test = require("@std/test")

const casemap = require("@unicode-casemap")
const unicodeData = require("./unicodeData")

const MAX_CODEPOINT = 0x10FFFF
const SURROGATES_START = 0xD800
const SURROGATES_END = 0xDFFF

type Expected = {
	simpleLower: { [number]: number },
	simpleUpper: { [number]: number },
	simpleTitle: { [number]: number },
	simpleFold: { [number]: number },
	fullLower: { [number]: string },
	fullUpper: { [number]: string },
	fullTitle: { [number]: string },
	fullFold: { [number]: string },
	cased: { [number]: boolean },
	ignorable: { [number]: boolean },
}

const function hex(codepoint: number): string
	return string.format("U+%04X", codepoint)
end

const function fields(text: string): { string }
	const result: { string } = {}
	for field in string.gmatch(`{text};`, "([^;]*);") do
		table.insert(result, (string.match(field, "^%s*(.-)%s*$") or ""))
	end
	return result
end

const function sequence(field: string): string
	const parts: { string } = {}
	for word in string.gmatch(field, "%x+") do
		table.insert(parts, utf8.char(tonumber(word, 16) :: number))
	end
	return table.concat(parts)
end

const function readExpected(): Expected
	const expected: Expected = {
		simpleLower = {},
		simpleUpper = {},
		simpleTitle = {},
		simpleFold = {},
		fullLower = {},
		fullUpper = {},
		fullTitle = {},
		fullFold = {},
		cased = {},
		ignorable = {},
	}
	for _, line in unicodeData.lines("UnicodeData.txt") do
		const parts = string.split(line.text, ";")
		const codepoint = tonumber(parts[1], 16) :: number
		const upper = tonumber(parts[13], 16)
		if upper then
			expected.simpleUpper[codepoint] = upper
		end
		if const lower = tonumber(parts[14], 16) then
			expected.simpleLower[codepoint] = lower
		end
		if const title = tonumber(parts[15], 16) then
			expected.simpleTitle[codepoint] = title
		elseif upper then
			expected.simpleTitle[codepoint] = upper
		end
	end
	for _, line in unicodeData.lines("SpecialCasing.txt") do
		const parts = fields(line.text)
		if parts[5] ~= "" then
			continue
		end
		const codepoint = tonumber(parts[1], 16) :: number
		expected.fullLower[codepoint] = sequence(parts[2])
		expected.fullTitle[codepoint] = sequence(parts[3])
		expected.fullUpper[codepoint] = sequence(parts[4])
	end
	for _, line in unicodeData.lines("CaseFolding.txt") do
		const parts = fields(line.text)
		const codepoint = tonumber(parts[1], 16) :: number
		const status = parts[2]
		if status == "C" or status == "S" then
			expected.simpleFold[codepoint] = tonumber(parts[3], 16) :: number
		end
		if status == "C" or status == "F" then
			expected.fullFold[codepoint] = sequence(parts[3])
		end
	end
	for _, line in unicodeData.lines("DerivedCoreProperties.txt") do
		const parts = fields(line.text)
		const into = if parts[2] == "Cased"
			then expected.cased
			elseif parts[2] == "Case_Ignorable" then expected.ignorable
			else nil
		if into then
			const first, last = string.match(parts[1], "^(%x+)%.%.(%x+)$")
			const from = tonumber(first or parts[1], 16) :: number
			for codepoint = from, tonumber(last or parts[1], 16) :: number do
				into[codepoint] = true
			end
		end
	end
	return expected
end

const expected = readExpected()

--- Runs `check` for every code point but the surrogates, and describes the first that disagrees, or returns "agrees".
const function everyCodepoint(what: string, check: (number) -> (unknown, unknown)): string
	for codepoint = 0, MAX_CODEPOINT do
		if codepoint >= SURROGATES_START and codepoint <= SURROGATES_END then
			continue
		end
		const actual, wanted = check(codepoint)
		if actual ~= wanted then
			return `{hex(codepoint)} {what}: {tostring(actual)} instead of {tostring(wanted)}`
		end
	end
	return "agrees"
end

test.suite("CaseData", function(suite)
	suite:case("simple mappings agree with UnicodeData.txt and CaseFolding.txt", function(assert)
		assert.eq(
			everyCodepoint("simpleLower", function(codepoint: number): (unknown, unknown)
				return casemap.simpleLower(codepoint), expected.simpleLower[codepoint] or codepoint
			end),
			"agrees"
		)
		assert.eq(
			everyCodepoint("simpleUpper", function(codepoint: number): (unknown, unknown)
				return casemap.simpleUpper(codepoint), expected.simpleUpper[codepoint] or codepoint
			end),
			"agrees"
		)
		assert.eq(
			everyCodepoint("simpleTitle", function(codepoint: number): (unknown, unknown)
				return casemap.simpleTitle(codepoint), expected.simpleTitle[codepoint] or codepoint
			end),
			"agrees"
		)
		assert.eq(
			everyCodepoint("simpleFold", function(codepoint: number): (unknown, unknown)
				return casemap.simpleFold(codepoint), expected.simpleFold[codepoint] or codepoint
			end),
			"agrees"
		)
	end)

	suite:case("full mappings agree with SpecialCasing.txt and CaseFolding.txt", function(assert)
		-- One code point alone is never in the Final_Sigma context, so U+03A3 lowercases to U+03C3 here.
		assert.eq(
			everyCodepoint("lower", function(codepoint: number): (unknown, unknown)
				return casemap.lower(utf8.char(codepoint)),
					expected.fullLower[codepoint] or utf8.char(casemap.simpleLower(codepoint))
			end),
			"agrees"
		)
		assert.eq(
			everyCodepoint("upper", function(codepoint: number): (unknown, unknown)
				return casemap.upper(utf8.char(codepoint)),
					expected.fullUpper[codepoint] or utf8.char(casemap.simpleUpper(codepoint))
			end),
			"agrees"
		)
		assert.eq(
			everyCodepoint("fold", function(codepoint: number): (unknown, unknown)
				return casemap.fold(utf8.char(codepoint)), expected.fullFold[codepoint] or utf8.char(codepoint)
			end),
			"agrees"
		)
	end)

	suite:case("title case of one code point is its full titlecase mapping when it is Cased", function(assert)
		assert.eq(
			everyCodepoint("title", function(codepoint: number): (unknown, unknown)
				const text = utf8.char(codepoint)
				if not expected.cased[codepoint] then
					return casemap.title(text), text
				end
				return casemap.title(text), expected.fullTitle[codepoint] or utf8.char(casemap.simpleTitle(codepoint))
			end),
			"agrees"
		)
	end)

	suite:case("properties agree with DerivedCoreProperties.txt", function(assert)
		assert.eq(
			everyCodepoint("Cased", function(codepoint: number): (unknown, unknown)
				return casemap.isCased(codepoint), expected.cased[codepoint] == true
			end),
			"agrees"
		)
		assert.eq(
			everyCodepoint("Case_Ignorable", function(codepoint: number): (unknown, unknown)
				return casemap.isCaseIgnorable(codepoint), expected.ignorable[codepoint] == true
			end),
			"agrees"
		)
	end)

	suite:case("the ASCII fast path agrees with the tables", function(assert)
		for codepoint = 0, 127 do
			const text = string.char(codepoint)
			assert.eq(string.lower(text), utf8.char(casemap.simpleLower(codepoint)))
			assert.eq(string.upper(text), utf8.char(casemap.simpleUpper(codepoint)))
			assert.eq(string.lower(text), utf8.char(casemap.simpleFold(codepoint)))
		end
	end)
end)

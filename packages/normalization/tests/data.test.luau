--- The generated data against the Unicode files it comes from, parsed here rather than by the generator.

const test = require("@std/test")

const normalization = require("@unicode-normalization")
const unicodeData = require("./unicodeData")

type Form = normalization.Form
type QuickCheck = normalization.QuickCheck

const MAX_CODEPOINT = 0x10FFFF
const ANSWERS: { [string]: QuickCheck } = { Y = "yes", N = "no", M = "maybe" }

const function isSurrogate(codepoint: number): boolean
	return codepoint >= 0xD800 and codepoint <= 0xDFFF
end

test.suite("NormalizationData", function(suite)
	suite:case("canonicalCombiningClass", function(assert)
		const classes: { [number]: number } = {}
		for _, line in unicodeData.lines("UnicodeData.txt") do
			const fields = string.split(line.text, ";")
			const codepoint = tonumber(fields[1], 16) or error(`line {line.number}: no code point`)
			classes[codepoint] = tonumber(fields[4]) or error(`line {line.number}: no combining class`)
		end
		for codepoint = 0, MAX_CODEPOINT do
			const expected = classes[codepoint] or 0
			if normalization.canonicalCombiningClass(codepoint) ~= expected then
				assert.eq(string.format("U+%04X has class %d", codepoint, expected), "a pass")
				return
			end
		end
	end)

	-- The quick check of one code point answers its NFC_QC, NFD_QC, NFKC_QC or NFKD_QC, which default to Yes.
	for _, form in { "NFC", "NFD", "NFKC", "NFKD" } :: { Form } do
		suite:case(`quickCheck{form}`, function(assert)
			const property = `{form}_QC`
			const answers: { [number]: QuickCheck } = {}
			for _, line in unicodeData.lines("DerivedNormalizationProps.txt") do
				const fields = string.split(line.text, ";")
				if string.match(fields[2], "^%s*(.-)%s*$") ~= property then
					continue
				end
				const answer = ANSWERS[string.match(fields[3], "^%s*(.-)%s*$") or ""]
					or error(`line {line.number}: no quick check value`)
				const first, last = string.match(fields[1], "^%s*(%x+)%.?%.?(%x*)%s*$")
				const from = tonumber(first, 16) or error(`line {line.number}: no code point`)
				for codepoint = from, tonumber(last, 16) or from do
					answers[codepoint] = answer
				end
			end
			for codepoint = 0, MAX_CODEPOINT do
				if isSurrogate(codepoint) then
					continue
				end
				const expected = answers[codepoint] or "yes"
				if normalization.quickCheck(utf8.char(codepoint), form) ~= expected then
					assert.eq(string.format("U+%04X has %s %s", codepoint, property, expected), "a pass")
					return
				end
			end
		end)
	end
end)

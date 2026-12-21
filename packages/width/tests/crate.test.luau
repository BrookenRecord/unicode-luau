--- The cases of the tests of Rust's unicode-width crate, whose rules this package follows, and the properties those
--- tests check for every code point.

const test = require("@std/test")

const width = require("@unicode-width")

const crateCases = require("./crate-cases")

const MAX_CODEPOINT = 0x10FFFF

const function isSurrogate(codepoint: number): boolean
	return codepoint >= 0xD800 and codepoint <= 0xDFFF
end

const function describe(text: string): string
	const parts: { string } = {}
	for _, codepoint in utf8.codes(text) do
		table.insert(parts, string.format("U+%04X", codepoint))
	end
	return table.concat(parts, " ")
end

--- Code points that a following U+17D2 KHMER SIGN COENG joins to, as a subscript.
const function isKhmerCoengEligible(codepoint: number): boolean
	return (codepoint >= 0x1780 and codepoint <= 0x1782)
		or (codepoint >= 0x1784 and codepoint <= 0x1787)
		or (codepoint >= 0x1789 and codepoint <= 0x178C)
		or (codepoint >= 0x178E and codepoint <= 0x1793)
		or (codepoint >= 0x1795 and codepoint <= 0x1798)
		or (codepoint >= 0x179B and codepoint <= 0x179D)
		or codepoint == 0x17A0
		or codepoint == 0x17A2
		or codepoint == 0x17A7
		or codepoint == 0x17AB
		or codepoint == 0x17AC
		or codepoint == 0x17AF
end

test.suite("CrateCases", function(suite)
	suite:case("strings", function(assert)
		for _, case in crateCases.strings do
			const text, expected, expectedCjk = case.text, case.width, case.widthCjk
			assert.eq(`{describe(text)}: {width.width(text)}`, `{describe(text)}: {expected}`)
			assert.eq(`{describe(text)} (CJK): {width.widthCjk(text)}`, `{describe(text)} (CJK): {expectedCjk}`)
		end
	end)

	suite:case("codepoints", function(assert)
		for _, case in crateCases.codepoints do
			const codepoint = case.codepoint
			const name = string.format("U+%04X", codepoint)
			assert.eq(`{name}: {width.codepointWidth(codepoint)}`, `{name}: {case.width}`)
			assert.eq(`{name} (CJK): {width.codepointWidthCjk(codepoint)}`, `{name} (CJK): {case.widthCjk}`)
		end
	end)
end)

test.suite("EveryCodepoint", function(suite)
	-- A code point alone is as wide in a string as on its own, and a control counts one column.
	suite:case("a string of one code point", function(assert)
		for codepoint = 0, MAX_CODEPOINT do
			if isSurrogate(codepoint) then
				continue
			end
			const text = utf8.char(codepoint)
			if
				width.width(text) ~= (width.codepointWidth(codepoint) or 1)
				or width.widthCjk(text) ~= (width.codepointWidthCjk(codepoint) or 1)
			then
				assert.eq(string.format("U+%04X", codepoint), "as wide alone as in a string")
				return
			end
		end
	end)

	-- U+17D2 takes away a column only from a letter that can take a subscript after it.
	suite:case("khmer coeng", function(assert)
		for codepoint = 0, MAX_CODEPOINT do
			if isSurrogate(codepoint) or isKhmerCoengEligible(codepoint) then
				continue
			end
			const text = "\u{17D2}" .. utf8.char(codepoint)
			if
				width.width(text) ~= (width.codepointWidth(codepoint) or 1)
				or width.widthCjk(text) ~= (width.codepointWidthCjk(codepoint) or 1)
			then
				assert.eq(string.format("U+17D2 U+%04X", codepoint), "as wide as the second code point")
				return
			end
		end
	end)
end)

--- Cases for each step of normalization, named by the part of UAX #15 or The Unicode Standard they test.

const test = require("@std/test")

const normalization = require("@unicode-normalization")

const nfc = normalization.nfc
const nfd = normalization.nfd
const nfkc = normalization.nfkc
const nfkd = normalization.nfkd

test.suite("NormalizationRules", function(suite)
	suite:case("ASCII is unchanged", function(assert)
		const text = "The quick brown fox, 3.14!\r\n"
		assert.eq(nfc(text), text)
		assert.eq(nfd(text), text)
		assert.eq(nfkc(text), text)
		assert.eq(nfkd(text), text)
		assert.eq(nfc(""), "")
	end)

	suite:case("decomposes and composes", function(assert)
		assert.eq(nfd("\u{E9}"), "e\u{301}")
		assert.eq(nfc("e\u{301}"), "\u{E9}")
		-- U+1E69: s with dot below and dot above, decomposed recursively through U+1E63.
		assert.eq(nfd("\u{1E69}"), "s\u{323}\u{307}")
		assert.eq(nfc("s\u{307}\u{323}"), "\u{1E69}")
	end)

	suite:case("canonical ordering is stable", function(assert)
		-- Classes 230, 220, 230, 220: the 220s move before the 230s, and each class keeps its order.
		assert.eq(nfd("a\u{301}\u{316}\u{300}\u{317}"), "a\u{316}\u{317}\u{301}\u{300}")
		-- A starter between marks stops the reordering.
		assert.eq(nfd("a\u{301}b\u{316}"), "a\u{301}b\u{316}")
		-- A mark with no starter before it.
		assert.eq(nfd("\u{301}\u{316}"), "\u{316}\u{301}")
	end)

	suite:case("blocked marks do not compose (D115)", function(assert)
		-- The second acute is blocked by the first, which has the same class.
		assert.eq(nfc("e\u{301}\u{301}"), "\u{E9}\u{301}")
		-- A cedilla (class 202) does not block an acute (230).
		assert.eq(nfc("c\u{327}\u{301}"), "\u{1E09}")
		-- A starter blocks a mark from the starter before it.
		assert.eq(nfc("e b\u{301}"), "e b\u{301}")
	end)

	suite:case("composition exclusions", function(assert)
		-- Singletons: U+212B ANGSTROM SIGN and U+2126 OHM SIGN never come back.
		assert.eq(nfc("\u{212B}"), "\u{C5}")
		assert.eq(nfc("\u{2126}"), "\u{3A9}")
		-- Script-specific: U+0958 DEVANAGARI QA stays decomposed.
		assert.eq(nfc("\u{0958}"), "\u{0915}\u{093C}")
		-- Non-starter decomposition: U+0344 COMBINING GREEK DIALYTIKA TONOS.
		assert.eq(nfc("\u{0344}"), "\u{0308}\u{0301}")
	end)

	suite:case("Hangul", function(assert)
		assert.eq(nfd("\u{AC00}"), "\u{1100}\u{1161}")
		assert.eq(nfd("\u{AC01}"), "\u{1100}\u{1161}\u{11A8}")
		assert.eq(nfc("\u{1100}\u{1161}\u{11A8}"), "\u{AC01}")
		assert.eq(nfc("\u{AC00}\u{11A8}"), "\u{AC01}")
		-- An LVT syllable takes no second trailing consonant.
		assert.eq(nfc("\u{AC01}\u{11A8}"), "\u{AC01}\u{11A8}")
		-- U+11A7 is just below the trailing consonants and does not compose.
		assert.eq(nfc("\u{AC00}\u{11A7}"), "\u{AC00}\u{11A7}")
		assert.eq(nfd("\u{D7A3}"), "\u{1112}\u{1175}\u{11C2}")
	end)

	suite:case("compatibility decompositions", function(assert)
		assert.eq(nfkc("\u{FB01}"), "fi")
		assert.eq(nfkc("\u{2460}"), "1")
		assert.eq(nfkc("\u{FF21}\u{FF42}"), "Ab")
		assert.eq(nfkd("\u{1E9B}"), "s\u{307}")
		assert.eq(nfkc("\u{1E9B}"), "\u{1E61}")
		assert.eq(nfd("\u{FB01}"), "\u{FB01}")
		-- U+FDFA decomposes into 18 code points.
		assert.eq(utf8.len(nfkd("\u{FDFA}")), 18)
	end)

	suite:case("normalizes only after the last boundary", function(assert)
		assert.eq(nfc("abc\u{E9}de\u{301}f"), "abc\u{E9}d\u{E9}f")
		assert.eq(nfd("\u{E9}abc"), "e\u{301}abc")
		-- The mark composes with the starter before the boundary that the quick check found.
		assert.eq(nfc("\u{E9}a\u{30A}"), "\u{E9}\u{E5}")
		-- The marks reorder across the code points that passed the quick check.
		assert.eq(nfc("a\u{301}\u{316}"), "\u{E1}\u{316}")
		assert.eq(nfc("\u{E1}\u{316}"), "\u{E1}\u{316}")
		assert.eq(nfd("\u{E0}\u{316}"), "a\u{316}\u{300}")
	end)

	suite:case("composites that compose with the code point before them", function(assert)
		-- Kirat Rai: AI is E + E, O is AA + E, and AU is O + E. AI is in NFC alone, but after AA the first E of AI
		-- composes with AA, so the quick check must answer Maybe for AI (UAX #15, section 9).
		assert.eq(nfc("\u{16D68}"), "\u{16D68}")
		assert.eq(normalization.quickCheck("\u{16D68}", "NFC"), "maybe")
		assert.eq(nfc("\u{16D63}\u{16D68}"), "\u{16D6A}")
		assert.eq(nfc("\u{16D63}\u{16D67}\u{16D67}"), "\u{16D6A}")
		assert.eq(nfc("\u{16D69}\u{16D68}"), "\u{16D6A}\u{16D67}")
	end)

	suite:case("quick check", function(assert)
		assert.eq(normalization.quickCheck("\u{E9}", "NFC"), "yes")
		assert.eq(normalization.quickCheck("\u{E9}", "NFD"), "no")
		assert.eq(normalization.quickCheck("e\u{301}", "NFC"), "maybe")
		assert.eq(normalization.quickCheck("a\u{301}\u{316}", "NFD"), "no")
		assert.eq(normalization.quickCheck("\u{FB01}", "NFC"), "yes")
		assert.eq(normalization.quickCheck("\u{FB01}", "NFKC"), "no")
		assert.eq(normalization.isNormalized("e\u{301}", "NFC"), false)
		assert.eq(normalization.isNormalized("\u{1100}\u{1161}", "NFC"), false)
		assert.eq(normalization.isNormalized("e\u{301}", "NFD"), true)
		assert.eq(normalization.isNormalized("\u{E9}\u{316}\u{301}", "NFC"), true)
	end)

	suite:case("long inputs", function(assert)
		-- Longer than the first output buffer, so that it grows.
		const text = string.rep("e\u{301}", 1000)
		assert.eq(nfc(text), string.rep("\u{E9}", 1000))
		assert.eq(nfd(nfc(text)), text)
		-- Many marks on one starter.
		const marks = "a" .. string.rep("\u{301}\u{316}", 500)
		assert.eq(nfd(marks), "a" .. string.rep("\u{316}", 500) .. string.rep("\u{301}", 500))
	end)
end)

-- The canonical ordering algorithm (D109) sorts a run of marks by combining class and keeps the order within a class.
test.suite("LongRunsOfMarks", function(suite)
	suite:case("areInCanonicalOrder", function(assert)
		-- Marks of the classes 1, 202, 220, 230 and 240, two of each but the last.
		const MARKS = { 0x0334, 0x0335, 0x0327, 0x0328, 0x0316, 0x0317, 0x0301, 0x0302, 0x0345 }
		const CLASSES = { 1, 1, 202, 202, 220, 220, 230, 230, 240 }
		local state = 1
		for _, length in { 1, 2, 31, 32, 33, 34, 35, 64, 65, 66, 100, 1000 } do
			for _ = 1, 20 do
				const text: { string } = {}
				const byClass: { [number]: string } = {}
				for position = 1, length do
					state = state * 48271 % 2147483647
					const mark = state * #MARKS // 2147483647 + 1
					text[position] = utf8.char(MARKS[mark])
					byClass[CLASSES[mark]] = (byClass[CLASSES[mark]] or "") .. text[position]
				end
				local expected = ""
				for _, class in { 1, 202, 220, 230, 240 } do
					expected ..= byClass[class] or ""
				end
				const run = table.concat(text)
				-- At the start, between starters, and at the end.
				assert.eq(normalization.nfd(`{run}x{run}y{run}`), `{expected}x{expected}y{expected}`)
			end
		end
	end)
end)

test.suite("Input", function(suite)
	suite:case("invalidUtf8AfterTheAnswerIsKnown", function(assert)
		for _, form in { "NFC", "NFD", "NFKC", "NFKD" } :: { normalization.Form } do
			for _, start in { "\u{E9}", "\u{958}", "\u{301}\u{316}", "a" } do
				for _, invalid in { "\xFF", "\x80", "\xE2\x82", "\xED\xA0\x80" } do
					const text = start .. invalid
					assert.eq((pcall(normalization.quickCheck, text, form)), false)
					assert.eq((pcall(normalization.isNormalized, text, form)), false)
					assert.eq((pcall(normalization.normalize, text, form)), false)
				end
			end
		end
	end)

	suite:case("combiningClassOutsideTheRange", function(assert)
		for _, codepoint in { -1, 0x110000, 0x7FFFFFFF } do
			assert.eq(normalization.canonicalCombiningClass(codepoint), 0)
		end
	end)
end)

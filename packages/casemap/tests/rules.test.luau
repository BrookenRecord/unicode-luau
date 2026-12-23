--- The rules of section 3.13 that the per-code-point data tests cannot reach: context, word boundaries, and what is
--- returned as it is.

const test = require("@std/test")

const casemap = require("@unicode-casemap")

test.suite("FullMappings", function(suite)
	suite:case("one code point can map to several", function(assert)
		assert.eq(casemap.upper("straße"), "STRASSE")
		assert.eq(casemap.upper("\u{149}"), "\u{2BC}N")
		assert.eq(casemap.upper("\u{FB03}"), "FFI")
		assert.eq(casemap.upper("\u{390}"), "\u{399}\u{308}\u{301}")
		assert.eq(casemap.lower("\u{130}"), "i\u{307}")
	end)

	suite:case("leaves out language tailorings", function(assert)
		assert.eq(casemap.lower("I"), "i")
		assert.eq(casemap.upper("i"), "I")
		assert.eq(casemap.fold("I\u{130}"), "ii\u{307}")
	end)

	suite:case("folds for caseless matching", function(assert)
		assert.eq(casemap.fold("\u{1E9E}"), "ss")
		assert.eq(casemap.fold("Straße"), "strasse")
		assert.eq(casemap.fold("\u{3A3}\u{3C3}\u{3C2}"), "\u{3C3}\u{3C3}\u{3C3}")
		assert.eq(casemap.equalsFolded("STRASSE", "straße"), true)
		assert.eq(casemap.equalsFolded("\u{FB01}", "FI"), true)
		assert.eq(casemap.equalsFolded("a", "b"), false)
	end)
end)

test.suite("FinalSigma", function(suite)
	suite:case("ends a word", function(assert)
		assert.eq(casemap.lower("ΟΔΥΣΣΕΥΣ"), "οδυσσευς")
		assert.eq(casemap.lower("ΑΣ ΑΣ."), "ας ας.")
	end)

	suite:case("needs a cased letter before it", function(assert)
		assert.eq(casemap.lower("\u{3A3}"), "\u{3C3}")
		assert.eq(casemap.lower(" \u{3A3}"), " \u{3C3}")
		assert.eq(casemap.lower("1\u{3A3}"), "1\u{3C3}")
	end)

	suite:case("skips case-ignorable code points on both sides", function(assert)
		-- U+0301 COMBINING ACUTE ACCENT and U+0027 APOSTROPHE are Case_Ignorable.
		assert.eq(casemap.lower("Α\u{301}\u{3A3}"), "α\u{301}\u{3C2}")
		assert.eq(casemap.lower("Α\u{3A3}'"), "α\u{3C2}'")
		assert.eq(casemap.lower("Α\u{3A3}'Α"), "α\u{3C3}'α")
		assert.eq(casemap.lower("Α\u{3A3}\u{301}Α"), "α\u{3C3}\u{301}α")
	end)

	suite:case("looks across word boundaries", function(assert)
		-- U+005E CIRCUMFLEX ACCENT is Case_Ignorable but splits words.
		assert.eq(casemap.lower("Α\u{3A3}^Α"), "α\u{3C3}^α")
		assert.eq(casemap.title("α\u{3A3}^α"), "Α\u{3C3}^Α")
	end)

	suite:case("skips a code point that is both Cased and Case_Ignorable", function(assert)
		-- The operator * of Table 3-17 is possessive, so such a code point is never the cased letter of the context. The
		-- standard gives U+0345 COMBINING GREEK YPOGEGRAMMENI as its example, with these four cases.
		assert.eq(casemap.lower("\u{345}\u{3A3}"), "\u{345}\u{3C3}")
		assert.eq(casemap.lower("\u{391}\u{345}\u{3A3}"), "\u{3B1}\u{345}\u{3C2}")
		assert.eq(casemap.lower("\u{391}\u{3A3}\u{345}"), "\u{3B1}\u{3C2}\u{345}")
		assert.eq(casemap.lower("\u{391}\u{3A3}\u{345}\u{391}"), "\u{3B1}\u{3C3}\u{345}\u{3B1}")
		-- Any number of Case_Ignorable code points on either side.
		const marks = string.rep("\u{301}\u{345}", 20)
		assert.eq(casemap.lower(`\u{391}{marks}\u{3A3}`), `\u{3B1}{marks}\u{3C2}`)
		assert.eq(casemap.lower(`\u{391}\u{3A3}{marks}`), `\u{3B1}\u{3C2}{marks}`)
		assert.eq(casemap.lower(`\u{391}\u{3A3}{marks}\u{391}`), `\u{3B1}\u{3C3}{marks}\u{3B1}`)
		-- U+02B0 MODIFIER LETTER SMALL H is both too.
		assert.eq(casemap.lower("\u{391}\u{3A3}\u{2B0}"), "\u{3B1}\u{3C2}\u{2B0}")
		assert.eq(casemap.lower("\u{2B0}\u{3A3}"), "\u{2B0}\u{3C3}")
		assert.eq(casemap.title("\u{391}\u{3A3}\u{2B0}"), "\u{391}\u{3C2}\u{2B0}")
	end)

	suite:case("is only for lowercase", function(assert)
		assert.eq(casemap.upper("ας"), "ΑΣ")
		assert.eq(casemap.fold("ΑΣ"), "ασ")
	end)
end)

test.suite("TitleCase", function(suite)
	suite:case("titlecases the first cased letter of each word", function(assert)
		assert.eq(casemap.title("hello wORLD"), "Hello World")
		assert.eq(casemap.title("ǆemal"), "ǅemal")
		assert.eq(casemap.title("\u{FB01}sh"), "Fish")
		assert.eq(casemap.title("straße"), "Straße")
		assert.eq(casemap.title("ΟΔΥΣΣΕΥΣ"), "Οδυσσευς")
	end)

	suite:case("keeps what comes before the first cased letter", function(assert)
		-- A quote before a word is a word of its own.
		assert.eq(casemap.title("'quoted' (WORDS)"), "'Quoted' (Words)")
		assert.eq(casemap.title("o'neill"), "O'neill")
		-- R3 titlecases the first cased letter, even after digits in the same word.
		assert.eq(casemap.title("3RD place"), "3Rd Place")
		assert.eq(casemap.title("\u{2B0}ELLO"), "\u{2B0}ello")
	end)

	suite:case("leaves words without cased letters alone", function(assert)
		assert.eq(casemap.title("123 \u{4E2D}\u{6587}"), "123 \u{4E2D}\u{6587}")
		assert.eq(casemap.title(""), "")
	end)
end)

test.suite("Unchanged", function(suite)
	suite:case("returns the text when nothing changes", function(assert)
		const text = "already lower: \u{E9}\u{3C3}"
		assert.eq(casemap.lower(text), text)
		assert.eq(casemap.fold(text), text)
		assert.eq(casemap.upper("ÉΣ"), "ÉΣ")
		assert.eq(casemap.title("Already Title"), "Already Title")
	end)

	suite:case("copies the prefix before the first change", function(assert)
		assert.eq(casemap.lower("\u{E9}\u{E9}\u{E9}Σ"), "\u{E9}\u{E9}\u{E9}ς")
		assert.eq(casemap.upper("ÉÉé"), "ÉÉÉ")
	end)

	suite:case("grows the output for long text", function(assert)
		const text = string.rep("\u{390}", 1000)
		assert.eq(casemap.upper(text), string.rep("\u{399}\u{308}\u{301}", 1000))
	end)
end)

test.suite("InvalidUtf8", function(suite)
	suite:case("raises an error", function(assert)
		assert.throws(casemap.lower, "\u{E9}\xFF")
		assert.throws(casemap.upper, "\xC3")
		assert.throws(casemap.fold, "\xE2\x82")
		assert.throws(casemap.title, "a\xFF")
	end)
end)

test.suite("Input", function(suite)
	suite:case("equalsFoldedChecksEqualTexts", function(assert)
		for _, invalid in { "\xFF", "a\x80", "\xE2\x82", "\xED\xA0\x80" } do
			assert.eq((pcall(casemap.equalsFolded, invalid, invalid)), false)
			assert.eq((pcall(casemap.equalsFolded, invalid, "a")), false)
			assert.eq((pcall(casemap.equalsFolded, "a", invalid)), false)
		end
	end)

	suite:case("codePointsOutsideTheRange", function(assert)
		for _, codepoint in { -1, 0x110000, 0x7FFFFFFF } do
			assert.eq(casemap.simpleLower(codepoint), codepoint)
			assert.eq(casemap.simpleUpper(codepoint), codepoint)
			assert.eq(casemap.simpleTitle(codepoint), codepoint)
			assert.eq(casemap.simpleFold(codepoint), codepoint)
			assert.eq(casemap.isCased(codepoint), false)
			assert.eq(casemap.isCaseIgnorable(codepoint), false)
		end
	end)
end)

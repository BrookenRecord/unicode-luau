--- The public API of unicode-normalization. Upgrading must not change it, so a failure here means a breaking change,
--- not a test to update.

const test = require("@std/test")

const normalization = require("@unicode-normalization")

-- `lute check` type-checks this file, so these fail it if an exported type disappears or changes shape.
const FORM: normalization.Form = "NFC"
const ANSWER: normalization.QuickCheck = normalization.quickCheck("a", FORM)

const EXPORTS = {
	canonicalCombiningClass = "function",
	isNormalized = "function",
	nfc = "function",
	nfd = "function",
	nfkc = "function",
	nfkd = "function",
	normalize = "function",
	quickCheck = "function",
}

--- Sorted `name: type` pairs, so that a difference shows in one line.
const function sortedPairs(types: { [string]: string }): string
	const parts: { string } = {}
	for key, kind in types do
		table.insert(parts, `{key}: {kind}`)
	end
	table.sort(parts)
	return table.concat(parts, ", ")
end

test.suite("PublicApi", function(suite)
	suite:case("exports the same names", function(assert)
		const types: { [string]: string } = {}
		for key, entry in normalization :: { [string]: unknown } do
			types[key] = typeof(entry)
		end
		assert.eq(sortedPairs(types), sortedPairs(EXPORTS))
	end)

	suite:case("is frozen", function(assert)
		assert.that(table.isfrozen(normalization))
	end)

	suite:case("returns values of the exported shapes", function(assert)
		assert.eq(ANSWER, "yes")
		assert.eq(normalization.normalize("a", FORM), "a")
		assert.eq(normalization.isNormalized("a", FORM), true)
		assert.eq(normalization.canonicalCombiningClass(0x41), 0)
	end)

	suite:case("each form is its own function", function(assert)
		-- U+030A composes with A, U+FB01 has a compatibility decomposition, and U+AC01 is a Hangul syllable.
		const text = "A\u{30A}\u{FB01}\u{AC01}"
		const expected: { [normalization.Form]: string } = {
			NFC = "\u{C5}\u{FB01}\u{AC01}",
			NFD = "A\u{30A}\u{FB01}\u{1100}\u{1161}\u{11A8}",
			NFKC = "\u{C5}fi\u{AC01}",
			NFKD = "A\u{30A}fi\u{1100}\u{1161}\u{11A8}",
		}
		for form, result in expected do
			assert.eq(normalization.normalize(text, form), result)
		end
		assert.eq(normalization.nfc(text), expected.NFC)
		assert.eq(normalization.nfd(text), expected.NFD)
		assert.eq(normalization.nfkc(text), expected.NFKC)
		assert.eq(normalization.nfkd(text), expected.NFKD)
	end)

	suite:case("rejects an unknown form", function(assert)
		const bad = "nfc" :: normalization.Form
		assert.throwsWith(`"NFKD"; got nfc`, normalization.normalize, "a", bad)
		assert.throwsWith(`"NFKD"; got nfc`, normalization.isNormalized, "a", bad)
		assert.throwsWith(`"NFKD"; got nfc`, normalization.quickCheck, "a", bad)
	end)

	suite:case("rejects invalid UTF-8", function(assert)
		assert.throws(normalization.nfc, "e\u{301}\xFF")
		assert.throws(normalization.nfd, "\xC3")
		assert.throws(normalization.quickCheck, "\xE2\x82", "NFC")
	end)
end)

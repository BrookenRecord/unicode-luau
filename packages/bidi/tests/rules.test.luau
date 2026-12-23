--- What the conformance files do not cover: several paragraphs, the limits of the embedding and bracket stacks,
--- canonically equivalent brackets, lines inside a paragraph, and errors.

const test = require("@std/test")

const bidi = require("@unicode-bidi")

const ALEF = "\u{5D0}"
const BET = "\u{5D1}"
const GIMEL = "\u{5D2}"
const RLE = "\u{202B}"
const LRE = "\u{202A}"
const PDF = "\u{202C}"
const LRI = "\u{2066}"
const RLI = "\u{2067}"
const PDI = "\u{2069}"

--- `{ index, finish, level }` of each item, joined for comparison.
const function describe(items: { read { read index: number, read finish: number, read level: number } }): string
	const parts = {}
	for _, item in items do
		table.insert(parts, `{item.index}-{item.finish}@{item.level}`)
	end
	return table.concat(parts, " ")
end

test.suite("Paragraphs", function(suite)
	suite:case("splitAfterSeparator", function(assert)
		const info = bidi.analyze(`abc\u{2029}{ALEF}{BET}`)
		assert.eq(describe(info.paragraphs), "1-6@0 7-10@1")
	end)

	suite:case("crlfIsOneSeparator", function(assert)
		const info = bidi.analyze(`a\r\n{ALEF}`)
		assert.eq(describe(info.paragraphs), "1-3@0 4-5@1")
	end)

	suite:case("trailingSeparator", function(assert)
		const info = bidi.analyze(`{ALEF}\n`)
		assert.eq(describe(info.paragraphs), "1-3@1")
	end)

	suite:case("eachParagraphFindsItsDirection", function(assert)
		const info = bidi.analyze(`{ALEF}\nb\n123`)
		assert.eq(describe(info.paragraphs), "1-3@1 4-5@0 6-8@0")
		assert.eq(describe(bidi.analyze(`{ALEF}\nb`, "rtl").paragraphs), "1-3@1 4-4@1")
	end)

	suite:case("empty", function(assert)
		const info = bidi.analyze("")
		assert.eq(#info.paragraphs, 0)
		assert.eq(#bidi.visualRuns(info, 1, 0), 0)
	end)
end)

test.suite("ExplicitLimits", function(suite)
	suite:case("isolatesStopAtMaxDepth", function(assert)
		-- Each RLI raises the level to the next odd one: 1, 3, ... 125. The rest overflow.
		const text = string.rep(RLI, 70) .. "a"
		assert.eq(bidi.levelAt(bidi.analyze(text), #text), 126)
	end)

	suite:case("overflowEmbeddingsAreCounted", function(assert)
		-- 62 LREs reach level 124, and the other 8 overflow. 8 PDFs undo only the overflow; the ninth pops a level.
		const prefix = string.rep(LRE, 70) .. "a"
		const eight = `{prefix}{string.rep(PDF, 8)}b`
		const nine = `{prefix}{string.rep(PDF, 9)}b`
		assert.eq(bidi.levelAt(bidi.analyze(eight), #eight), 124)
		assert.eq(bidi.levelAt(bidi.analyze(nine), #nine), 122)
	end)

	suite:case("removedCharactersTakeThePreviousLevel", function(assert)
		const text = `a{RLE}{ALEF}{PDF}b`
		const info = bidi.analyze(text)
		assert.eq(bidi.levelAt(info, 2), 0)
		assert.eq(bidi.levelAt(info, 5), 1)
		assert.eq(bidi.levelAt(info, 7), 1)
		assert.eq(#bidi.visualOrder(info, 1, #text), 3)
	end)
end)

test.suite("BracketPairs", function(suite)
	-- In `אב(ג)d`, a pair takes R from inside it and before it, so `)` is R. Unpaired, `)` is between R and L, so it
	-- takes the embedding direction, L.
	const function closingLevel(prefix: string, opening: string, closing: string): number
		const text = `{prefix}{ALEF}{BET}{opening}{GIMEL}{closing}d`
		return bidi.levelAt(bidi.analyze(text, "ltr"), #text - #closing)
	end

	suite:case("paired", function(assert)
		assert.eq(closingLevel("", "(", ")"), 1)
		assert.eq(closingLevel("", "(", "]"), 0)
	end)

	suite:case("stackOf63", function(assert)
		assert.eq(closingLevel(string.rep("(", 62), "(", ")"), 1)
		-- The 64th opening bracket ends the search for pairs in the sequence.
		assert.eq(closingLevel(string.rep("(", 63), "(", ")"), 0)
	end)

	-- N0 c looks for the strong type nearest before the pair, in the isolating run sequence, so an isolate between them
	-- does not change it. Here that is ALEF and not `a`, and the pair has only R inside, so it takes R.
	suite:case("contextAcrossAnIsolate", function(assert)
		const prefix = `a{ALEF}{LRI}b{PDI}`
		const text = `{prefix}({ALEF})c`
		assert.eq(bidi.levelAt(bidi.analyze(text, "ltr"), #text - 1), 1)
		const nearestIsL = `{ALEF}a{LRI}b{PDI}({ALEF})c`
		assert.eq(bidi.levelAt(bidi.analyze(nearestIsL, "ltr"), #nearestIsL - 1), 0)
	end)

	suite:case("canonicalEquivalents", function(assert)
		assert.eq(closingLevel("", "\u{2329}", "\u{3009}"), 1)
		assert.eq(closingLevel("", "\u{3008}", "\u{232A}"), 1)
		assert.eq(closingLevel("", "\u{2329}", ")"), 0)
	end)
end)

test.suite("Lines", function(suite)
	suite:case("trailingWhitespaceTakesParagraphLevel", function(assert)
		const info = bidi.analyze("ab cd", "rtl")
		assert.eq(describe(bidi.visualRuns(info, 1, 5)), "1-5@2")
		assert.eq(describe(bidi.visualRuns(info, 1, 3)), "3-3@1 1-2@2")
		assert.eq(describe(bidi.visualRuns(info, 4, 5)), "4-5@2")
	end)

	suite:case("visualOrder", function(assert)
		const info = bidi.analyze(`abc {ALEF}{BET}{GIMEL}`)
		assert.eq(table.concat(bidi.visualOrder(info, 1, 10), " "), "1 2 3 4 9 7 5")
	end)

	suite:case("isolateInRightToLeft", function(assert)
		const text = `{ALEF} {RLI}ab{PDI}`
		const info = bidi.analyze(text)
		assert.eq(table.concat(bidi.visualOrder(info, 1, #text), " "), "9 7 8 4 3 1")
	end)
end)

test.suite("Errors", function(suite)
	suite:case("lineAcrossParagraphs", function(assert)
		const info = bidi.analyze("a\nb")
		assert.throwsWith("is in more than one paragraph", bidi.visualRuns, info, 1, 3)
	end)

	suite:case("outOfRange", function(assert)
		const info = bidi.analyze("ab")
		assert.throwsWith("from 1 to 2; got 3", bidi.visualOrder, info, 1, 3)
		assert.throwsWith("from 1 to 2; got 0", bidi.levelAt, info, 0)
	end)

	suite:case("invalidUtf8", function(assert)
		assert.throws(function()
			bidi.analyze("\xFF")
		end)
	end)

	suite:case("notAnInfo", function(assert)
		assert.throwsWith("expected a BidiInfo from bidi.analyze", bidi.levelAt, { text = "a", paragraphs = {} }, 1)
	end)

	suite:case("badDirection", function(assert)
		-- Callers without types can pass any direction. The checker rejects one on purpose, so this reads it as unknown.
		const analyze = bidi.analyze :: (string, unknown) -> bidi.BidiInfo
		assert.throws(analyze, "a", "up")
	end)
end)

test.suite("Lookups", function(suite)
	suite:case("baseDirection", function(assert)
		assert.eq(bidi.baseDirection(`123 {ALEF}`), "rtl")
		assert.eq(bidi.baseDirection("123"), nil)
		assert.eq(bidi.baseDirection(`{RLI}{ALEF}{PDI}a`), "ltr")
		assert.eq(bidi.baseDirection(`\n{ALEF}`), nil)
	end)

	suite:case("bidiClass", function(assert)
		assert.eq(bidi.bidiClass(0x05D0), bidi.BidiClass.R)
		assert.eq(bidi.bidiClass(0x0627), bidi.BidiClass.AL)
		assert.eq(bidi.bidiClass(0x0661), bidi.BidiClass.AN)
	end)

	suite:case("mirror", function(assert)
		assert.eq(bidi.mirror(0x0028), 0x0029)
		assert.eq(bidi.mirror(0x00AB), 0x00BB)
	end)
end)

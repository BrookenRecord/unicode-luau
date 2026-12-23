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
	-- The reference implementation that the fuzzer compares with takes one paragraph.
	suite:case("resolveAsTheyDoAlone", function(assert)
		const paragraphs = {
			`a {ALEF}(1)\n`,
			`{RLI}{LRE}b\r\n`,
			"\u{85}",
			`{ALEF}{RLE}a{LRI}[\u{2029}`,
			`{PDI}{PDF}{BET}] 1,2\r`,
			`\u{2068}{ALEF}{PDI} a \u{1C}`,
			`c {GIMEL}`,
		}
		for _, direction in { "auto", "ltr", "rtl" } :: { bidi.Direction } do
			const whole = bidi.analyze(table.concat(paragraphs), direction)
			assert.eq(#whole.paragraphs, #paragraphs)
			local start = 0
			for position, paragraph in paragraphs do
				const alone = bidi.analyze(paragraph, direction)
				assert.eq(whole.paragraphs[position].index, start + 1)
				assert.eq(whole.paragraphs[position].level, alone.paragraphs[1].level)
				for index, _ in utf8.codes(paragraph) do
					assert.eq(bidi.levelAt(whole, start + index), bidi.levelAt(alone, index))
				end
				start += #paragraph
			end
		end
	end)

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
		-- BD16: at the 64th opening bracket, "stop processing BD16 for the remainder of the isolating run sequence and
		-- return an empty list". So the pairs found before it are gone too, as in Unicode's reference implementation.
		assert.eq(closingLevel(string.rep("(", 63), "(", ")"), 0)
		const pair = `{ALEF}({BET})a`
		const closing = #pair - 1
		assert.eq(bidi.levelAt(bidi.analyze(pair .. string.rep("(", 63), "ltr"), closing), 1)
		assert.eq(bidi.levelAt(bidi.analyze(pair .. string.rep("(", 64), "ltr"), closing), 0)
		-- Another isolating run sequence has a stack of its own.
		const other = `{LRI}{string.rep("(", 64)}{PDI}`
		assert.eq(bidi.levelAt(bidi.analyze(pair .. other, "ltr"), closing), 1)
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

-- X5c gives an FSI the direction of its first strong character, not counting isolates inside it.
test.suite("FirstStrongIsolates", function(suite)
	const FSI = "\u{2068}"

	--- The text with each FSI written as the RLI or LRI that X5c makes of it, found the long way.
	const function explicit(codepoints: { number }): string
		const result: { number } = {}
		for position, codepoint in codepoints do
			result[position] = codepoint
			if codepoint ~= 0x2068 then
				continue
			end
			result[position] = 0x2066
			local depth = 0
			for after = position + 1, #codepoints do
				const other = codepoints[after]
				if other >= 0x2066 and other <= 0x2068 then
					depth += 1
				elseif other == 0x2069 then
					depth -= 1
					if depth < 0 then
						break
					end
				elseif depth == 0 and (other == 0x61 or other == 0x05D0) then
					result[position] = if other == 0x05D0 then 0x2067 else 0x2066
					break
				end
			end
		end
		return utf8.char(table.unpack(result))
	end

	suite:case("take the direction inside them", function(assert)
		const POOL = { 0x2068, 0x2068, 0x2068, 0x2066, 0x2067, 0x2069, 0x2069, 0x61, 0x05D0, 0x20, 0x31 }
		local state = 1
		for _ = 1, 3000 do
			const codepoints: { number } = {}
			for position = 1, 24 do
				state = state * 48271 % 2147483647
				codepoints[position] = POOL[state * #POOL // 2147483647 + 1]
			end
			const text = utf8.char(table.unpack(codepoints))
			const actual, expected = bidi.analyze(text, "ltr"), bidi.analyze(explicit(codepoints), "ltr")
			for index, _ in utf8.codes(text) do
				if bidi.levelAt(actual, index) ~= bidi.levelAt(expected, index) then
					assert.eq(`{text} at byte {index}`, "the levels of an explicit isolate")
					return
				end
			end
		end
	end)

	suite:case("nested and unclosed", function(assert)
		const count = 1000
		const nested = string.rep(FSI, count) .. ALEF .. string.rep(PDI, count)
		assert.eq(bidi.levelAt(bidi.analyze(nested, "ltr"), 1), 0)
		assert.eq(bidi.baseDirection(string.rep(FSI, count) .. ALEF), nil)
		-- Only the last FSI holds a strong character of its own.
		const info = bidi.analyze(`{FSI}{FSI}{ALEF}`, "ltr")
		assert.eq(bidi.levelAt(info, 4), 2)
		assert.eq(bidi.levelAt(info, 7), 3)
	end)
end)

test.suite("IsolatesInOverrides", function(suite)
	const LRO = "\u{202D}"
	const RLO = "\u{202E}"

	--- The level of each character, with those that X9 removes left out.
	const function levelsOf(text: string, from: number, to: number): string
		const info = bidi.analyze(text, "ltr")
		const levels: { [number]: number } = {}
		for _, run in bidi.visualRuns(info, 1, #text) do
			for byte = run.index, run.finish do
				levels[byte] = run.level
			end
		end
		const order = bidi.visualOrder(info, 1, #text)
		table.sort(order)
		const parts: { string } = {}
		for _, index in order do
			if index >= from and index <= to then
				table.insert(parts, tostring(levels[index]))
			end
		end
		return table.concat(parts, " ")
	end

	suite:case("pairAsBD9Says", function(assert)
		-- X5c and X6a give the first FSI and PDI the class L, and they still match each other (BD9). In the second
		-- isolate, the inner pair is between two AN, which N1 reads as R, so it gets level 3.
		const second = `{RLI}\u{661}{RLI}{PDI}\u{661}{PDI}`
		assert.eq(levelsOf(second, 1, #second), "0 2 1 1 2 0")
		for _, override in { LRO, RLO } do
			for _, initiator in { LRI, RLI, "\u{2068}" } do
				const first = `{override}{initiator}{PDI}{PDF}`
				assert.eq(levelsOf(first .. second, #first + 1, #first + #second), "0 2 1 1 2 0")
			end
		end
	end)

	-- X10: an isolate affects the text around it only as a neutral character, whatever is in it. Without a PDI of its
	-- own, the text inside cannot end the isolate (BD9), and PDF cannot either (X7).
	suite:case("contentsDoNotReachTheTextAround", function(assert)
		const INSIDE = { LRO, RLO, RLE, LRE, PDF, LRI, RLI, "\u{2068}", "a", ALEF, "1", "\u{661}", "(", ")", " " }
		const AROUND = { ALEF, "a", "1", "\u{661}", "(", ")", " ", "\u{300}", "+", RLE, LRO, PDF }
		local state = 1
		const function random(limit: number): number
			state = state * 48271 % 2147483647
			return state * limit // 2147483647 + 1
		end
		const function pick(from: { string }, length: number): string
			const parts: { string } = {}
			for position = 1, length do
				parts[position] = from[random(#from)]
			end
			return table.concat(parts)
		end
		for _ = 1, 3000 do
			-- L1 resets isolate characters at the end of the line, so the line ends with a letter.
			const before, between, after = pick(AROUND, 4), pick(AROUND, 4), pick(AROUND, 4) .. "a"
			-- As many PDI as the isolate has initiators close them all.
			const contents = pick(INSIDE, 6)
			const _, initiators = string.gsub(contents, "\u{2066}", "")
			const _, more = string.gsub(contents, "\u{2067}", "")
			const _, others = string.gsub(contents, "\u{2068}", "")
			const closed = contents .. string.rep(PDI, initiators + more + others)
			const function around(inside: string): string
				const text = `{before}{LRI}{inside}{PDI}{between}{RLI}{inside}{PDI}{after}`
				const second = #before + 3 + #inside + 3
				const third = second + #between + 3 + #inside
				return `{levelsOf(text, 1, #before + 3)}|{levelsOf(text, second - 2, second + #between + 3)}|{levelsOf(
					text,
					third + 1,
					#text
				)}`
			end
			const filled, empty = around(closed), around("")
			if filled ~= empty then
				assert.eq(`{before} {contents} {between} {after}: {filled}`, empty)
				return
			end
		end
	end)
end)

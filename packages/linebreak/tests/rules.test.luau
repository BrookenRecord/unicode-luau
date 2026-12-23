--- Hand-written cases for each rule of UAX #14, through the public API. LineBreakTest.txt checks the rules against
--- each other; these name the rule that each case is about, and cover what that file cannot: mandatory breaks, offsets
--- and the behaviour of SA text.

const test = require("@std/test")

const linebreak = require("@unicode-linebreak")

const function mandatory(input: string): { boolean }
	const result: { boolean } = {}
	for _, entry in linebreak.breaks(input) do
		table.insert(result, entry.isMandatory)
	end
	return result
end

const function offsets(input: string): { number }
	const result: { number } = {}
	for _, entry in linebreak.breaks(input) do
		table.insert(result, entry.index)
	end
	return result
end

test.suite("LineBreakApi", function(suite)
	suite:case("emptyTextHasNoBreaks", function(assert)
		assert.eq(0, #linebreak.breaks(""))
		assert.eq(0, #linebreak.segments(""))
		assert.eq(0, #linebreak.split(""))
	end)

	suite:case("breaksAreByteOffsetsOfLineStarts", function(assert)
		-- "é" is two bytes, so "b" starts at byte 4.
		assert.eq({ 4, 5 }, offsets("é b"))
	end)

	suite:case("segmentsCarryOffsetsAndMandatory", function(assert)
		assert.eq({
			{ segment = "one ", index = 1, isMandatory = false },
			{ segment = "two\n", index = 5, isMandatory = true },
			{ segment = "three", index = 9, isMandatory = true },
		}, linebreak.segments("one two\nthree"))
	end)

	suite:case("invalidUtf8Errors", function(assert)
		assert.eq(false, (pcall(linebreak.breaks, "a\255b")))
	end)

	suite:case("lineBreakClass", function(assert)
		const classes = linebreak.LineBreakClass
		for _, codepoint in { -1, 0x110000, 0x7FFFFFFF } do
			assert.eq(classes.XX, linebreak.lineBreakClass(codepoint))
		end
		assert.eq(classes.AL, linebreak.lineBreakClass(0x41))
		assert.eq(classes.SP, linebreak.lineBreakClass(0x20))
		-- Before LB1: SA, AI, CJ and XX are reported as they are.
		assert.eq(classes.SA, linebreak.lineBreakClass(0x0E01))
		assert.eq(classes.AI, linebreak.lineBreakClass(0x2757))
		assert.eq(classes.CJ, linebreak.lineBreakClass(0x3041))
		assert.eq(classes.XX, linebreak.lineBreakClass(0x10FFFF))
		assert.eq(classes.QU, linebreak.lineBreakClass(0x201C))
		assert.eq(classes.ID, linebreak.lineBreakClass(0x4E00))
	end)
end)

test.suite("LineBreakRules", function(suite)
	suite:case("LB3EndOfTextIsMandatory", function(assert)
		assert.eq({ false, true }, mandatory("a b"))
	end)

	suite:case("LB4AfterBK", function(assert)
		assert.eq({ "a\u{2028}", "b" }, linebreak.split("a\u{2028}b"))
		assert.eq({ true, true }, mandatory("a\u{2028}b"))
	end)

	suite:case("LB5CRLFIsOneBreak", function(assert)
		assert.eq({ "a\r\n", "b" }, linebreak.split("a\r\nb"))
		assert.eq({ true, true }, mandatory("a\r\nb"))
		assert.eq({ "a\r", "b" }, linebreak.split("a\rb"))
		assert.eq({ "a\r", "\r\n", "b" }, linebreak.split("a\r\r\nb"))
		assert.eq({ "a\n", "\n", "b" }, linebreak.split("a\n\nb"))
		assert.eq({ "a\u{85}", "b" }, linebreak.split("a\u{85}b"))
	end)

	suite:case("LB6NoBreakBeforeHardBreak", function(assert)
		assert.eq({ "a \n", "b" }, linebreak.split("a \nb"))
	end)

	suite:case("LB7NoBreakBeforeSpaces", function(assert)
		assert.eq({ "a   ", "b" }, linebreak.split("a   b"))
	end)

	suite:case("LB8BreakAfterZeroWidthSpace", function(assert)
		assert.eq({ "a\u{200B}", "b" }, linebreak.split("a\u{200B}b"))
		assert.eq({ "a\u{200B}  ", "b" }, linebreak.split("a\u{200B}  b"))
		-- Even where a later rule would forbid the break.
		assert.eq({ "(\u{200B}", "a" }, linebreak.split("(\u{200B}a"))
	end)

	suite:case("LB8aNoBreakAfterZWJ", function(assert)
		assert.eq({ "a", "\u{4E00}" }, linebreak.split("a\u{4E00}"))
		assert.eq({ "a\u{200D}\u{4E00}" }, linebreak.split("a\u{200D}\u{4E00}"))
		assert.eq({ "\u{1F469}\u{200D}\u{1F4BB}" }, linebreak.split("\u{1F469}\u{200D}\u{1F4BB}"))
	end)

	suite:case("LB9MarksJoinTheirBase", function(assert)
		assert.eq({ "e\u{301} ", "b" }, linebreak.split("e\u{301} b"))
		-- The mark takes the class of its base, CP, so the pair is no break after "a" (LB13).
		assert.eq({ "a)\u{301}" }, linebreak.split("a)\u{301}"))
	end)

	suite:case("LB10MarkAfterSpaceIsAL", function(assert)
		assert.eq({ "a ", "\u{301}b" }, linebreak.split("a \u{301}b"))
		assert.eq({ "\u{301}1" }, linebreak.split("\u{301}1"))
	end)

	suite:case("LB11WordJoiner", function(assert)
		assert.eq({ "a\u{2060}b" }, linebreak.split("a\u{2060}b"))
		assert.eq({ "a \u{2060}b" }, linebreak.split("a \u{2060}b"))
	end)

	suite:case("LB12AndLB12aGlue", function(assert)
		assert.eq({ "a\u{A0}b" }, linebreak.split("a\u{A0}b"))
		assert.eq({ "a ", "\u{A0}b" }, linebreak.split("a \u{A0}b"))
		assert.eq({ "a-", "\u{A0}b" }, linebreak.split("a-\u{A0}b"))
	end)

	suite:case("LB13NoBreakBeforeClosers", function(assert)
		assert.eq({ "a !" }, linebreak.split("a !"))
		assert.eq({ "a )" }, linebreak.split("a )"))
		assert.eq({ "a /" }, linebreak.split("a /"))
	end)

	suite:case("LB14NoBreakAfterOpener", function(assert)
		assert.eq({ "(  a" }, linebreak.split("(  a"))
	end)

	suite:case("LB15aOpeningQuote", function(assert)
		assert.eq({ "\u{201C} a" }, linebreak.split("\u{201C} a"))
		assert.eq({ "x ", "\u{201C} a" }, linebreak.split("x \u{201C} a"))
		-- After glue it opens, as after a space.
		assert.eq({ "x\u{A0}\u{201C} a" }, linebreak.split("x\u{A0}\u{201C} a"))
		-- After a letter, the quotation mark does not open, so the space breaks.
		assert.eq({ "x\u{201C} ", "a" }, linebreak.split("x\u{201C} a"))
	end)

	suite:case("LB15bClosingQuote", function(assert)
		assert.eq({ "a \u{201D}" }, linebreak.split("a \u{201D}"))
		assert.eq({ "a \u{201D}." }, linebreak.split("a \u{201D}."))
		assert.eq({ "a ", "\u{201D}b" }, linebreak.split("a \u{201D}b"))
	end)

	suite:case("LB15cAndLB15dInfix", function(assert)
		assert.eq({ "a ", ".5" }, linebreak.split("a .5"))
		assert.eq({ "a .b" }, linebreak.split("a .b"))
	end)

	suite:case("LB16CloserBeforeNonstarter", function(assert)
		assert.eq({ ") \u{3005}" }, linebreak.split(") \u{3005}"))
		assert.eq({ "a ", "\u{3005}" }, linebreak.split("a \u{3005}"))
	end)

	suite:case("LB17BetweenEmDashes", function(assert)
		assert.eq({ "\u{2014} \u{2014}" }, linebreak.split("\u{2014} \u{2014}"))
		assert.eq({ "\u{2014}\u{2014}" }, linebreak.split("\u{2014}\u{2014}"))
	end)

	suite:case("LB18BreakAfterSpaces", function(assert)
		assert.eq({ "The ", "quick ", "fox" }, linebreak.split("The quick fox"))
	end)

	suite:case("LB19Quotes", function(assert)
		assert.eq({ 'a"b"c' }, linebreak.split('a"b"c'))
		-- LB18 comes first: a space before a quotation mark still breaks.
		assert.eq({ "a ", "'b' ", "c" }, linebreak.split("a 'b' c"))
	end)

	suite:case("LB19aEastAsianQuotes", function(assert)
		-- Between ideographs, an opening quotation mark allows a break before it.
		assert.eq({ "\u{4E00}", "\u{201C}\u{4E00}" }, linebreak.split("\u{4E00}\u{201C}\u{4E00}"))
		-- Next to a letter that is not East Asian, it does not.
		assert.eq({ "a\u{201C}\u{4E00}" }, linebreak.split("a\u{201C}\u{4E00}"))
		assert.eq({ "\u{4E00}\u{201C}a" }, linebreak.split("\u{4E00}\u{201C}a"))
	end)

	suite:case("LB20ContingentBreak", function(assert)
		assert.eq({ "a", "\u{FFFC}", "b" }, linebreak.split("a\u{FFFC}b"))
	end)

	suite:case("LB20aWordInitialHyphen", function(assert)
		assert.eq({ "-a" }, linebreak.split("-a"))
		assert.eq({ "x ", "-a" }, linebreak.split("x -a"))
		assert.eq({ "x ", "\u{2010}a" }, linebreak.split("x \u{2010}a"))
		assert.eq({ "x-", "a" }, linebreak.split("x-a"))
	end)

	suite:case("LB21BreakAfterHyphens", function(assert)
		assert.eq({ "well-", "known" }, linebreak.split("well-known"))
		assert.eq({ "well\u{2010}", "known" }, linebreak.split("well\u{2010}known"))
		assert.eq({ "a\u{0F0B}", "b" }, linebreak.split("a\u{0F0B}b"))
		assert.eq({ "\u{B4}a" }, linebreak.split("\u{B4}a"))
	end)

	suite:case("LB21aHebrewHyphen", function(assert)
		assert.eq({ "\u{5D0}-a" }, linebreak.split("\u{5D0}-a"))
		assert.eq({ "\u{5D0}-", "\u{5D1}" }, linebreak.split("\u{5D0}-\u{5D1}"))
	end)

	suite:case("LB21bSolidusBeforeHebrew", function(assert)
		assert.eq({ "a/\u{5D0}" }, linebreak.split("a/\u{5D0}"))
	end)

	suite:case("LB22Inseparable", function(assert)
		assert.eq({ "a\u{2026}" }, linebreak.split("a\u{2026}"))
		assert.eq({ "\u{4E00}\u{2026}" }, linebreak.split("\u{4E00}\u{2026}"))
	end)

	suite:case("LB23LettersAndDigits", function(assert)
		assert.eq({ "a1b2" }, linebreak.split("a1b2"))
	end)

	suite:case("LB23aPrefixBeforeIdeograph", function(assert)
		assert.eq({ "$\u{4E00}" }, linebreak.split("$\u{4E00}"))
		assert.eq({ "\u{4E00}%" }, linebreak.split("\u{4E00}%"))
	end)

	suite:case("LB24AffixesAndLetters", function(assert)
		assert.eq({ "$a" }, linebreak.split("$a"))
		assert.eq({ "a%" }, linebreak.split("a%"))
	end)

	suite:case("LB25Numbers", function(assert)
		assert.eq({ "$(12.34)" }, linebreak.split("$(12.34)"))
		assert.eq({ "12,345.67%" }, linebreak.split("12,345.67%"))
		assert.eq({ "(12)%" }, linebreak.split("(12)%"))
		-- A number takes one closing character before a percent sign, not two.
		assert.eq({ "1}%" }, linebreak.split("1}%"))
		assert.eq({ "1}}", "%" }, linebreak.split("1}}%"))
		assert.eq({ "(1))", "%" }, linebreak.split("(1))%"))
		assert.eq({ "$(.5)" }, linebreak.split("$(.5)"))
		assert.eq({ "-5" }, linebreak.split("-5"))
		assert.eq({ "1/2" }, linebreak.split("1/2"))
		assert.eq({ "1 ", "%" }, linebreak.split("1 %"))
	end)

	suite:case("LB26AndLB27Korean", function(assert)
		assert.eq({ "\u{1100}\u{1161}\u{11A8}" }, linebreak.split("\u{1100}\u{1161}\u{11A8}"))
		assert.eq({ "\u{AC00}", "\u{AC00}" }, linebreak.split("\u{AC00}\u{AC00}"))
		assert.eq({ "\u{AC00}%" }, linebreak.split("\u{AC00}%"))
	end)

	suite:case("LB28Letters", function(assert)
		assert.eq({ "word" }, linebreak.split("word"))
	end)

	suite:case("LB28aAksara", function(assert)
		-- Balinese ka, adeg adeg (VI), ka.
		assert.eq({ "\u{1B13}\u{1B44}\u{1B13}" }, linebreak.split("\u{1B13}\u{1B44}\u{1B13}"))
		assert.eq({ "\u{1B13}", "\u{1B13}" }, linebreak.split("\u{1B13}\u{1B13}"))
		-- Batak AS AS VF.
		assert.eq({ "\u{1BC0}\u{1BC0}\u{1BF2}" }, linebreak.split("\u{1BC0}\u{1BC0}\u{1BF2}"))
		-- Kawi repha (AP) before a letter.
		assert.eq({ "\u{11F02}\u{11F04}" }, linebreak.split("\u{11F02}\u{11F04}"))
		-- U+25CC DOTTED CIRCLE stands in for an aksara.
		assert.eq({ "\u{25CC}\u{1B44}\u{1B13}" }, linebreak.split("\u{25CC}\u{1B44}\u{1B13}"))
		-- Another circle does not: VI is not a combining mark, so it neither attaches nor joins.
		assert.eq({ "\u{25CF}", "\u{1B44}", "\u{1B13}" }, linebreak.split("\u{25CF}\u{1B44}\u{1B13}"))
	end)

	suite:case("LB29InfixBeforeLetter", function(assert)
		assert.eq({ "e.g." }, linebreak.split("e.g."))
	end)

	suite:case("LB30Parentheses", function(assert)
		assert.eq({ "a(b)c" }, linebreak.split("a(b)c"))
		assert.eq({ "a", "\u{FF08}b" }, linebreak.split("a\u{FF08}b"))
	end)

	suite:case("LB30aRegionalIndicatorPairs", function(assert)
		const flag = "\u{1F1EF}\u{1F1F5}"
		assert.eq({ flag, flag }, linebreak.split(flag .. flag))
		assert.eq({ flag, flag, "\u{1F1EF}" }, linebreak.split(flag .. flag .. "\u{1F1EF}"))
		-- Marks inside a flag do not change the pairing.
		assert.eq({ "\u{1F1EF}\u{301}\u{1F1F5}", flag }, linebreak.split("\u{1F1EF}\u{301}\u{1F1F5}" .. flag))
	end)

	suite:case("LB30bEmojiModifiers", function(assert)
		assert.eq({ "\u{1F466}\u{1F3FB}" }, linebreak.split("\u{1F466}\u{1F3FB}"))
		-- An unassigned pictographic code point may be an emoji base in a later Unicode version.
		assert.eq({ "\u{1F02C}\u{1F3FB}" }, linebreak.split("\u{1F02C}\u{1F3FB}"))
		assert.eq({ "\u{4E00}", "\u{1F3FB}" }, linebreak.split("\u{4E00}\u{1F3FB}"))
	end)

	suite:case("LB31BreakEverywhereElse", function(assert)
		assert.eq({ "\u{4E00}", "\u{4E8C}", "\u{4E09}" }, linebreak.split("\u{4E00}\u{4E8C}\u{4E09}"))
	end)
end)

test.suite("ComplexContext", function(suite)
	-- Thai is SA. Without a dictionary, a run of SA letters has no break inside it.
	suite:case("noBreaksInsideARun", function(assert)
		assert.eq({ "สวัสดีครับ" }, linebreak.split("สวัสดีครับ"))
	end)

	suite:case("spacesStillBreak", function(assert)
		assert.eq({ "สวัสดี ", "ครับ" }, linebreak.split("สวัสดี ครับ"))
	end)

	suite:case("zeroWidthSpaceMarksABreak", function(assert)
		assert.eq(
			{ "สวัสดี\u{200B}", "ครับ" },
			linebreak.split("สวัสดี\u{200B}ครับ")
		)
	end)

	suite:case("marksAreCombiningMarks", function(assert)
		-- U+0E31 is SA and Mn, so LB1 makes it CM. After a space it cannot attach, so LB10 makes it AL.
		assert.eq({ "a ", "\u{E31}b" }, linebreak.split("a \u{E31}b"))
	end)
end)

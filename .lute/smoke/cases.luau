--- A few cases per package, written in plain Luau so that they run in any runtime. `lute run smoke` runs them in Roblox
--- after installing the packages the way Wally does, and `lute run test` runs them in Lute. The full conformance suites
--- run in Lute only.
---
--- Returns a description of each failure; an empty list means that every case passed.

const bidi = require("@unicode-bidi")
const casemap = require("@unicode-casemap")
const core = require("@unicode-core")
const linebreak = require("@unicode-linebreak")
const normalization = require("@unicode-normalization")
const properties = require("@unicode-properties")
const segmentation = require("@unicode-segmentation")
const width = require("@unicode-width")

return function(): { string }
	const failures: { string } = {}
	local count = 0

	const function check(name: string, actual: unknown, expected: unknown)
		count += 1
		if actual ~= expected then
			table.insert(failures, `{name}: expected {tostring(expected)}, got {tostring(actual)}`)
		end
	end

	const encoded = core.base64.encode(buffer.fromstring("unicode-luau"))
	check("core: base64 encodes", buffer.tostring(encoded), "dW5pY29kZS1sdWF1")
	check("core: base64 round-trips", buffer.tostring(core.base64.decode(encoded)), "unicode-luau")
	const packed = core.rangeTable.packRanges({ { from = 0x41, to = 0x5A, category = 3 } })
	check("core: range table finds a code point", core.rangeTable.lookupCategory(packed, 0x4D), 3)
	check("core: range table misses a code point", core.rangeTable.lookupCategory(packed, 0x61), 0)

	check("properties: general category", properties.generalCategory(0x0663), "Nd")
	check("properties: east asian width", properties.eastAsianWidth(0x4E00), "W")
	check("properties: script", properties.script(0x0627), "Arabic")
	check("properties: script extensions", #properties.scriptExtensions(0x0660), 3)
	check("properties: emoji", properties.isExtendedPictographic(0x1F600), true)
	check("properties: unassigned", properties.generalCategory(0x10FFFF), "Cn")

	check("segmentation: flags and a combining mark", segmentation.countGraphemes("\u{1F1EF}\u{1F1F5}e\u{301}"), 2)
	check(
		"segmentation: emoji ZWJ sequence",
		segmentation.countGraphemes("\u{1F469}\u{200D}\u{1F469}\u{200D}\u{1F467}"),
		1
	)
	check("segmentation: CR LF", #segmentation.splitGraphemes("a\r\nb"), 3)
	check("segmentation: Devanagari conjunct", segmentation.countGraphemes("\u{0915}\u{094D}\u{0937}"), 1)
	const words = segmentation.words("Hello, world!")
	check("segmentation: words", #words, 5)
	check("segmentation: word is word-like", words[1].isWordLike, true)
	check("segmentation: punctuation is not word-like", words[2].isWordLike, false)
	check("segmentation: decimal number", segmentation.splitWords("pi is 3.14")[5], "3.14")
	check("segmentation: sentences", segmentation.splitSentences("Hello!  Next")[1], "Hello!  ")
	check("segmentation: word category", segmentation.wordCategory(0x41), segmentation.WordCategory.ALetter)

	check("linebreak: spaces", #linebreak.split("The quick fox"), 3)
	check("linebreak: CR LF is mandatory", linebreak.breaks("a\r\nb")[1].isMandatory, true)
	check("linebreak: ideographs", #linebreak.split("\u{65E5}\u{672C}\u{8A9E}\u{3002}"), 3)
	check("linebreak: number", linebreak.split("costs $(12.50)!")[2], "$(12.50)!")
	check("linebreak: class", linebreak.lineBreakClass(0x0E01), linebreak.LineBreakClass.SA)

	-- "abc " then Hebrew alef, bet, gimel: the Hebrew reads right to left.
	const mixed = bidi.analyze("abc \u{5D0}\u{5D1}\u{5D2}")
	check("bidi: paragraph level", mixed.paragraphs[1].level, 0)
	check("bidi: visual order", table.concat(bidi.visualOrder(mixed, 1, 10), " "), "1 2 3 4 9 7 5")
	-- Arabic alef, a space, then 123: the paragraph is right to left, and the number stays left to right.
	const arabic = bidi.analyze("\u{627} 123")
	const runs = bidi.visualRuns(arabic, 1, #"\u{627} 123")
	check("bidi: arabic number first", runs[1].index, 4)
	check("bidi: arabic number level", runs[1].level, 2)
	check("bidi: mirror", bidi.mirror(0x28), 0x29)

	check("normalization: NFC composes", normalization.nfc("e\u{301}"), "\u{E9}")
	check("normalization: NFD decomposes", normalization.nfd("\u{E9}"), "e\u{301}")
	check("normalization: Hangul", normalization.nfc("\u{1100}\u{1161}\u{11A8}"), "\u{AC01}")
	check("normalization: NFKC", normalization.nfkc("\u{FB01}\u{2460}"), "fi1")
	check("normalization: quick check", normalization.quickCheck("e\u{301}", "NFC"), "maybe")
	check("normalization: combining class", normalization.canonicalCombiningClass(0x301), 230)

	check("casemap: upper", casemap.upper("stra\u{DF}e"), "STRASSE")
	check(
		"casemap: final sigma",
		casemap.lower("\u{39F}\u{394}\u{3A5}\u{3A3}\u{3A3}\u{395}\u{3A5}\u{3A3}"),
		"\u{3BF}\u{3B4}\u{3C5}\u{3C3}\u{3C3}\u{3B5}\u{3C5}\u{3C2}"
	)
	check("casemap: title", casemap.title("hello \u{1C6}emal"), "Hello \u{1C5}emal")
	check("casemap: fold", casemap.equalsFolded("STRASSE", "stra\u{DF}e"), true)

	check("width: ascii", width.width("hello"), 5)
	check("width: wide", width.width("\u{65E5}\u{672C}"), 4)
	check("width: emoji ZWJ sequence", width.width("\u{1F469}\u{200D}\u{1F4BB}"), 2)
	check("width: ambiguous in CJK mode", width.widthCjk("\u{A1}"), 2)
	check("width: control", width.codepointWidth(0x1B), nil)
	check("width: clusters", width.clusters("e\u{301}\u{65E5}")[2].width, 2)

	if count == 0 then
		table.insert(failures, "no case ran")
	end
	return failures
end

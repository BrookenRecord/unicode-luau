--- Settings shared by the commands in `.lute/`. One Unicode version applies to every package.

const UNICODE_VERSION = "17.0.0"

return {
	UNICODE_VERSION = UNICODE_VERSION,
	UNICODE_BASE_URL = "https://www.unicode.org/Public/" .. UNICODE_VERSION .. "/ucd/",
	UNICODE_DATA_DIR = "unicode-data",
	UNICODE_FILES = {
		"auxiliary/GraphemeBreakProperty.txt",
		"auxiliary/WordBreakProperty.txt",
		"auxiliary/SentenceBreakProperty.txt",
		"auxiliary/GraphemeBreakTest.txt",
		"auxiliary/WordBreakTest.txt",
		"auxiliary/SentenceBreakTest.txt",
		"auxiliary/LineBreakTest.txt",
		"LineBreak.txt",
		"DerivedCoreProperties.txt",
		"extracted/DerivedGeneralCategory.txt",
		"emoji/emoji-data.txt",
		"EastAsianWidth.txt",
		"Scripts.txt",
		"ScriptExtensions.txt",
		"PropertyValueAliases.txt",
		"extracted/DerivedBidiClass.txt",
		"BidiBrackets.txt",
		"BidiMirroring.txt",
		"BidiTest.txt",
		"BidiCharacterTest.txt",
		"UnicodeData.txt",
		"DerivedNormalizationProps.txt",
		"NormalizationTest.txt",
		"SpecialCasing.txt",
		"CaseFolding.txt",
		"HangulSyllableType.txt",
		"PropList.txt",
		"extracted/DerivedJoiningGroup.txt",
		"extracted/DerivedJoiningType.txt",
		"extracted/DerivedCombiningClass.txt",
		"emoji/emoji-variation-sequences.txt",
	},

	--- Files that Unicode publishes next to the Unicode Character Database, not in it.
	UNICODE_EMOJI_URL = "https://www.unicode.org/Public/" .. UNICODE_VERSION .. "/emoji/",
	UNICODE_EMOJI_FILES = { "emoji-test.txt" },

	--- Unicode's own implementation of the bidirectional algorithm, which `lute run fuzz bidi` compares with.
	BIDI_REFERENCE_URL = "https://www.unicode.org/Public/PROGRAMS/BidiReferenceC/" .. UNICODE_VERSION .. "/",
	BIDI_REFERENCE_FILES = {
		"ReadMe.txt",
		"include/bidiref.h",
		"source/bidiref.c",
		"source/bidirefp.h",
		"source/brinput.c",
		"source/brrule.c",
		"source/brtable.c",
		"source/brtest.c",
		"source/brutils.c",
	},

	--- The Wally scope every package is published under. Wally accepts only lowercase scopes.
	WALLY_SCOPE = "brookenrecord",
	WALLY_REGISTRY = "https://github.com/UpliftGames/wally-index",

	--- Every package, in dependency order. `directory` is under `packages/`.
	PACKAGES = {
		{ directory = "core", name = "unicode-core" },
		{ directory = "properties", name = "unicode-properties" },
		{ directory = "segmentation", name = "unicode-segmentation" },
		{ directory = "linebreak", name = "unicode-linebreak" },
		{ directory = "bidi", name = "unicode-bidi" },
		{ directory = "normalization", name = "unicode-normalization" },
		{ directory = "casemap", name = "unicode-casemap" },
		{ directory = "width", name = "unicode-width" },
	},
}

local UNICODE_VERSION = "17.0.0"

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
		"DerivedCoreProperties.txt",
		"extracted/DerivedGeneralCategory.txt",
		"emoji/emoji-data.txt",
	},
}

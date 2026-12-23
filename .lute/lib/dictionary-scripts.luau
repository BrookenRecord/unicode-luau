--- Where ICU finds words with a dictionary, which UAX #29 leaves to implementations. The packages do not, so the fuzzers
--- that depend on word boundaries leave these code points out of their inputs.

const lineBreakData = require("@unicode-linebreak/generated/line-break-data")
const linebreak = require("@unicode-linebreak")
const properties = require("@unicode-properties")

const COMPLEX_CONTEXT = lineBreakData.classes.SA
const SCRIPTS: { [string]: boolean } = { Han = true, Hangul = true, Hiragana = true, Katakana = true }

--- Whether ICU uses only the rules of UAX #29 for a code point.
const function findsWordsWithoutDictionary(codepoint: number): boolean
	return linebreak.lineBreakClass(codepoint) ~= COMPLEX_CONTEXT and not SCRIPTS[properties.script(codepoint)]
end

return table.freeze({ findsWordsWithoutDictionary = findsWordsWithoutDictionary })

--- Where ICU finds words with a dictionary, which UAX #29 leaves to implementations. The packages do not, so the fuzzers
--- that depend on word boundaries leave these code points out of their inputs.

const inputs = require("./fuzz-inputs")

const SCRIPTS: { [string]: boolean } = { Han = true, Hangul = true, Hiragana = true, Katakana = true }

--- Returns a function that tells whether ICU uses only the rules of UAX #29 for a code point.
const function findsWordsWithoutDictionary(): (codepoint: number) -> boolean
	const lineBreak = inputs.readValues("LineBreak.txt")
	const script = inputs.readValues("Scripts.txt")
	return function(codepoint: number): boolean
		return lineBreak[codepoint] ~= "SA" and not SCRIPTS[script[codepoint]]
	end
end

return table.freeze({ findsWordsWithoutDictionary = findsWordsWithoutDictionary })

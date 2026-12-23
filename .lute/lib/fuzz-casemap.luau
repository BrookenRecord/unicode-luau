--- The case mapping fuzzer, compared with ICU (`fuzz/icu`). The results are the text in lowercase, uppercase and title
--- case, and its full case folding.

const casemap = require("@unicode-casemap")
const casemapData = require("@unicode-casemap/generated/casemap-data")
const findsWordsWithoutDictionary = require("./dictionary-scripts").findsWordsWithoutDictionary
const inputs = require("./fuzz-inputs")
const rangeTable = require("@unicode-core").rangeTable

--- Texts that the rules single out, written out so that every run includes them.
const CORPUS = {
	"",
	"stra\u{DF}e \u{1E9E} \u{FB03} \u{149} \u{390} \u{130}",
	"\u{39F}\u{394}\u{3A5}\u{3A3}\u{3A3}\u{395}\u{3A5}\u{3A3} \u{3A3} \u{391}\u{3A3}'\u{391} \u{391}\u{3A3}^\u{391}",
	"\u{391}\u{3A3}\u{2B0} \u{2B0}\u{3A3} \u{391}\u{345}\u{3A3}\u{345}",
	"hello wORLD 'quoted' o'neill 3RD \u{1C6}emal \u{1F80}\u{1FB3}",
}

--- Code points with a part in the rules: sigma, letters and marks around it, apostrophes, word breakers, ligatures and
--- digraphs.
const EXTRAS = {
	0x0020,
	0x0027,
	0x002E,
	0x0031,
	0x003A,
	0x0041,
	0x005E,
	0x0061,
	0x00AD,
	0x00DF,
	0x0130,
	0x0149,
	0x01C4,
	0x01C5,
	0x01C6,
	0x02B0,
	0x0301,
	0x0345,
	0x0391,
	0x03A3,
	0x03B1,
	0x03C2,
	0x03C3,
	0x1E9E,
	0x1F80,
	0x1F88,
	0x2019,
	0xFB01,
}

--- The pool has one code point for each combination of the flags of a case record. Title case depends on words.
const function source(): inputs.Source
	const pool = inputs.representatives(function(codepoint)
		const value = rangeTable.lookupCategoryWithAscii(casemapData.asciiData, casemapData.rangeData, codepoint)
		const records = if codepoint % 2 == 0 then casemapData.evenRecords else casemapData.oddRecords
		return casemapData.recordFlags[records[value + 1]]
	end, EXTRAS)
	return { corpus = CORPUS, pool = pool, accepts = findsWordsWithoutDictionary }
end

const function describe(text: string): { string }
	return {
		inputs.encodeLine(casemap.lower(text)),
		inputs.encodeLine(casemap.upper(text)),
		inputs.encodeLine(casemap.title(text)),
		inputs.encodeLine(casemap.fold(text)),
	}
end

return table.freeze({
	source = source,
	describe = describe,
})

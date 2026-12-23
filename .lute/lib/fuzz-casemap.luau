--- The case mapping fuzzers, compared with ICU (`fuzz/icu`). The results of `casemap` are the text in lowercase and
--- uppercase, and its full case folding. That of `titlecase` is the text in title case, which depends on words, so only
--- its inputs leave out the scripts whose words ICU finds with a dictionary.

const casemap = require("@unicode-casemap")
const findsWordsWithoutDictionary = require("./dictionary-scripts").findsWordsWithoutDictionary
const inputs = require("./fuzz-inputs")

--- Texts that the rules single out, written out so that every run includes them.
const CORPUS = {
	"",
	"stra\u{DF}e \u{1E9E} \u{FB03} \u{149} \u{390} \u{130}",
	"\u{39F}\u{394}\u{3A5}\u{3A3}\u{3A3}\u{395}\u{3A5}\u{3A3} \u{3A3} \u{391}\u{3A3}'\u{391} \u{391}\u{3A3}^\u{391}",
	"\u{391}\u{3A3}\u{2B0} \u{2B0}\u{3A3} \u{391}\u{345}\u{3A3}\u{345}",
	-- Final_Sigma looks past any number of Case_Ignorable characters.
	"\u{391}\u{301}\u{345}\u{301}\u{3A3} \u{391}\u{3A3}\u{301}\u{345}\u{301}\u{391} \u{301}\u{3A3}",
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

--- Around the code point: a sigma that it may make final or not, and letters that show whether it starts a word.
const CONTEXTS = {
	{ "\u{391}", "\u{3A3}" },
	{ "\u{391}\u{3A3}", "\u{391}" },
	{ "", "\u{3A3}" },
	{ "\u{391}\u{3A3}", "" },
	{ "", "a" },
	{ "a", "a" },
}

--- What the rules can tell apart: Cased, Case_Ignorable, which of the simple and full mappings a code point has and,
--- for title case, its Word_Break class.
const function kinds(usesWords: boolean): (codepoint: number) -> string
	const cased = inputs.readValues("DerivedCoreProperties.txt", "Cased")
	const ignorable = inputs.readValues("DerivedCoreProperties.txt", "Case_Ignorable")
	const wordBreak = inputs.readValues("auxiliary/WordBreakProperty.txt")
	const unicodeData = inputs.readUnicodeData()
	const special = inputs.readValues("SpecialCasing.txt")
	const folding = inputs.readValues("CaseFolding.txt")
	return function(codepoint: number): string
		const parts: { string } = {}
		const function add(condition: boolean, name: string)
			if condition then
				table.insert(parts, name)
			end
		end
		add(cased[codepoint] == "Cased", "cased")
		add(ignorable[codepoint] == "Case_Ignorable", "ignorable")
		if const fields = unicodeData[codepoint] then
			add(fields[12] ~= "", "upper")
			add(fields[13] ~= "", "lower")
			add(fields[14] ~= "" and fields[14] ~= fields[12], "title")
		end
		add(special[codepoint] ~= nil, "special")
		add(folding[codepoint] ~= nil, "folds")
		if usesWords then
			table.insert(parts, wordBreak[codepoint])
		end
		return table.concat(parts, " ")
	end
end

const function source(isTitleCase: boolean): inputs.Source
	const kindOf = kinds(isTitleCase)
	const accepts = if isTitleCase then findsWordsWithoutDictionary() else nil
	const pool: { number } = {}
	for _, codepoint in
		inputs.representatives(function(codepoint)
			return if accepts and not accepts(codepoint) then "excluded" else kindOf(codepoint)
		end, EXTRAS)
	do
		if accepts == nil or accepts(codepoint) then
			table.insert(pool, codepoint)
		end
	end
	return {
		corpus = CORPUS,
		kindOf = kindOf,
		pool = pool,
		accepts = accepts,
		sweep = inputs.inContexts(CONTEXTS, " "),
	}
end

return table.freeze({
	casemap = table.freeze({
		source = function(): inputs.Source
			return source(false)
		end,
		describe = function(text: string): { string }
			return {
				inputs.encodeLine(casemap.lower(text)),
				inputs.encodeLine(casemap.upper(text)),
				inputs.encodeLine(casemap.fold(text)),
			}
		end,
	}),
	titlecase = table.freeze({
		source = function(): inputs.Source
			return source(true)
		end,
		describe = function(text: string): { string }
			return { inputs.encodeLine(casemap.title(text)) }
		end,
	}),
})

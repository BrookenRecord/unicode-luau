const casemap = require("@self/casemap")

const api = {}

--- The text in lowercase: the full Lowercase_Mapping of each code point, with U+03A3 GREEK CAPITAL LETTER SIGMA
--- becoming U+03C2 at the end of a word. Returns the text itself when nothing changes. Errors on invalid UTF-8.
function api.lower(text: string): string
	return casemap.lower(text)
end

--- The text in uppercase: the full Uppercase_Mapping of each code point, so that `ß` becomes `SS`.
function api.upper(text: string): string
	return casemap.upper(text)
end

--- The text in title case: in each word, as unicode-segmentation finds words, the first cased code point takes its
--- full Titlecase_Mapping and the rest of the word its full Lowercase_Mapping. Code points before the first cased one
--- stay as they are.
function api.title(text: string): string
	return casemap.title(text)
end

--- The full case folding of the text, for comparing text without regard to case.
function api.fold(text: string): string
	return casemap.fold(text)
end

--- Whether two texts are equal without regard to case: whether their full case foldings are equal (default caseless
--- matching, D144). It is not canonical caseless matching (D145), which normalizes both texts to NFD before and after
--- folding them.
function api.equalsFolded(a: string, b: string): boolean
	return casemap.equalsFolded(a, b)
end

--- The Simple_Lowercase_Mapping of a code point: one code point, itself when it has none.
function api.simpleLower(codepoint: number): number
	return casemap.simpleLower(codepoint)
end

--- The Simple_Uppercase_Mapping of a code point.
function api.simpleUpper(codepoint: number): number
	return casemap.simpleUpper(codepoint)
end

--- The Simple_Titlecase_Mapping of a code point.
function api.simpleTitle(codepoint: number): number
	return casemap.simpleTitle(codepoint)
end

--- The Simple_Case_Folding of a code point: the C and S mappings of CaseFolding.txt.
function api.simpleFold(codepoint: number): number
	return casemap.simpleFold(codepoint)
end

--- Whether a code point is Cased: uppercase, lowercase or titlecase.
function api.isCased(codepoint: number): boolean
	return casemap.isCased(codepoint)
end

--- Whether a code point is Case_Ignorable: skipped when looking for the cased letters around U+03A3.
function api.isCaseIgnorable(codepoint: number): boolean
	return casemap.isCaseIgnorable(codepoint)
end

return table.freeze(api)

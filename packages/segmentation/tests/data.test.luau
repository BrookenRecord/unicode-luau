--- Checks the tables against the Unicode files they come from, for every code point.

const test = require("@std/test")

const alphabeticData = require("../src/generated/alphabetic-data")
const incbData = require("../src/generated/incb-data")
const rangeTable = require("@unicode-core").rangeTable
const segmenter = require("@unicode-segmentation")
const testData = require("./test-data")
const unicodeData = require("./unicodeData")

type Data = { read asciiData: buffer, read rangeData: buffer }

const function isSurrogate(codepoint: number): boolean
	return codepoint >= 0xD800 and codepoint <= 0xDFFF
end

--- The number that `categories` gives the value of each code point. "Other" is the category Any.
const function categoryOf(values: { [number]: string }, categories: { [string]: number }): (number) -> number
	return function(codepoint: number): number
		const value = values[codepoint]
		return categories[if value == "Other" then "Any" else value]
	end
end

const function lookup(data: Data): (number) -> number
	return function(codepoint: number): number
		return rangeTable.lookupCategoryWithAscii(data.asciiData, data.rangeData, codepoint)
	end
end

test.suite("SegmentationData", function(suite)
	suite:case("graphemeCategory", function(assert)
		const values = unicodeData.values("auxiliary/GraphemeBreakProperty.txt")
		const pictographic = unicodeData.values("emoji/emoji-data.txt", "Extended_Pictographic")
		const expected = categoryOf(values, segmenter.GraphemeCategory :: { [string]: number })
		assert.eq(
			unicodeData.firstDifference(segmenter.graphemeCategory, function(codepoint)
				if isSurrogate(codepoint) then
					-- UTF-8 cannot hold them, so the table leaves them out.
					return segmenter.GraphemeCategory.Any
				elseif pictographic[codepoint] == "Extended_Pictographic" then
					return segmenter.GraphemeCategory.Extended_Pictographic
				end
				return expected(codepoint)
			end),
			nil
		)
	end)

	suite:case("wordCategory", function(assert)
		const values = unicodeData.values("auxiliary/WordBreakProperty.txt")
		assert.eq(
			unicodeData.firstDifference(
				segmenter.wordCategory,
				categoryOf(values, segmenter.WordCategory :: { [string]: number })
			),
			nil
		)
	end)

	suite:case("sentenceCategory", function(assert)
		const values = unicodeData.values("auxiliary/SentenceBreakProperty.txt")
		assert.eq(
			unicodeData.firstDifference(
				segmenter.sentenceCategory,
				categoryOf(values, segmenter.SentenceCategory :: { [string]: number })
			),
			nil
		)
	end)

	suite:case("alphabetic", function(assert)
		const alphabetic = unicodeData.values("DerivedCoreProperties.txt", "Alphabetic")
		assert.eq(
			unicodeData.firstDifference(lookup(alphabeticData), function(codepoint)
				return if alphabetic[codepoint] == "Alphabetic" then alphabeticData.categories.Alphabetic else 0
			end),
			nil
		)
	end)

	suite:case("indicConjunctBreak", function(assert)
		const conjunct = unicodeData.values("DerivedCoreProperties.txt", "InCB")
		assert.eq(
			unicodeData.firstDifference(lookup(incbData), function(codepoint)
				const value = conjunct[codepoint]
				if value == "Consonant" then
					return incbData.categories.Consonant
				end
				return if value == "Linker" then incbData.categories.Linker else 0
			end),
			nil
		)
	end)
end)

-- A word is word-like if it has an Alphabetic code point or one of General_Category N, as the README defines it.
test.suite("IsWordLike", function(suite)
	const alphabetic = unicodeData.values("DerivedCoreProperties.txt", "Alphabetic")
	const generalCategory = unicodeData.values("extracted/DerivedGeneralCategory.txt")

	const function isWordLike(text: string): boolean
		for _, codepoint in utf8.codes(text) do
			if alphabetic[codepoint] == "Alphabetic" or string.sub(generalCategory[codepoint], 1, 1) == "N" then
				return true
			end
		end
		return false
	end

	suite:case("of every code point", function(assert)
		assert.eq(
			unicodeData.firstDifference(function(codepoint)
				return not isSurrogate(codepoint) and segmenter.words(utf8.char(codepoint))[1].isWordLike
			end, function(codepoint)
				return not isSurrogate(codepoint) and isWordLike(utf8.char(codepoint))
			end),
			nil
		)
	end)

	suite:case("of the words of WordBreakTest.txt", function(assert)
		for _, entry in testData.word do
			for _, word in segmenter.words(entry.input) do
				assert.eq(word.isWordLike, isWordLike(word.segment))
			end
		end
	end)
end)

type Case = { read input: string, read expected: { read string } }

test.suite("OfficialCases", function(suite)
	const function countedAsStated(name: string, cases: { read Case })
		suite:case(`every case of {name}BreakTest.txt`, function(assert)
			const total = string.match(unicodeData.read(`auxiliary/{name}BreakTest.txt`), "\n# Lines: (%d+)")
			assert.eq(#cases, tonumber(total))
		end)
	end
	countedAsStated("Grapheme", testData.grapheme)
	countedAsStated("Word", testData.word)
	countedAsStated("Sentence", testData.sentence)
end)

--- The texts that sweep each code point must make every kind of code point visible. Otherwise a code point with the
--- wrong class goes through a sweep without a difference.

const test = require("@std/test")

const fuzzBidi = require("../lib/fuzz-bidi")
const fuzzCasemap = require("../lib/fuzz-casemap")
const fuzzLine = require("../lib/fuzz-line")
const fuzzNormalization = require("../lib/fuzz-normalization")
const fuzzSegmentation = require("../lib/fuzz-segmentation")
const inputs = require("../lib/fuzz-inputs")

type Target = { read source: () -> inputs.Source, read describe: (text: string) -> { string } }

--- Kinds that the rules treat alike in every context, by the kind that stands for them.
type Alike = { [string]: string }

--- The results with positions in code points instead of bytes, so that the length of the swept code point is not what
--- tells two kinds apart.
const function inCodepoints(text: string, results: { string }): string
	const positions: { [number]: number } = {}
	local count = 0
	for index, _ in utf8.codes(text) do
		count += 1
		positions[index] = count
	end
	positions[#text + 1] = count + 1
	return (
		string.gsub(table.concat(results, " "), "%d+", function(offset: string): string
			return tostring(positions[tonumber(offset) or 0])
		end)
	)
end

const function asTheyAre(_text: string, results: { string }): string
	return table.concat(results, " ")
end

--- What `pattern` finds in the texts of the results.
const function matching(pattern: string): (text: string, results: { string }) -> string
	return function(_text: string, results: { string }): string
		const found: { string } = {}
		for _, line in results do
			for match in string.gmatch(inputs.decodeLine(line), pattern) do
				table.insert(found, match)
			end
		end
		return table.concat(found)
	end
end

--- Whether each two kinds that `alike` does not join give results of their own.
const function firstConfusion(
	target: Target,
	alike: Alike,
	observe: (text: string, results: { string }) -> string,
	kindOf: ((source: inputs.Source, codepoint: number) -> string?)?
): string
	const source = target.source()
	const kindOfResult: { [string]: string } = {}
	const seen: { [string]: boolean } = {}
	local confusion = "none"
	inputs.eachCodepoint(function(codepoint)
		if source.accepts and not source.accepts(codepoint) then
			return
		end
		const own = if kindOf then kindOf(source, codepoint) else source.kindOf(codepoint)
		if own == nil or seen[own] then
			return
		end
		seen[own] = true
		const kind = alike[own] or own
		const text = source.sweep(codepoint)
		const result = observe(text, target.describe(if source.clip then source.clip(text) else text))
		const other = kindOfResult[result]
		if other ~= nil and other ~= kind then
			confusion = `{other} and {kind}`
		end
		kindOfResult[result] = kind
	end)
	return confusion
end

test.suite("FuzzSweeps", function(suite)
	suite:case("grapheme", function(assert)
		assert.eq(firstConfusion(fuzzSegmentation.grapheme, {}, inCodepoints), "none")
	end)

	suite:case("word", function(assert)
		-- WB4 ignores both.
		assert.eq(firstConfusion(fuzzSegmentation.word, { Format = "Extend" }, inCodepoints), "none")
	end)

	suite:case("sentence", function(assert)
		-- SB5 ignores both.
		assert.eq(firstConfusion(fuzzSegmentation.sentence, { Format = "Extend" }, inCodepoints), "none")
	end)

	suite:case("line", function(assert)
		const alike = {
			-- LB1 resolves these.
			AI = "AL",
			XX = "AL",
			["AI wide"] = "AL wide",
			["CJ wide"] = "NS wide",
			-- LB4 to LB6 name them together.
			NL = "BK",
			-- LB30b treats them alike, and no other rule has EB.
			EB = "ID unassigned pictographic",
			-- LB9 and LB10 replace the mark, whatever its width.
			["CM wide"] = "CM",
		}
		assert.eq(firstConfusion(fuzzLine, alike, inCodepoints), "none")
	end)

	suite:case("bidi", function(assert)
		assert.eq(firstConfusion(fuzzBidi, {}, asTheyAre), "none")
	end)

	-- The mappings show in the results by themselves. The contexts are for Cased and Case_Ignorable, which decide
	-- whether a sigma is final.
	suite:case("casemap", function(assert)
		const function properties(source: inputs.Source, codepoint: number): string?
			const kind = source.kindOf(codepoint)
			-- A sigma would be among the sigmas that the test looks at.
			if codepoint == 0x03A3 or codepoint == 0x03C2 or codepoint == 0x03C3 then
				return nil
			end
			return `{string.find(kind, "cased") ~= nil} {string.find(kind, "ignorable") ~= nil}`
		end
		-- Looked past, a Cased character is as if it were not there.
		const alike = { ["true true"] = "false true" }
		assert.eq(firstConfusion(fuzzCasemap.casemap, alike, matching("\xCF[\x82\x83]"), properties), "none")
	end)

	suite:case("normalization", function(assert)
		const function combiningClass(source: inputs.Source, codepoint: number): string?
			const class = string.match(source.kindOf(codepoint), "^%S+")
			return if class == "Not_Reordered" then "0" else class
		end
		const function order(text: string, results: { string }): string
			const last = utf8.char(utf8.codepoint(text))
			return (string.gsub(inputs.decodeLine(results[2]), last, "."))
		end
		assert.eq(firstConfusion(fuzzNormalization, {}, order, combiningClass), "none")
	end)
end)

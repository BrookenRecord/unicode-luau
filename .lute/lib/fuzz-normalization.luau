--- The normalization fuzzer, compared with ICU (`fuzz/icu`). The results are the text in NFC, NFD, NFKC and NFKD.

const inputs = require("./fuzz-inputs")
const normalization = require("@unicode-normalization")

--- Texts that the algorithm singles out, written out so that every run includes them.
const CORPUS = {
	"",
	"Cafe\u{301} na\u{EF}ve \u{212B}ngstr\u{F6}m",
	"a\u{301}\u{316}\u{300}\u{317}\u{327}\u{301}b",
	"\u{1100}\u{1161}\u{11A8}\u{AC00}\u{11A8}\u{AC01}\u{11A8}\u{1100}\u{AC00}",
	"\u{16D63}\u{16D68}\u{16D69}\u{16D68}\u{16D67}\u{16D67}",
	"\u{FB01}\u{2460}\u{FF21}\u{FDFA}\u{1E9B}\u{323}\u{3300}",
	"\u{0958}\u{0344}\u{0F73}\u{0F75}\u{0F81}\u{2126}",
}

--- Pairs that compose, marks of several classes, Hangul jamo and syllables, and code points that combine with the one
--- before them.
const EXTRAS = {
	0x0041,
	0x0061,
	0x0065,
	0x0073,
	0x00C5,
	0x00E9,
	0x0300,
	0x0301,
	0x0307,
	0x0316,
	0x0323,
	0x0327,
	0x0344,
	0x1E63,
	0x1100,
	0x1161,
	0x11A7,
	0x11A8,
	0xAC00,
	0xAC01,
	0x16D63,
	0x16D67,
	0x16D68,
	0x16D69,
	0x0F71,
	0x0F72,
	0x0F80,
}

type Pair = { first: number, second: number }

--- What the algorithm can tell apart: Canonical_Combining_Class, the quick check values, Hangul_Syllable_Type and
--- whether there is a canonical or a compatibility decomposition.
const function kinds(combiningClass: { [number]: string }): (codepoint: number) -> string
	const checks: { { [number]: string } } = {}
	for _, property in { "NFC_QC", "NFD_QC", "NFKC_QC", "NFKD_QC" } do
		table.insert(checks, inputs.readValues("DerivedNormalizationProps.txt", property))
	end
	const syllable = inputs.readValues("HangulSyllableType.txt")
	const unicodeData = inputs.readUnicodeData()
	return function(codepoint: number): string
		const parts = { combiningClass[codepoint] }
		for _, values in checks do
			table.insert(parts, values[codepoint])
		end
		table.insert(parts, syllable[codepoint])
		const fields = unicodeData[codepoint]
		const decomposition = if fields then fields[5] else ""
		table.insert(
			parts,
			if decomposition == ""
				then "none"
				elseif string.sub(decomposition, 1, 1) == "<" then "compatibility"
				else "canonical"
		)
		return table.concat(parts, " ")
	end
end

--- The two code points of every canonical decomposition that has two.
const function composing(): { Pair }
	const pairs: { Pair } = {}
	for _, fields in inputs.readUnicodeData() do
		const first, second = string.match(fields[5], "^(%x+) (%x+)$")
		if first and second then
			table.insert(pairs, { first = tonumber(first, 16) or 0, second = tonumber(second, 16) or 0 })
		end
	end
	table.sort(pairs, function(a: Pair, b: Pair): boolean
		return if a.first == b.first then a.second < b.second else a.first < b.first
	end)
	return pairs
end

const function source(): inputs.Source
	const combiningClass = inputs.readValues("extracted/DerivedCombiningClass.txt")
	const kindOf = kinds(combiningClass)
	const pool = inputs.representatives(kindOf, EXTRAS)
	const pairs = composing()

	-- Each pair by itself, and with marks in between that block it, that do not, and that it has to move past.
	const corpus = table.clone(CORPUS)
	for _, pair in pairs do
		const first, second = utf8.char(pair.first), utf8.char(pair.second)
		table.insert(
			corpus,
			`{first}{second} {first}\u{316}{second} {first}\u{301}{second} {first}{second}\u{316}\u{301}`
		)
	end

	-- One mark of each combining class but 0.
	const marks: { string } = {}
	const seen: { [string]: boolean } = { ["0"] = true, Not_Reordered = true }
	inputs.eachCodepoint(function(codepoint)
		const class = combiningClass[codepoint]
		if not seen[class] then
			seen[class] = true
			table.insert(marks, utf8.char(codepoint))
		end
	end)

	const function sweep(codepoint: number): string
		const character = utf8.char(codepoint)
		-- A starter stays between two marks that would otherwise change places, and any other code point moves.
		const parts = { character, ` a\u{345}{character}\u{334}` }
		if
			seen[combiningClass[codepoint]]
			and combiningClass[codepoint] ~= "0"
			and combiningClass[codepoint] ~= "Not_Reordered"
		then
			-- The marks that it goes before are those of a higher class.
			for _, mark in marks do
				table.insert(parts, ` a{mark}{character}`)
			end
		end
		return table.concat(parts)
	end

	-- In half of the random texts, one step in three adds a pair that composes, or one with a mark in between.
	const function randomText(random: inputs.Random): { number }?
		if random(2) == 1 then
			return nil
		end
		const codepoints: { number } = {}
		if random(50) == 1 then
			-- A run of marks that is long enough for the package to sort it another way.
			for position = 1, 30 + random(70) do
				codepoints[position] = utf8.codepoint(marks[random(#marks)])
			end
		end
		for _ = 1, random(12) do
			if random(3) == 1 then
				const pair = pairs[random(#pairs)]
				table.insert(codepoints, pair.first)
				if random(2) == 1 then
					table.insert(codepoints, pool[random(#pool)])
				end
				table.insert(codepoints, pair.second)
			else
				table.insert(codepoints, pool[random(#pool)])
			end
		end
		return codepoints
	end
	return { corpus = corpus, kindOf = kindOf, pool = pool, sweep = sweep, randomText = randomText }
end

const function describe(text: string): { string }
	return {
		inputs.encodeLine(normalization.nfc(text)),
		inputs.encodeLine(normalization.nfd(text)),
		inputs.encodeLine(normalization.nfkc(text)),
		inputs.encodeLine(normalization.nfkd(text)),
	}
end

return table.freeze({
	source = source,
	describe = describe,
})

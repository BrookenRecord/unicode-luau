--- The normalization fuzzer, compared with ICU (`fuzz/icu`). The results are the text in NFC, NFD, NFKC and NFKD.

const inputs = require("./fuzz-inputs")
const normalization = require("@unicode-normalization")
const normalizationData = require("@unicode-normalization/generated/normalization-data")
const rangeTable = require("@unicode-core").rangeTable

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

--- The code points that take part in a primary composite: each composite, and the two code points it composes from.
const function composing(): { number }
	const data = normalizationData.compositionData
	const result: { number } = {}
	for offset = 0, buffer.len(data) - 1, 3 do
		table.insert(result, buffer.readu16(data, offset) + bit32.lshift(buffer.readu8(data, offset + 2), 16))
	end
	return result
end

--- The pool has one code point for each distinct value of the normalization table, so that every combining class meets
--- every quick check value and kind of decomposition. In half of the random texts, one code point in three is one that
--- composes, so that composites meet the marks that block or extend them.
const function source(): inputs.Source
	const pool = inputs.representatives(function(codepoint)
		return rangeTable.lookupCategoryWithAscii(normalizationData.asciiData, normalizationData.rangeData, codepoint)
	end, EXTRAS)
	const composites = composing()
	const function randomText(random: inputs.Random): { number }?
		if random(2) == 1 then
			return nil
		end
		const codepoints: { number } = {}
		for _ = 1, random(16) do
			const from = if random(3) == 1 then composites else pool
			table.insert(codepoints, from[random(#from)])
		end
		return codepoints
	end
	return { corpus = CORPUS, pool = pool, randomText = randomText }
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

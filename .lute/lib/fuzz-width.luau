--- The width fuzzer, compared with Rust's unicode-width crate (`fuzz/width-rust`), whose rules the package follows.
---
--- The results are the text's width, its width in CJK mode, and the width of each code point as `width/cjk`, separated by
--- spaces, with `-` for a control character.

const inputs = require("./fuzz-inputs")
const width = require("@unicode-width")
const widthData = require("@unicode-width/generated/width-data")
const widthLookup = require("@unicode-width/width").lookup

--- Texts that the rules single out, written out so that every run includes them.
const CORPUS = {
	"",
	"a\r\nb\r\r\n\n\t\0\u{7F}\u{85}\u{A0}",
	"\u{1F469}\u{200D}\u{1F469}\u{200D}\u{1F467}\u{200D}\u{1F466} \u{1F44B}\u{1F3FD} \u{1F468}\u{1F3FB}\u{200D}\u{1F4BB}",
	"\u{1F1EF}\u{1F1F5}\u{1F1FA}\u{1F1F8}\u{1F1E6} \u{1F1E6}\u{200D}\u{1F1E7}\u{1F1E8}\u{200D}\u{1F1E9}",
	"1\u{FE0F}\u{20E3} #\u{FE0F}\u{20E3} \u{2764}\u{FE0F} \u{231A}\u{FE0E} \u{1F1E6}\u{FE0E} \u{1F202}\u{FE0E}",
	"\u{1F3F4}\u{E0067}\u{E0062}\u{E0073}\u{E0063}\u{E0074}\u{E007F} \u{1F3F4}\u{E0075}\u{E0073}\u{E0031}\u{E0032}\u{E0033}\u{E007F}\u{200D}\u{1F308}",
	"\u{0644}\u{0627} \u{0644}\u{064B}\u{0627} \u{05D0}\u{200D}\u{05DC} \u{1780}\u{17D2}\u{1780}",
	"\u{1A10}\u{200D}\u{1A17}\u{1A15} \u{2D31}\u{2D7F}\u{2D31} \u{2D31}\u{200D}\u{2D31} \u{A4FC}\u{A4F8}",
	"\u{10C03}\u{200D}\u{10C32} \u{16D63}\u{16D67}\u{16D67} \u{16D68}\u{16D68}",
	"<\u{0338} =\u{0301}\u{0338} \u{0627}\u{0338}\u{0644} \u{2018}\u{FE00} \u{2019}\u{FE01} \u{201C}\u{FE02}",
	"\u{1100}\u{1161}\u{11A8} \u{115F}\u{1160} \u{0915}\u{094D}\u{0937} \u{17A4} \u{17D8} \u{A1} \u{3000}",
}

--- Code points that the state machine names, and some of each width.
const EXTRAS = {
	0x000A,
	0x000D,
	0x0023,
	0x0031,
	0x003C,
	0x003D,
	0x0041,
	0x00A1,
	0x0301,
	0x0338,
	0x034F,
	0x05D0,
	0x05DC,
	0x0627,
	0x0644,
	0x064B,
	0x1780,
	0x17D2,
	0x1A10,
	0x1A15,
	0x1A17,
	0x200D,
	0x2018,
	0x201C,
	0x20E3,
	0x231A,
	0x2764,
	0x2D31,
	0x2D7F,
	0x4E00,
	0xA4F8,
	0xA4FC,
	0xFE00,
	0xFE01,
	0xFE02,
	0xFE0E,
	0xFE0F,
	0x10C03,
	0x10C32,
	0x16D63,
	0x16D67,
	0x16D68,
	0x16D69,
	0x1F1E6,
	0x1F1E7,
	0x1F3F4,
	0x1F3FB,
	0x1F468,
	0x1F600,
	0xE0030,
	0xE0061,
	0xE007F,
}

--- The pool has the first code point of each kind of the width table.
const function source(): inputs.Source
	const kinds = inputs.representatives(widthLookup, {})
	assert(#kinds == #widthData.widths, "every kind of the width table has a code point")
	return { corpus = CORPUS, pool = inputs.representatives(widthLookup, EXTRAS) }
end

const function codepointWidth(value: number?): string
	return if value == nil then "-" else tostring(value)
end

const function describe(text: string): { string }
	const parts: { string } = {}
	for _, codepoint in utf8.codes(text) do
		const narrow = codepointWidth(width.codepointWidth(codepoint))
		table.insert(parts, `{narrow}/{codepointWidth(width.codepointWidthCjk(codepoint))}`)
	end
	return { tostring(width.width(text)), tostring(width.widthCjk(text)), table.concat(parts, " ") }
end

return table.freeze({
	source = source,
	describe = describe,
})

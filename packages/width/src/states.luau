--- The states of the string width machine and the flags of the width table. `width.luau` reads them, and
--- `.lute/lib/generate-width.luau` writes the table with them, so that the two agree.
---
--- The machine reads a string from its end to its start. The state is what the code points to the right of the current
--- one have started: a ZWJ sequence, a flag, a ligature. The values and their bits are those of the `WidthInfo` type of
--- Rust's unicode-width crate, version 0.2.2, whose rules this package follows but for the differences in `README.md`. The bits mean, from the top:
---
--- - `0x8000`: VS16 follows (emoji presentation).
--- - `0x4000`: VS15 follows (text presentation).
--- - `0x2000`: the state is transparent to presentation selectors.
--- - `0x1000`: a following VS16 sets the top bit, as it does in ZWJ emoji sequences.
--- - `0x0800`: a ligature that ligature-transparent marks do not interrupt.
--- - `0x0400`: a ZWJ has been read inside such a ligature.
--- - `0x0200`: VS1, VS2 or VS3 follows. VS1 and VS3 in CJK mode, VS2 otherwise.

const states = table.freeze({
	DEFAULT = 0x0000,

	LINE_FEED = 0x0001,

	EMOJI_MODIFIER = 0x0002,
	--- An emoji modifier after VS16. The crate has no such state.
	VS16_EMOJI_MODIFIER = 0x8002,
	REGIONAL_INDICATOR = 0x0003,
	SEVERAL_REGIONAL_INDICATOR = 0x0004,
	EMOJI_PRESENTATION = 0x0005,
	ZWJ_EMOJI_PRESENTATION = 0x1006,
	VS16_ZWJ_EMOJI_PRESENTATION = 0x9006,
	KEYCAP_ZWJ_EMOJI_PRESENTATION = 0x1007,
	VS16_KEYCAP_ZWJ_EMOJI_PRESENTATION = 0x9007,
	REGIONAL_INDICATOR_ZWJ_PRESENTATION = 0x0009,
	EVEN_REGIONAL_INDICATOR_ZWJ_PRESENTATION = 0x000A,
	ODD_REGIONAL_INDICATOR_ZWJ_PRESENTATION = 0x000B,

	TAG_END_ZWJ_EMOJI_PRESENTATION = 0x0010,
	TAG_D1_END_ZWJ_EMOJI_PRESENTATION = 0x0011,
	TAG_D2_END_ZWJ_EMOJI_PRESENTATION = 0x0012,
	TAG_D3_END_ZWJ_EMOJI_PRESENTATION = 0x0013,
	TAG_A1_END_ZWJ_EMOJI_PRESENTATION = 0x0019,
	TAG_A2_END_ZWJ_EMOJI_PRESENTATION = 0x001A,
	TAG_A3_END_ZWJ_EMOJI_PRESENTATION = 0x001B,
	TAG_A4_END_ZWJ_EMOJI_PRESENTATION = 0x001C,
	TAG_A5_END_ZWJ_EMOJI_PRESENTATION = 0x001D,
	TAG_A6_END_ZWJ_EMOJI_PRESENTATION = 0x001E,

	KIRAT_RAI_VOWEL_SIGN_E = 0x0020,
	KIRAT_RAI_VOWEL_SIGN_AI = 0x0021,

	VARIATION_SELECTOR_1_2_OR_3 = 0x0200,
	VARIATION_SELECTOR_15 = 0x4000,
	VARIATION_SELECTOR_16 = 0x8000,

	JOINING_GROUP_ALEF = 0x30FF,
	COMBINING_LONG_SOLIDUS_OVERLAY = 0x3CFF,
	SOLIDUS_OVERLAY_ALEF = 0x38FF,

	HEBREW_LETTER_LAMED = 0x3800,
	ZWJ_HEBREW_LETTER_LAMED = 0x3C00,
	BUGINESE_LETTER_YA = 0x3801,
	ZWJ_BUGINESE_LETTER_YA = 0x3C01,
	BUGINESE_VOWEL_SIGN_I_ZWJ_LETTER_YA = 0x3C02,
	TIFINAGH_CONSONANT = 0x3803,
	ZWJ_TIFINAGH_CONSONANT = 0x3C03,
	TIFINAGH_JOINER_CONSONANT = 0x3C04,
	LISU_TONE_LETTER_MYA_NA_JEU = 0x3C05,
	OLD_TURKIC_LETTER_ORKHON_I = 0x3806,
	ZWJ_OLD_TURKIC_LETTER_ORKHON_I = 0x3C06,
	KHMER_COENG_ELIGIBLE_LETTER = 0x3C07,
})

--- The sets of code points that the machine tests in particular states. Each kind of code point in the width table
--- carries a set of these bits.
const flags = table.freeze({
	--- Followed by U+FE0F, forms an emoji presentation sequence (emoji-variation-sequences.txt).
	EMOJI_PRESENTATION_SEQUENCE = 0x01,
	--- Emoji_Presentation, and followed by U+FE0E forms a text presentation sequence; not in U+1F200..U+1F2FF, which
	--- stays wide.
	TEXT_PRESENTATION_SEQUENCE = 0x02,
	--- Emoji_Modifier_Base.
	EMOJI_MODIFIER_BASE = 0x04,
	--- Joining_Group=Lam, for the Lam-Alef ligature.
	JOINING_GROUP_LAM = 0x08,
	--- Zero width outside CJK mode, and Joining_Type=Transparent: does not interrupt Lam-Alef.
	TRANSPARENT_ZERO_WIDTH = 0x10,
	--- A Default_Ignorable_Code_Point that is a combining mark, or ZWJ: does not interrupt other ligatures.
	LIGATURE_TRANSPARENT = 0x20,
	--- Ligature-transparent, or Canonical_Combining_Class above 1, or decomposes to such code points: does not
	--- interrupt U+0338 on `<`, `=` or `>` in CJK mode.
	SOLIDUS_TRANSPARENT = 0x40,
	--- Emoji, but not a modifier or a regional indicator: an element of a ZWJ sequence, which U+FE0E after it breaks. The
	--- crate has no such set.
	ZWJ_ELEMENT = 0x80,
})

return table.freeze({
	states = states,
	flags = flags,
})

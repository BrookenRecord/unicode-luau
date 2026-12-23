<div align="center">

# 🌐 `unicode-width`

**Monospace display width in pure Luau**

</div>

How many columns text takes in a monospace grid, such as a terminal, a code editor or a table of aligned text. `#text`
counts bytes and `utf8.len` counts code points, but `日本` takes four columns, `é` written as `e` and a combining accent
takes one, and `👩‍💻` takes two. Part of [unicode-luau](../../README.md).

- Follows the rules of Rust's [unicode-width](https://github.com/unicode-rs/unicode-width) crate, version 0.2.2, except
  where Unicode says otherwise ([the differences](#differences-from-the-crate)). It is fuzzed against the crate for every
  code point and for sequences of them.
- Built on East_Asian_Width ([UAX #11](https://www.unicode.org/reports/tr11/tr11-44.html)), emoji presentation
  ([UTS #51](https://www.unicode.org/reports/tr51/tr51-29.html)), zero-width characters and grapheme clusters.
- Runs anywhere: on Roblox, in Lute, and in other runtimes with a recent Luau.
- No third-party dependencies: it needs only [unicode-core](../core/README.md) and, for widths by cluster,
  [unicode-segmentation](../segmentation/README.md) from this repository.
- Small and fast: the Unicode data is one compressed table, the hot paths are compiled to native code where the
  runtime supports it, and `width` allocates nothing.

It measures text. Drawing it, and choosing a font that agrees, are up to you.

## Quick start

```luau
local width = require("@unicode-width")

width.width("hello")                  -- 5
width.width("日本語")                 -- 6
width.width("e\u{301}")               -- 1: the accent takes no column
width.width("👩‍💻 🇯🇵")                -- 5: one emoji, a space and one flag
width.widthCjk("±1")                  -- 3: ambiguous characters are wide in CJK text

width.clusters("a日e\u{301}")
-- {
--   { segment = "a", index = 1, width = 1 },
--   { segment = "日", index = 2, width = 2 },
--   { segment = "é", index = 5, width = 1 },
-- }
```

To pad a column, add `targetWidth - width.width(text)` spaces. To find the column of a cursor, add up the widths of the
clusters before it.

## Installation

### Wally

```toml
[dependencies]
UnicodeWidth = "brookenrecord/unicode-width@1.1.0"
```

Wally installs unicode-core and unicode-segmentation with it.

### Lute

Add the package to your `pkg.luau` from GitHub, then run `lute pkg install`:

```luau
dependencies = {
	["unicode-width"] = {
		sourceKind = "github",
		source = "https://github.com/BrookenRecord/unicode-luau",
		rev = "v1.1.0",
		target = "packages/width",
	},
},
```

Run your code with `lute pkg run` so that `require("@unicode-width")` resolves.

## API

Text is a UTF-8 string. Invalid UTF-8 raises an error. Each function has a CJK variant, in which characters of
East_Asian_Width Ambiguous, such as `±`, `①` and `¡`, take two columns as they do in CJK fonts and terminals set up for
them. Ambiguous letters, such as Greek and Cyrillic, take one column in both.

### Strings

- `width.width(text: string): number` and `width.widthCjk(text: string): number`: the width of the text, by the rules
  of the unicode-width crate, but for [the differences](#differences-from-the-crate). An emoji ZWJ sequence, an emoji with a skin tone modifier, a flag, a keycap or a tag
  sequence counts as one emoji, two columns wide. A text-style emoji followed by VS16 is wide, and an emoji-style one
  followed by VS15 is narrow outside CJK mode. Arabic Lam-Alef and a few other ligatures count as one character. Control characters
  count one column each, and CR LF counts one.

### Grapheme clusters

- `width.clusterWidth(text: string): number` and `width.clusterWidthCjk(text: string): number`: the width as terminals
  that lay text out by grapheme cluster count it. Each cluster, as
  [unicode-segmentation](../segmentation/README.md) finds them, takes the width that `width` gives it alone, but at
  most two columns. This differs from `width` where a rule joins code points across clusters, such as Hebrew
  Alef-ZWJ-Lamed, and for the rare cluster wider than two columns, such as two Hangul leading consonants.
- `width.clusters(text: string): { ClusterSegment }` and `width.clustersCjk(text: string): { ClusterSegment }`: the
  clusters, each with its text, its 1-based byte offset and its width as `clusterWidth` counts it.

unicode-segmentation loads on the first call to one of these, so code that uses only `width` does not load its data.

### Code points

- `width.codepointWidth(codepoint: number): number?` and `width.codepointWidthCjk(codepoint: number): number?`: the
  width of one code point on its own: 0, 1, 2, or 3 for U+17D8 KHMER SIGN BEYYAL. nil for the C0 and C1 controls and
  DEL (U+0000 to U+001F and U+007F to U+009F).

### Types

```luau
export type ClusterSegment = {
	segment: string,
	index: number,
	width: number,
}
```

## Behaviour

Unicode does not define the width of text in a monospace grid. East_Asian_Width describes characters in East Asian
typesetting, and UAX #11 leaves terminals to adapt it. These rules are such an adaptation, and terminals and fonts
differ from it and from each other.

- These take no column: nonspacing and enclosing marks, default-ignorable code points, Hangul vowel and trailing jamo,
  and prepended letters. U+115F HANGUL CHOSEONG FILLER is ignorable but takes two, because the vowels after it take none.
- Most spacing marks (General_Category Mc) take one column. Those in Grapheme_Extend take none.
- Format characters that show take one column: U+0600 to U+0604, U+06DD, U+110BD, U+110CD, U+FFF9 to U+FFFB and U+13430
  to U+1343F.
- Wide and fullwidth characters and characters with emoji presentation take two columns.
- In CJK mode, these take two columns too: characters of East_Asian_Width Ambiguous other than letters and modifier
  symbols such as `´`, characters of Line_Break AI, and characters that decompose to an ambiguous one and U+0338.
- VS15 makes an emoji narrow only outside CJK mode. In CJK mode it stays two columns wide.
- VS1 and VS3 make the quotation marks `‘’“”` narrow in CJK mode, and VS2 makes them wide outside it.
- Every fully-qualified emoji of `emoji-test.txt` takes two columns. One without a VS16 that it should have can take
  more: `U+2764 U+200D U+1F525` takes three, because U+2764 alone has text presentation.
- A string's width is not always the sum of its code points' widths: the rules read the string from its end and let a
  sequence change the width of the code points in it.
- No dictionary or locale data: the width of text does not depend on its language.

### Differences from the crate

| Text | Crate | Package | Why |
| --- | --- | --- | --- |
| One VS16 between an emoji and a skin tone, `U+261D U+FE0F U+1F3FB` | 4 | 2 | The selector "should be ignored" there ([UTS #51, section 2.4](https://www.unicode.org/reports/tr51/tr51-29.html#Diversity)) |
| VS15 directly after an emoji in a ZWJ sequence, `U+1F469 U+200D U+1F4BB U+FE0E` in CJK mode | 2 | 4 | It breaks the sequence into separate images (UTS #51, section 2.7.1) |
| Halfwidth voicing marks U+FF9E and U+FF9F, `ｶﾞ` | 1 | 2 | They are halfwidth characters with a column of their own |
| `=`, a number such as U+1011B, then U+0338, in CJK mode | 3 | 2 | The crate reads the numeric value of seven numbers as a decomposition, and so lets U+0338 reach `=` |

## Unicode® version

Unicode® 17.0.0.

## Runtime compatibility

The package needs a Luau that knows the `const` keyword, which came in release 0.711. It also needs `buffer`, `utf8`, `bit32` and the standard `string`, `math` and `table` libraries.

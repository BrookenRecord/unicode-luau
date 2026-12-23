<div align="center">

# 🌐 `unicode-width`

**Monospace display width in pure Luau**

</div>

How many columns text takes in a monospace grid, such as a terminal, a code editor or a table of aligned text. `#text`
counts bytes and `utf8.len` counts code points, but `日本` takes four columns, `é` written as `e` and a combining accent
takes one, and `👩‍💻` takes two. Part of [unicode-luau](../../README.md).

- Matches Rust's [unicode-width](https://github.com/unicode-rs/unicode-width) crate, version 0.2.2: its own test cases
  pass, and it is fuzzed against the crate for every code point and for sequences of them.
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
  of the unicode-width crate. An emoji ZWJ sequence, an emoji with a skin tone modifier, a flag, a keycap or a tag
  sequence counts as one emoji, two columns wide. A text-style emoji followed by VS16 is wide, and an emoji-style one
  followed by VS15 is narrow. Arabic Lam-Alef and a few other ligatures count as one character. Control characters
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

- Combining marks, format characters and other default-ignorable code points, Hangul vowel and trailing jamo, and
  prepended marks take no column. Wide and fullwidth characters and characters with emoji presentation take two.
- A string's width is not always the sum of its code points' widths: the crate's rules read the string from its end and
  let a sequence change the width of the code points in it. Each rule is ported as the crate states it, including the
  CJK-only rules for U+0338 COMBINING LONG SOLIDUS OVERLAY and for variation selectors on quotation marks.
- Terminals differ, and fonts more so. These rules match what most terminal programs and libraries count, but not
  every terminal draws every sequence as one character.
- No dictionary or locale data: the width of text does not depend on its language.

## Unicode® version

Unicode® 17.0.0.

## Runtime compatibility

The package needs a Luau that knows the `const` keyword, which came in release 0.711. It also needs `buffer`, `utf8`, `bit32` and the standard `string`, `math` and `table` libraries.

<div align="center">

# 🌐 `unicode-bidi`

**The Unicode Bidirectional Algorithm in pure Luau**

</div>

Bidirectional text for Luau: the embedding levels of mixed left-to-right and right-to-left text, and the visual order
of each line, as [UAX #9](https://www.unicode.org/reports/tr9/tr9-51.html) defines them. Part of [unicode-luau](../../README.md).

- Spec compliant: checked against every case of both official Unicode test files, and fuzzed against
  [Unicode's own implementation](https://www.unicode.org/Public/PROGRAMS/BidiReferenceC/).
- Runs anywhere: on Roblox, in Lute, and in other runtimes with a recent Luau.
- No third-party dependencies: it needs only [unicode-core](../core/README.md) from this repository.
- Small and fast: the Unicode data is one compressed table, the hot paths are compiled to native code where the
  runtime supports it, and a left-to-right paragraph with no right-to-left, Arabic-digit or formatting characters
  skips the resolution rules.

It finds levels and order. Shaping, choosing glyphs, measuring text and drawing it are up to you.

## Quick start

```luau
local bidi = require("@unicode-bidi")

-- "abc " then Hebrew alef, bet, gimel.
local text = "abc \u{5D0}\u{5D1}\u{5D2}"
local info = bidi.analyze(text)

info.paragraphs
-- { { index = 1, finish = 10, level = 0 } }

bidi.visualRuns(info, 1, #text)
-- {
--   { index = 1, finish = 4, level = 0 },   -- "abc ", left to right
--   { index = 5, finish = 10, level = 1 },  -- "אבג", right to left
-- }

bidi.visualOrder(info, 1, #text)
-- { 1, 2, 3, 4, 9, 7, 5 }, the byte offset of each character from left to right
```

To lay out a paragraph, analyze the text once, break it into lines (for example with
[unicode-linebreak](../linebreak/README.md)), and ask for each line's runs. Draw the runs from left to right, and the
characters of each run with an odd level from right to left. To rewrap, call `visualRuns` on the new lines; the
text needs no new analysis.

## Installation

### Wally

```toml
[dependencies]
UnicodeBidi = "brookenrecord/unicode-bidi@1.1.0"
```

Wally installs unicode-core with it.

### Lute

Add the package to your `pkg.luau` from GitHub, then run `lute pkg install`:

```luau
dependencies = {
	["unicode-bidi"] = {
		sourceKind = "github",
		source = "https://github.com/BrookenRecord/unicode-luau",
		rev = "v1.1.0",
		target = "packages/bidi",
	},
},
```

Run your code with `lute pkg run` so that `require("@unicode-bidi")` resolves.

## API

All indices are 1-based byte offsets in the original string, and ranges include both ends. Invalid UTF-8 raises an
error. Levels are numbers from 0 to 126; even levels are left to right, odd levels right to left.

### Types

- `Direction`: `"ltr" | "rtl" | "auto"`.
- `BidiInfo`: `{ read text: string, read paragraphs: { Paragraph } }`, the result of `analyze`.
- `Paragraph`: `{ index: number, finish: number, level: number }`. A paragraph ends after its paragraph separator, if
  it has one; CR LF is one separator.
- `VisualRun`: `{ index: number, finish: number, level: number }`.

### Analysis

- `bidi.analyze(text: string, direction: Direction?): BidiInfo`: resolves the levels of every paragraph, by every
  rule that does not depend on lines. With `"auto"`, the default, each paragraph takes its direction from its first
  strong character, and is left to right if it has none.
- `bidi.levelAt(info: BidiInfo, index: number): number`: the level of the character that holds byte `index`, before
  the rule (L1) that resets whitespace at the end of a line.

### Lines

A line is a range of bytes inside one paragraph. `to = from - 1` is an empty line; a line in more than one paragraph
raises an error.

- `bidi.visualRuns(info: BidiInfo, from: number, to: number): { VisualRun }`: the line as runs of one level, from
  left to right.
- `bidi.visualOrder(info: BidiInfo, from: number, to: number): { number }`: the byte offset of each character of the
  line, from left to right. Explicit formatting characters and the other characters that rule X9 removes, such as
  U+200D ZERO WIDTH JOINER, are left out; `visualRuns` keeps them.

### Lookups

- `bidi.baseDirection(text: string): ("ltr" | "rtl")?`: the direction of the first paragraph from its first strong
  character, or nil when it has none. It stops reading at that character.
- `bidi.mirror(codepoint: number): number?`: the Bidi_Mirroring_Glyph of a code point, such as `)` for `(`. Show it
  in place of the code point when the character is at an odd level (rule L4).
- `bidi.bidiClass(codepoint: number): number`: the Bidi_Class of a code point. Compare it against `bidi.BidiClass`,
  such as `bidi.BidiClass.AL`.

## Behaviour

The package implements UAX #9 through rule L2, and rule L4 through `mirror`:

- Characters that rule X9 removes take the level of the character before them, so that they never split a run.
- Rule L3, which moves combining marks after their base in right-to-left text, is optional in the standard and not
  implemented: it belongs to the renderer.
- No higher-level protocols: a paragraph's direction comes from `direction`, or from its own first strong character,
  never from the paragraph before it.

## Unicode® version

Unicode® 17.0.0, and Unicode® Standard Annex #9, [revision 51](https://www.unicode.org/reports/tr9/tr9-51.html).

## Runtime compatibility

The package needs a Luau that knows the `const` keyword, which came in release 0.711. It also needs `buffer`, `utf8`, `bit32` and the standard `string` and `table` libraries.

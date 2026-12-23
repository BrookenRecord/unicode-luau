<div align="center">

# 🌐 `unicode-linebreak`

**Line break opportunities in pure Luau**

</div>

Unicode line breaking for Luau: where text may wrap, and where it must, as [UAX #14](https://www.unicode.org/reports/tr14/tr14-55.html)
defines them. Part of [unicode-luau](../../README.md).

- Spec compliant: checked against every case of the official Unicode test file, and fuzzed against
  [ICU](https://icu.unicode.org)'s line break rules.
- Runs anywhere: on Roblox, in Lute, and in other runtimes with a recent Luau.
- No third-party dependencies: it needs only [unicode-core](../core/README.md) from this repository.
- Small and fast: the Unicode data is one compressed table, the hot paths are compiled to native code where the
  runtime supports it, and a call allocates nothing but its result.

It finds break opportunities. Choosing which ones to use, measuring text and drawing it are up to you.

## Quick start

```luau
local linebreak = require("@unicode-linebreak")

linebreak.split("The quick (“brown”) fox can’t jump 32.3 feet, right?")
-- { "The ", "quick ", "(“brown”) ", "fox ", "can’t ", "jump ", "32.3 ", "feet, ", "right?" }

linebreak.breaks("Hi there.\nBye")
-- {
--   { index = 4, isMandatory = false },
--   { index = 11, isMandatory = true },
--   { index = 14, isMandatory = true },
-- }

linebreak.split("日本語。")
-- { "日", "本", "語。" }
```

To wrap text, add segments to a line until the next one does not fit, then start a new line. Always start a new line
after a segment whose `isMandatory` is true.

## Installation

### Wally

```toml
[dependencies]
UnicodeLinebreak = "brookenrecord/unicode-linebreak@1.1.0"
```

Wally installs unicode-core with it.

### Lute

Add the package to your `pkg.luau` from GitHub, then run `lute pkg install`:

```luau
dependencies = {
	["unicode-linebreak"] = {
		sourceKind = "github",
		source = "https://github.com/BrookenRecord/unicode-luau",
		rev = "v1.1.0",
		target = "packages/linebreak",
	},
},
```

Run your code with `lute pkg run` so that `require("@unicode-linebreak")` resolves.

## API

All indices are 1-based byte offsets in the original string. Invalid UTF-8 raises an error.

### Types

- `LineBreak`: `{ index: number, isMandatory: boolean }`. The next line may start at `index`.
- `LineSegment`: `{ segment: string, index: number, isMandatory: boolean }`. `isMandatory` tells whether the break
  after the segment is mandatory.

A break is mandatory after a hard line break (CR, LF, CR LF, NEL, U+2028 and the other BK characters) and at the end
of the text. The empty string has no breaks; any other text ends with a break at `#input + 1`.

### Line breaking

- `linebreak.breaks(input: string): { LineBreak }`
- `linebreak.segments(input: string): { LineSegment }`
- `linebreak.split(input: string): { string }`

### Class lookup

- `linebreak.lineBreakClass(codepoint: number): number`: the Line_Break value from `LineBreak.txt`, before the
  algorithm resolves AI, CJ, SA, SG and XX. Compare it against `linebreak.LineBreakClass`, such as
  `linebreak.LineBreakClass.AL`.

## Behaviour

The package implements the default algorithm of UAX #14, with no tailoring:

- LB1 resolves AI, SG and XX to AL, and CJ to NS. Text in Chinese and Japanese therefore uses the strict rules for
  small kana and the iteration marks.
- Ambiguous-width characters (AI) are treated as alphabetic.

### Thai, Lao, Khmer, Myanmar and other SA scripts

These scripts write words without spaces, and finding the words needs a dictionary. This package has none. LB1
resolves their characters (Line_Break SA) to CM or AL, so a run of SA text has no break opportunities inside it, only
at spaces and the other places the rules allow. Text with U+200B ZERO WIDTH SPACE between its words breaks there:

```luau
linebreak.split("สวัสดีครับ")
-- { "สวัสดีครับ" }

linebreak.split("สวัสดี\u{200B}ครับ")
-- { "สวัสดี\u{200B}", "ครับ" }
```

To wrap such text at word boundaries, insert U+200B with a dictionary-based word breaker first.

## Unicode® version

Unicode® 17.0.0, and Unicode® Standard Annex #14, [revision 55](https://www.unicode.org/reports/tr14/tr14-55.html).

## Runtime compatibility

The package needs a Luau that knows the `const` keyword, which came in release 0.711. It also needs `buffer`, `utf8`, `bit32` and the standard `string` and `table` libraries.

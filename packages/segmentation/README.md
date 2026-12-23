<div align="center">

# 🌐 `unicode-segmentation`

**Grapheme cluster, word and sentence boundaries in pure Luau**

</div>

Unicode text segmentation for Luau: grapheme clusters, words and sentences, as
[UAX #29](https://www.unicode.org/reports/tr29/tr29-47.html) defines them. Part of [unicode-luau](../../README.md).

- Spec compliant: checked against the official Unicode test files, and fuzzed against
  [ICU](https://icu.unicode.org).
- Runs anywhere: on Roblox, in Lute, and in other runtimes with a recent Luau.
- No third-party dependencies: it needs only [unicode-core](../core/README.md) from this repository.
- Small and fast: the Unicode data is compressed, and the hot paths are compiled to native code where the runtime
  supports it.

## Quick start

```luau
local segmenter = require("@unicode-segmentation")

-- Grapheme clusters
segmenter.splitGraphemes("a\u{310}e\u{301}o\u{308}\u{332}\r\n")
-- { "a̐", "é", "ö̲", "\r\n" }

-- Word segments (with isWordLike flag)
segmenter.words("Hello, world!")
-- {
--   { segment = "Hello", index = 1, isWordLike = true },
--   { segment = ",", index = 6, isWordLike = false },
--   { segment = " ", index = 7, isWordLike = false },
--   { segment = "world", index = 8, isWordLike = true },
--   { segment = "!", index = 13, isWordLike = false },
-- }

-- Sentence boundaries
segmenter.splitSentences("Hello!  Next")
-- { "Hello!  ", "Next" }

-- Category lookups
segmenter.wordCategory(string.byte("A"))
-- => segmenter.WordCategory.ALetter
```

## Installation

### Wally

```toml
[dependencies]
UnicodeSegmentation = "brookenrecord/unicode-segmentation@1.1.0"
```

Wally installs unicode-core with it.

### Lute

Add the package to your `pkg.luau` from GitHub, then run `lute pkg install`:

```luau
dependencies = {
	["unicode-segmentation"] = {
		sourceKind = "github",
		source = "https://github.com/BrookenRecord/unicode-luau",
		rev = "v1.1.0",
		target = "packages/segmentation",
	},
},
```

Run your code with `lute pkg run` so that `require("@unicode-segmentation")` resolves.

## API

All segment indices are 1-based byte offsets in the original string. Invalid UTF-8 raises an error.

### Segment Types

- `Segment`: `{ segment: string, index: number }`
- `WordSegment`: `{ segment: string, index: number, isWordLike: boolean }`. `isWordLike` tells
  words from the spaces and punctuation between them. It is true when the segment has an Alphabetic code point or a
  number (General_Category Nd, Nl or No). It is not part of UAX #29, and ICU's word status differs for some segments.

### Grapheme Segmentation

- `segmenter.graphemes(input: string): { Segment }`
- `segmenter.splitGraphemes(input: string): { string }`
- `segmenter.countGraphemes(input: string): number`

### Word Segmentation

- `segmenter.words(input: string): { WordSegment }`
- `segmenter.splitWords(input: string): { string }`
- `segmenter.countWords(input: string): number`

### Sentence Segmentation

- `segmenter.sentences(input: string): { Segment }`
- `segmenter.splitSentences(input: string): { string }`
- `segmenter.countSentences(input: string): number`

### Category Lookups

Each category lookup returns a number. Compare it against the matching enum table:

- `segmenter.graphemeCategory(codepoint: number): number`
- `segmenter.wordCategory(codepoint: number): number`
- `segmenter.sentenceCategory(codepoint: number): number`
- `segmenter.GraphemeCategory`
- `segmenter.WordCategory`
- `segmenter.SentenceCategory`

## Unicode® version

Unicode® 17.0.0, and Unicode® Standard Annex #29, [revision 47](https://www.unicode.org/reports/tr29/tr29-47.html).

## Runtime compatibility

The package needs a Luau that knows the `const` keyword, which came in release 0.711. It also needs `buffer`, `utf8`, `bit32` and the standard `string` and `table` libraries.

## Acknowledgments

The implementation is based heavily on the Rust Unicode team's
[unicode-segmentation](https://github.com/unicode-rs/unicode-segmentation) crate.

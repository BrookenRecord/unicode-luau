<div align="center">

# `✂️ Unicode Segmentation`

**A lightweight implementation of the [Unicode Text Segmentation (UAX #29)](https://www.unicode.org/reports/tr29/)**

[![Static Code Analysis](https://github.com/grilme99/unicode-segmentation/actions/workflows/ci.yml/badge.svg)](https://github.com/grilme99/unicode-segmentation/actions/workflows/ci.yml) [![Tests](https://github.com/grilme99/unicode-segmentation/actions/workflows/tests.yml/badge.svg)](https://github.com/grilme99/unicode-segmentation/actions/workflows/tests.yml)

</div>

- **Spec compliant**: Up-to-date Unicode data, verified by the official Unicode test suites, fuzzed against Rust's own unicode segmentation, and maintains 100% test coverage.

- **Excellent compatibility**: It works well in all Luau environments, on or off Roblox.

- **Zero-dependencies**: It doesn't bloat your packages and is very easy to review.

- **Small bundle size**: It compresses the Unicode data and maintains a very small memory footprint.

- **Extremely efficient**: It's carefully optimized for runtime performance.

- **Modern Luau**: It's fully type-checked, runs on the new solver, and takes advantage of modern Luau features.

## Quick Start

```luau
local segmenter = require("@pkg/segmenter")

-- Grapheme clusters
segmenter.splitGraphemes("a̐éö̲\r\n")
-- { "a̐", "é", "ö̲", "\r\n" }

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

## API

All segment indices are **1-based byte offsets** in the original string.

### Segment Types

- `Segment`: `{ segment: string, index: number }`
- `WordSegment`: `{ segment: string, index: number, isWordLike: boolean }`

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

Each category lookup returns a numeric enum value; use the matching enum table
to interpret it:

- `segmenter.graphemeCategory(codepoint: number): number`
- `segmenter.wordCategory(codepoint: number): number`
- `segmenter.sentenceCategory(codepoint: number): number`
- `segmenter.GraphemeCategory`
- `segmenter.WordCategory`
- `segmenter.SentenceCategory`

## Testing

Run the full test suite:

```shell
lute test tests
```

## Unicode® Version

Unicode® 17.0.0

Unicode® Standard Annex \#29 - [Revision 47](https://www.unicode.org/reports/tr29/tr29-47.html) (2025-08-17)

## Regenerating Unicode Data

```shell
lute run fetch-data
lute run generate
stylua .
```

## Runtime Compatibility

This library runs in any Luau runtime that supports `buffer`, `utf8`, `bit32`,
and the standard `string`/`table` APIs. It is designed to run both in Lute and
on Roblox.

## Optional Exhaustive Word Fuzzing

The exhaustive word fuzz harness compares this implementation against Rust's
`unicode-segmentation` output. It is opt-in and does not run as part of
`lute test`.

Prerequisites:

- Rust toolchain with `cargo` available.

Run the full comparison (category sequences + single-codepoint sweep):

```shell
lute run fuzz exhaustive 5
```

To run only the sweep:

```shell
lute run fuzz sweep
```

The runner logs each step and stores intermediate files (cases, Rust output,
Luau output, and diff) in a temporary directory.

## Acknowledgments

- **The Rust Unicode team ([@unicode-rs](https://github.com/unicode-rs))**:\
   The implementation is based heavily on Rust's [unicode-segmentation](https://github.com/unicode-rs/unicode-segmentation) library.

<div align="center">

# 🌐 `unicode-casemap`

**Unicode case mapping and case folding in pure Luau**

</div>

Lowercase, uppercase and title case for all of Unicode, and case folding for comparing text without regard to case, as
The Unicode Standard defines them in section 3.13. Luau's `string.lower` and `string.upper` handle only ASCII. Part of
[unicode-luau](../../README.md).

- Spec compliant: checked for every code point against `UnicodeData.txt`, `SpecialCasing.txt` and `CaseFolding.txt`,
  and fuzzed against [ICU](https://icu.unicode.org).
- Full mappings: one code point can become several, as `ß` becomes `SS`, and `Σ` lowercases to `ς` at the end of a
  word.
- Runs anywhere: on Roblox, in Lute, and in other runtimes with a recent Luau.
- No third-party dependencies: it needs only [unicode-core](../core/README.md) and, to find words for title case,
  [unicode-segmentation](../segmentation/README.md) from this repository.
- Small and fast: the Unicode data is one compressed table and a few packed buffers, the hot paths are compiled to
  native code where the runtime supports it, and text that does not change is returned as it is.

## Quick start

```luau
local casemap = require("@unicode-casemap")

casemap.upper("straße")              -- "STRASSE"
casemap.lower("ΟΔΥΣΣΕΥΣ")            -- "οδυσσευς": the last sigma is final
casemap.title("ǆemal o'neill")       -- "ǅemal O'neill"
casemap.fold("Straße")               -- "strasse"
casemap.equalsFolded("STRASSE", "straße")  -- true
```

## Installation

### Wally

```toml
[dependencies]
UnicodeCasemap = "brookenrecord/unicode-casemap@1.1.0"
```

Wally installs unicode-core and unicode-segmentation with it.

### Lute

Add the package to your `pkg.luau` from GitHub, then run `lute pkg install`:

```luau
dependencies = {
	["unicode-casemap"] = {
		sourceKind = "github",
		source = "https://github.com/BrookenRecord/unicode-luau",
		rev = "v1.1.0",
		target = "packages/casemap",
	},
},
```

Run your code with `lute pkg run` so that `require("@unicode-casemap")` resolves.

## API

Text is a UTF-8 string. Invalid UTF-8 raises an error. Each function that takes text
returns the text itself when nothing changes. Otherwise the part before the first code point that changes is copied as
it is, and only the rest is mapped.

### Mapping text

- `casemap.lower(text: string): string`: toLowercase. Each code point takes its full Lowercase_Mapping, and U+03A3
  GREEK CAPITAL LETTER SIGMA becomes `ς` where it ends a word (the Final_Sigma context).
- `casemap.upper(text: string): string`: toUppercase, with the full Uppercase_Mapping.
- `casemap.title(text: string): string`: toTitlecase. In each word, as
  [unicode-segmentation](../segmentation/README.md) finds words, the first cased code point takes its full
  Titlecase_Mapping and the rest of the word its full Lowercase_Mapping. Code points before the first cased one, such
  as a leading quote or digits, stay as they are.

### Caseless matching

- `casemap.fold(text: string): string`: toCasefold, with the full case foldings (statuses C and F of
  `CaseFolding.txt`). Use it to compare or search, not to show.
- `casemap.equalsFolded(a: string, b: string): boolean`: whether the full case foldings of two texts are equal
  (default caseless matching). It does not normalize, so `é` as one code point does not
  match `e` and an accent. The package does not provide canonical caseless matching, which needs
  [unicode-normalization](../normalization/README.md) before and after folding.

### Lookups

- `casemap.simpleLower(codepoint: number): number`, `simpleUpper`, `simpleTitle`: the simple, one-to-one mappings of
  `UnicodeData.txt`. A code point with no mapping maps to itself.
- `casemap.simpleFold(codepoint: number): number`: the simple case folding (statuses C and S).
- `casemap.isCased(codepoint: number): boolean` and `casemap.isCaseIgnorable(codepoint: number): boolean`: the Cased
  and Case_Ignorable properties.

## Behaviour

- No language-specific tailoring: the Turkic and Lithuanian rules of `SpecialCasing.txt` and the T entries of
  `CaseFolding.txt` are left out, so `I` lowercases to `i` and `i` uppercases to `I` in every language.
- The Final_Sigma context is looked for in the whole text, as the standard defines it, also in title case.

## Unicode® version

Unicode® 17.0.0.

## Runtime compatibility

The package needs a Luau that knows the `const` keyword, which came in release 0.711. It also needs `buffer`, `utf8`, `bit32` and the standard `string` and `table` libraries.

<div align="center">

# 🌐 `unicode-normalization`

**Unicode Normalization Forms in pure Luau**

</div>

NFC, NFD, NFKC and NFKD for Luau, as [UAX #15](https://www.unicode.org/reports/tr15/) defines them. Normalize text
before you compare it, store it or use it as a key, so that strings that look the same are the same. Part of
[unicode-luau](../../README.md).

- Spec compliant: checked against every case of the official Unicode test file, and fuzzed against
  [ICU4X](https://github.com/unicode-org/icu4x).
- Runs anywhere: on Roblox, in Lute, and in any other Luau runtime.
- No third-party dependencies: it needs only [unicode-core](../core/README.md) from this repository.
- Small and fast: the Unicode data is one compressed table and a few packed buffers, the hot paths are compiled to
  native code where the runtime supports it, and text that is already normalized is returned as it is, without
  building a new string.

## Quick start

```luau
local normalization = require("@unicode-normalization")

-- "e" then U+0301 COMBINING ACUTE ACCENT, and U+00E9 LATIN SMALL LETTER E WITH ACUTE.
normalization.nfc("e\u{301}") == "\u{E9}"   -- true
normalization.nfd("\u{E9}") == "e\u{301}"   -- true

-- Compatibility forms also fold ligatures, circled digits, full-width letters and the like.
normalization.nfkc("\u{FB01}\u{2460}\u{FF21}")
-- "fi1A"

normalization.isNormalized("e\u{301}", "NFC")
-- false
```

## Installation

### Wally

```toml
[dependencies]
UnicodeNormalization = "brookenrecord/unicode-normalization@1.1.0"
```

Wally installs unicode-core with it.

### Lute

Add the package to your `pkg.luau` from GitHub, then run `lute pkg install`:

```luau
dependencies = {
	["unicode-normalization"] = {
		sourceKind = "github",
		source = "https://github.com/BrookenRecord/unicode-luau",
		rev = "v1.1.0",
		target = "packages/normalization",
	},
},
```

Run your code with `lute pkg run` so that `require("@unicode-normalization")` resolves.

## API

Text is a UTF-8 string. Invalid UTF-8 raises an error, except in text that is all ASCII, which every form leaves as it
is.

### Types

- `Form`: `"NFC" | "NFD" | "NFKC" | "NFKD"`.
- `QuickCheck`: `"yes" | "no" | "maybe"`.

### Normalizing

- `normalization.nfc(text: string): string`: canonical decomposition, then canonical composition. The form to use when
  you do not know which you need.
- `normalization.nfd(text: string): string`: canonical decomposition.
- `normalization.nfkc(text: string): string`: compatibility decomposition, then canonical composition. It can change
  how text looks, as from `ﬁ` to `fi`, so use it to compare or search, not to store what someone wrote.
- `normalization.nfkd(text: string): string`: compatibility decomposition.
- `normalization.normalize(text: string, form: Form): string`: the text in `form`.

Each returns the text itself when it is already normalized. Otherwise the part before the first code point that might
change is copied as it is, and only the rest is normalized.

### Checking

- `normalization.isNormalized(text: string, form: Form): boolean`: whether the text is in `form`. It runs the quick
  check, and normalizes only when the quick check cannot tell.
- `normalization.quickCheck(text: string, form: Form): QuickCheck`: the quick check of UAX #15, section 9. It reads
  each code point once and allocates nothing. `"maybe"` comes only for NFC and NFKC.

### Lookups

- `normalization.canonicalCombiningClass(codepoint: number): number`: the Canonical_Combining_Class of a code point:
  0 for starters, from 1 to 254 for combining marks.

## Behaviour

- Normalizing does not know about the Stream-Safe Text Format (UAX #15, section 13): a run of combining marks of any
  length is normalized as one.
- Case folding (NFKC_Casefold), IDNA (UTS #46) and other mappings built on normalization are not part of the package.

## Unicode® version

Unicode® 17.0.0, and Unicode® Standard Annex #15, [revision 57](https://www.unicode.org/reports/tr15/tr15-57.html).

## Runtime compatibility

The package needs `buffer`, `utf8`, `bit32` and the standard `string` and `table` libraries.

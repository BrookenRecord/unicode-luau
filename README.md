<div align="center">

# 🌐 `unicode-luau`

**Unicode algorithms in pure Luau, for Roblox, Lute and any other Luau runtime**

</div>

<div align="center">

  [![CI](https://github.com/BrookenRecord/unicode-luau/actions/workflows/ci.yml/badge.svg)](https://github.com/BrookenRecord/unicode-luau/actions/workflows/ci.yml)

</div>

unicode-luau is a family of small packages. Each one implements part of the Unicode Standard, and you install only
the ones you need. They share one data pipeline and one Unicode version, and are released together.

| Package | Wally | What it does |
| --- | --- | --- |
| [unicode-segmentation](packages/segmentation/README.md) | `brookenrecord/unicode-segmentation` | Grapheme cluster, word and sentence boundaries ([UAX #29](https://www.unicode.org/reports/tr29/)) |
| [unicode-linebreak](packages/linebreak/README.md) | `brookenrecord/unicode-linebreak` | Line break opportunities ([UAX #14](https://www.unicode.org/reports/tr14/)) |
| [unicode-bidi](packages/bidi/README.md) | `brookenrecord/unicode-bidi` | Embedding levels and visual order of right-to-left and mixed text ([UAX #9](https://www.unicode.org/reports/tr9/)) |
| [unicode-normalization](packages/normalization/README.md) | `brookenrecord/unicode-normalization` | NFC, NFD, NFKC and NFKD ([UAX #15](https://www.unicode.org/reports/tr15/)) |
| [unicode-casemap](packages/casemap/README.md) | `brookenrecord/unicode-casemap` | Full lowercase, uppercase and title case, and case folding for caseless matching |
| [unicode-width](packages/width/README.md) | `brookenrecord/unicode-width` | Monospace display width: how many columns text takes in a terminal or code editor |
| [unicode-properties](packages/properties/README.md) | `brookenrecord/unicode-properties` | General_Category, East_Asian_Width, Script, Script_Extensions and the emoji properties |
| [unicode-core](packages/core/README.md) | `brookenrecord/unicode-core` | Compressed Unicode range tables, shared by the other packages |

- Spec compliant: every package is checked against the official Unicode test files. Segmentation is fuzzed against
  Rust's [unicode-segmentation](https://github.com/unicode-rs/unicode-segmentation), line breaking against
  [ICU4X](https://github.com/unicode-org/icu4x), bidi against Rust's [unicode-bidi](https://github.com/servo/unicode-bidi),
  normalization and case mapping against ICU4X, and width against Rust's
  [unicode-width](https://github.com/unicode-rs/unicode-width).
- Runs anywhere: only standard Luau, so the same code runs on Roblox, in Lute and in other runtimes.
- No third-party dependencies: packages depend only on each other, and are small enough to review.
- Small and fast: the Unicode data is compressed, and the hot paths are compiled to native code where the runtime
  supports it.
- Modern Luau: strict mode, the new type solver, and current syntax.

## Quick start

```luau
local segmenter = require("@unicode-segmentation")

segmenter.splitGraphemes("e\u{301}\u{1F1EF}\u{1F1F5}")
-- { "é", "🇯🇵" }

segmenter.splitWords("Hello, world!")
-- { "Hello", ",", " ", "world", "!" }
```

## Installation

### Wally

```toml
[dependencies]
UnicodeSegmentation = "brookenrecord/unicode-segmentation@1.1.0"
```

Wally installs each package's dependencies with it. Upgrading from `grilme99/unicode-segmentation`? See
[MIGRATION.md](MIGRATION.md).

### Lute

Add the packages to your `pkg.luau` from GitHub, then run `lute pkg install`. Each package's README has the entry.

## Unicode® version

Every package implements Unicode® 17.0.0. The repository pins one Unicode version for all of its packages, so they
always agree with each other: a new Unicode version is a new release of every package.

## Development

Install [Rokit](https://github.com/rojo-rbx/rokit), then:

```sh
rokit install
lute run check   # formatting, lint and types
lute run test    # every package's tests
lute run format  # format in place
```

[AGENTS.md](AGENTS.md) explains the project, its tooling and its conventions, for people as well as agents.

## License

unicode-luau is [MIT licensed](LICENSE.md).

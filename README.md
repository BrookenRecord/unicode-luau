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

## Examples

The packages are made to work together. Each package's README documents its full API.

### Check usernames

Compare names whatever their case or encoding, limit their length in characters as people see them, and find letters
from another script that pass for Latin ones.

```luau
local casemap = require("@unicode-casemap")
local normalization = require("@unicode-normalization")
local properties = require("@unicode-properties")
local segmenter = require("@unicode-segmentation")

-- Names with the same key are the same name
local function nameKey(name: string): string
	return normalization.nfd(casemap.fold(normalization.nfd(name)))
end

local function isLatin(name: string): boolean
	for _, codepoint in utf8.codes(name) do
		local script = properties.script(codepoint)
		-- Digits, punctuation and emoji are Common; combining accents are Inherited
		if script ~= "Latin" and script ~= "Common" and script ~= "Inherited" then
			return false
		end
	end
	return true
end

print(nameKey("JOSÉ") == nameKey("jose\u{301}")) -- true
print(nameKey("STRASSE") == nameKey("Straße")) -- true

print(segmenter.countGraphemes("Zoë👩‍💻")) -- 4, in 15 bytes

print(isLatin("paypal")) -- true
print(isLatin("p\u{430}ypal")) -- false: U+0430 is a Cyrillic letter that looks like "a"
```

### Line up a table

Cut text to fit a column without splitting an emoji or an accented letter, then pad it.

```luau
local casemap = require("@unicode-casemap")
local width = require("@unicode-width")

local function fit(text: string, columns: number): string
	if width.width(text) > columns then
		local kept, used = "", 0
		for _, cluster in width.clusters(text) do
			if used + cluster.width > columns - 1 then
				break
			end
			kept ..= cluster.segment
			used += cluster.width
		end
		text = kept .. "…"
	end
	return text .. string.rep(" ", columns - width.width(text))
end

for _, name in { "josé", "日本語テキスト", "👩‍💻 developer" } do
	print(`{fit(casemap.title(name), 10)}| {width.width(name)}`)
end
-- José      | 4
-- 日本語テ… | 14
-- 👩‍💻 Develo…| 12
```

### Wrap and lay out text

Break a paragraph into lines that fit, then find the order in which to draw each line's left-to-right and right-to-left
parts.

```luau
local bidi = require("@unicode-bidi")
local linebreak = require("@unicode-linebreak")
local width = require("@unicode-width")

-- The first and last byte of each line
local function wrap(text: string, columns: number): { { from: number, to: number } }
	local lines = {}
	local from, used = 1, 0
	for _, part in linebreak.segments(text) do
		-- Spaces at the end of a line may hang past its edge
		local visible = width.width((string.gsub(part.segment, "%s+$", "")))
		if used > 0 and used + visible > columns then
			table.insert(lines, { from = from, to = part.index - 1 })
			from, used = part.index, 0
		end
		used += width.width(part.segment)
		if part.isMandatory then
			table.insert(lines, { from = from, to = part.index + #part.segment - 1 })
			from, used = part.index + #part.segment, 0
		end
	end
	return lines
end

local text = "The word שלום means peace, and 平和 does too."
local info = bidi.analyze(text)

for number, line in wrap(text, 16) do
	for _, run in bidi.visualRuns(info, line.from, line.to) do
		local direction = if run.level % 2 == 0 then "ltr" else "rtl"
		print(`{number} {direction} "{string.sub(text, run.index, run.finish)}"`)
	end
end
-- 1 ltr "The word "
-- 1 rtl "שלום"
-- 1 ltr " "
-- 2 ltr "means peace, and "
-- 3 ltr "平和 does too."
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

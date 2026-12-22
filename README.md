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

### Search a list

Find items in an inventory, a shop or a list of files, whether or not the player types the accents and capitals.

```luau
local casemap = require("@unicode-casemap")
local normalization = require("@unicode-normalization")
local properties = require("@unicode-properties")

-- "Café" and "CAFE" both become "cafe"
local function searchKey(text: string): string
	local kept = {}
	-- NFKD splits "é" into "e" and an accent, which is a nonspacing mark (Mn)
	for _, codepoint in utf8.codes(normalization.nfkd(text)) do
		if properties.generalCategory(codepoint) ~= "Mn" then
			table.insert(kept, utf8.char(codepoint))
		end
	end
	return casemap.fold(table.concat(kept))
end

local function search(items: { string }, query: string): { string }
	local key = searchKey(query)
	local found = {}
	for _, item in items do
		if string.find(searchKey(item), key, 1, true) then
			table.insert(found, item)
		end
	end
	return found
end

local items = { "Café Table", "Jalapeño", "Épée", "Straßenlaterne", "ＶＩＰ Pass" }

search(items, "cafe") -- { "Café Table" }
search(items, "EPEE") -- { "Épée" }
search(items, "strasse") -- { "Straßenlaterne" }
search(items, "vip") -- { "ＶＩＰ Pass" }
```

### Shorten a message

Fit a chat message into a notification. It ends between words where it can, and never in the middle of an emoji.

```luau
local linebreak = require("@unicode-linebreak")
local segmenter = require("@unicode-segmentation")

local function preview(message: string, limit: number): string
	if segmenter.countGraphemes(message) <= limit then
		return message
	end

	local short, count = "", 0
	for _, part in linebreak.split(message) do
		count += segmenter.countGraphemes(part)
		if count >= limit then
			break
		end
		short ..= part
	end
	if short == "" then
		-- The first word alone is too long
		short = table.concat(segmenter.splitGraphemes(message), "", 1, limit - 1)
	end
	return string.gsub(short, "%s+$", "") .. "…"
end

preview("See you at 8!", 20) -- "See you at 8!"
preview("Meet me by the fountain in ten minutes", 20) -- "Meet me by the…"
preview("明日の午後、駅の前で会いましょう", 10) -- "明日の午後、駅の前…"
preview("👩‍👩‍👧‍👦👩‍💻🇯🇵🎉🎉", 4) -- "👩‍👩‍👧‍👦👩‍💻🇯🇵…"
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

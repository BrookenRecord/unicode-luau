<div align="center">

# 🌐 `unicode-properties`

**General_Category, Script, East_Asian_Width and emoji properties of every code point**

</div>

Unicode character properties of code points, from the Unicode Character Database: General_Category, East_Asian_Width,
Script, Script_Extensions and the emoji properties. Part of [unicode-luau](../../README.md).

Each property is a compressed table of code point ranges. A lookup is a binary search, with a direct table for ASCII,
and it allocates nothing.

## Installation

### Wally

```toml
[dependencies]
UnicodeProperties = "brookenrecord/unicode-properties@1.1.0"
```

### Lute

```luau
dependencies = {
	["unicode-properties"] = {
		sourceKind = "github",
		source = "https://github.com/BrookenRecord/unicode-luau",
		rev = "v1.1.0",
		target = "packages/properties",
	},
},
```

## API

```luau
local properties = require("@unicode-properties")

properties.generalCategory(0x41) -- "Lu"
properties.eastAsianWidth(0x4E00) -- "W"
properties.script(0x0627) -- "Arabic"
properties.scriptExtensions(0x0660) -- { "Arabic", "Thaana", "Yezidi" }
properties.isExtendedPictographic(0x1F600) -- true
```

Every function takes a code point as a number. A number outside `0..0x10FFFF` gets the property's default value.

### Properties

| Function | Returns | Values |
| --- | --- | --- |
| `generalCategory(cp)` | `GeneralCategory` | Short names: `"Lu"`, `"Nd"`, `"Zs"`, … `"Cn"` for unassigned code points |
| `eastAsianWidth(cp)` | `EastAsianWidth` | `"N"`, `"A"`, `"F"`, `"H"`, `"Na"` or `"W"` ([UAX #11](https://www.unicode.org/reports/tr11/tr11-44.html)) |
| `script(cp)` | `Script` | Long names, as in `Scripts.txt`: `"Latin"`, `"Arabic"`, `"Common"`, … `"Unknown"` |
| `scriptExtensions(cp)` | `{ read Script }` | The scripts a code point is used with. A frozen list; for most code points, its Script alone |

### Emoji properties

`isEmoji`, `isEmojiPresentation`, `isEmojiModifier`, `isEmojiModifierBase`, `isEmojiComponent` and
`isExtendedPictographic` each take a code point and return a boolean, from
[`emoji-data.txt`](https://www.unicode.org/reports/tr51/tr51-29.html#Emoji_Properties).

### Values and tables

- `properties.values.generalCategory`, `.eastAsianWidth` and `.script` list every value of the property that occurs,
  with the default first.
- `properties.tables` holds the range table behind each lookup (`rangeData` and `asciiData`), in
  [unicode-core](../core/README.md)'s format, for code that looks up many code points in its own loop. Category `n`
  means `values[n + 1]`. In `tables.emoji` a category is a set of the bits in `properties.emojiFlags`. In
  `tables.scriptExtensions` category 0 means "the Script alone"; the other categories are not part of the API.

### Types

`GeneralCategory`, `EastAsianWidth` and `Script` are unions of string literals. Annotate a variable or parameter with
one, and the type checker rejects a value the property does not have: `local script: Script = "Latn"` is an error.

## Unicode® version

Unicode® 17.0.0, like every package in [unicode-luau](../../README.md).

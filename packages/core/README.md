<div align="center">

# 🌐 `unicode-core`

**Compressed Unicode range tables, shared by the unicode-luau packages**

</div>

The shared pieces of the [unicode-luau](../../README.md) packages: compressed tables of Unicode code point ranges, and
the code that packs, decodes and searches them. The other packages depend on it; you rarely need it directly.

## Installation

### Wally

```toml
[dependencies]
UnicodeCore = "brookenrecord/unicode-core@1.1.0"
```

### Lute

```luau
dependencies = {
	["unicode-core"] = {
		sourceKind = "github",
		source = "https://github.com/BrookenRecord/unicode-luau",
		rev = "v1.1.0",
		target = "packages/core",
	},
},
```

## API

```luau
local core = require("@unicode-core")
```

### `core.base64`

- `core.base64.encode(input: buffer): buffer`
- `core.base64.decode(input: buffer): buffer`

### `core.rangeTable`

A range table is a buffer of sorted, non-overlapping code point ranges, each mapped to a small category number. Each
range takes 8 bytes: the first code point as a u32, then the last code point in the low 21 bits and the category in
the high 11 bits.

- `core.rangeTable.packRanges(ranges: { Range }): buffer`
- `core.rangeTable.lookupCategory(table: buffer, codepoint: number): number`: the category, or 0 when no range holds
  the code point.
- `core.rangeTable.buildAsciiTable(table: buffer, defaultCategory: number?): buffer`: a 128-byte table for code points
  below 128.
- `core.rangeTable.lookupCategoryWithAscii(ascii: buffer, table: buffer, codepoint: number): number`
- `core.rangeTable.readRange(table: buffer, index: number): (number, number, number)`
- `core.rangeTable.sortRanges(ranges: { Range })` and `core.rangeTable.rangesAreSorted(ranges: { Range }): boolean`

### Types

- `Range`: `{ from: number, to: number, category: number }`

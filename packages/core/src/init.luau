--- unicode-core: the shared pieces of the unicode-luau packages. Only what this module returns is public.

const base64 = require("@self/base64")
const rangeTable = require("@self/rangeTable")
const types = require("@self/types")

export type Range = types.Range

return table.freeze({
	base64 = base64,
	rangeTable = rangeTable,
})

--- The public API of unicode-casemap. Upgrading must not change it, so a failure here means a breaking change, not a
--- test to update.

const test = require("@std/test")

const casemap = require("@unicode-casemap")

const EXPORTS = {
	equalsFolded = "function",
	fold = "function",
	isCaseIgnorable = "function",
	isCased = "function",
	lower = "function",
	simpleFold = "function",
	simpleLower = "function",
	simpleTitle = "function",
	simpleUpper = "function",
	title = "function",
	upper = "function",
}

--- Sorted `name: type` pairs, so that a difference shows in one line.
const function sortedPairs(types: { [string]: string }): string
	const parts: { string } = {}
	for key, kind in types do
		table.insert(parts, `{key}: {kind}`)
	end
	table.sort(parts)
	return table.concat(parts, ", ")
end

test.suite("PublicApi", function(suite)
	suite:case("exports the same names", function(assert)
		const types: { [string]: string } = {}
		for key, entry in casemap :: { [string]: unknown } do
			types[key] = typeof(entry)
		end
		assert.eq(sortedPairs(types), sortedPairs(EXPORTS))
	end)

	suite:case("is frozen", function(assert)
		assert.that(table.isfrozen(casemap))
	end)

	suite:case("keeps its signatures", function(assert)
		const text: string = casemap.lower("A") .. casemap.upper("a") .. casemap.title("a") .. casemap.fold("A")
		const same: boolean = casemap.equalsFolded("A", "a")
		const mapped: number = casemap.simpleLower(0x41)
			+ casemap.simpleUpper(0x61)
			+ casemap.simpleTitle(0x61)
			+ casemap.simpleFold(0x41)
		const cased: boolean = casemap.isCased(0x41)
		const ignorable: boolean = casemap.isCaseIgnorable(0x27)
		assert.eq(text, "aAAa")
		assert.eq(same, true)
		assert.eq(mapped, 0x61 + 0x41 + 0x41 + 0x61)
		assert.eq(cased, true)
		assert.eq(ignorable, true)
	end)
end)

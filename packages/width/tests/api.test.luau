--- The public API of unicode-width. Upgrading must not change it, so a failure here means a breaking change, not a
--- test to update.

const test = require("@std/test")

const width = require("@unicode-width")

-- `lute check` type-checks this file, so this fails it if the exported type disappears or changes shape.
const CLUSTER: width.ClusterSegment = { segment = "a", index = 1, width = 1 }

const EXPORTS = {
	clusterWidth = "function",
	clusterWidthCjk = "function",
	clusters = "function",
	clustersCjk = "function",
	codepointWidth = "function",
	codepointWidthCjk = "function",
	width = "function",
	widthCjk = "function",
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
		for key, entry in width :: { [string]: unknown } do
			types[key] = typeof(entry)
		end
		assert.eq(sortedPairs(types), sortedPairs(EXPORTS))
	end)

	suite:case("is frozen", function(assert)
		assert.that(table.isfrozen(width))
	end)

	suite:case("returns values of the exported shapes", function(assert)
		const cluster = width.clusters("a")[1]
		assert.eq(cluster.segment, CLUSTER.segment)
		assert.eq(cluster.index, CLUSTER.index)
		assert.eq(cluster.width, CLUSTER.width)
		assert.eq(typeof(width.width("a")), "number")
		assert.eq(width.codepointWidth(0), nil)
	end)
end)

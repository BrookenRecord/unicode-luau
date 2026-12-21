const test = require("@std/test")

const cases = require("../smoke/cases")

test.suite("SmokeCases", function(suite)
	suite:case("pass in Lute", function(assert)
		assert.eq(table.concat(cases(), "\n"), "")
	end)
end)

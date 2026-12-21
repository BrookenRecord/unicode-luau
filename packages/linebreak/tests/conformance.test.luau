--- Every case of LineBreakTest.txt. Never skip or edit a case to make it pass.

const test = require("@std/test")

const linebreak = require("@unicode-linebreak")
const testData = require("./test-data")

test.suite("LineBreakTest", function(suite)
	for index, entry in testData do
		suite:case(`case_{index}`, function(assert)
			assert.eq(entry.expected, linebreak.split(entry.input))
		end)
	end
end)

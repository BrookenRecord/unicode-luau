--- `lute run test`: every package's tests, then the tests of the commands themselves.

const command = require("./lib/command")

command.runAll({
	{ label = "package tests", args = { command.LUTE, "test", "packages" } },
	{ label = "command tests", args = { command.LUTE, "test", ".lute/tests" } },
})

--- `lute run format`: formats the whole repository in place.

const command = require("./lib/command")

command.runAll({
	{ label = "stylua", args = { "stylua", table.unpack(command.SOURCES) } },
})

--- `lute run check`: formatting, lint and types for the whole repository. Changes nothing.

const command = require("./lib/command")

const SOURCES = command.SOURCES

command.runAll({
	{ label = "stylua --check", args = { "stylua", "--check", table.unpack(SOURCES) } },
	{ label = "lute lint", args = { command.LUTE, "lint", table.unpack(SOURCES) } },
	{ label = "lute check", args = { command.LUTE, "check", table.unpack(SOURCES) } },
})

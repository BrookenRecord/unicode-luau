--- `lute run build`: builds every package into `build/<name>/` for Wally and Rojo. See `.lute/lib/build.luau`.

const build = require("./lib/build")
const command = require("./lib/command")

for _, built in build.buildAll(command.findRoot()) do
	print(`{built.name} {built.version}: {built.directory}`)
end

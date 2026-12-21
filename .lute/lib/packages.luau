--- Every package's `pkg.luau`, read and checked once. The commands and the lint rule find names, versions and
--- dependencies here.

const config = require("./config")

export type Dependency = { read sourceKind: string, read source: string, read version: string }
export type Package = {
	--- The directory under `packages/`.
	read directory: string,
	read name: string,
	read version: string,
	--- The package's own folder of code, relative to its directory.
	read contentRoot: string,
	read readme: string?,
	read description: string,
	--- By alias, which is also the name of the package depended on.
	read dependencies: { read [string]: Dependency },
}

-- `require` needs string literals, so each manifest is named here as well as in `config.PACKAGES`.
const MANIFESTS: { [string]: unknown } = {
	core = require("../../packages/core/pkg"),
	properties = require("../../packages/properties/pkg"),
	segmentation = require("../../packages/segmentation/pkg"),
	linebreak = require("../../packages/linebreak/pkg"),
	bidi = require("../../packages/bidi/pkg"),
	normalization = require("../../packages/normalization/pkg"),
	casemap = require("../../packages/casemap/pkg"),
	width = require("../../packages/width/pkg"),
}

const function field(where: string, value: unknown, name: string): unknown
	if typeof(value) ~= "table" then
		error(`{where} must be a table`, 0)
	end
	return (value :: { [unknown]: unknown })[name]
end

const function stringField(where: string, value: unknown, name: string): string
	const result = field(where, value, name)
	if typeof(result) ~= "string" then
		error(`{where}.{name} must be a string`, 0)
	end
	return result
end

const function readDependencies(where: string, value: unknown): { [string]: Dependency }
	const dependencies: { [string]: Dependency } = {}
	if value == nil then
		return dependencies
	end
	if typeof(value) ~= "table" then
		error(`{where} must be a table`, 0)
	end
	for alias, entry in value :: { [unknown]: unknown } do
		if typeof(alias) ~= "string" then
			error(`{where} has a key that is not a string`, 0)
		end
		const entryWhere = `{where}["{alias}"]`
		const sourceKind = stringField(entryWhere, entry, "sourceKind")
		if sourceKind ~= "path" then
			error(`{entryWhere}: packages in this repository depend on each other by path`, 0)
		end
		dependencies[alias] = table.freeze({
			sourceKind = sourceKind,
			source = stringField(entryWhere, entry, "source"),
			version = stringField(entryWhere, entry, "version"),
		})
	end
	return dependencies
end

const function readPackage(directory: string, expectedName: string, manifest: unknown): Package
	const where = `packages/{directory}/pkg.luau`
	const package = field(where, manifest, "package")
	const name = stringField(`{where}: package`, package, "name")
	if name ~= expectedName then
		error(`{where} names the package {name}, but .lute/lib/config.luau calls it {expectedName}`, 0)
	end
	const readme = field(`{where}: package`, package, "readme")
	const metadata = field(`{where}: package`, package, "metadata")
	return table.freeze({
		directory = directory,
		name = name,
		version = stringField(`{where}: package`, package, "version"),
		contentRoot = stringField(`{where}: package`, package, "content_root"),
		readme = if typeof(readme) == "string" then readme else nil,
		description = stringField(`{where}: package.metadata`, metadata, "description"),
		dependencies = table.freeze(
			readDependencies(`{where}: package.dependencies`, field(`{where}: package`, package, "dependencies"))
		),
	})
end

const list: { Package } = {}
const byName: { [string]: Package } = {}
const byDirectory: { [string]: Package } = {}
for _, entry in config.PACKAGES do
	const manifest = MANIFESTS[entry.directory]
	if manifest == nil then
		error(`packages/{entry.directory}/pkg.luau is not listed in .lute/lib/packages.luau`, 0)
	end
	const package = readPackage(entry.directory, entry.name, manifest)
	table.insert(list, package)
	byName[package.name] = package
	byDirectory[package.directory] = package
end

-- Every package is versioned and released together.
for _, package in list do
	if package.version ~= list[1].version then
		error(`{package.name} is at {package.version}, but {list[1].name} is at {list[1].version}`, 0)
	end
	for alias in package.dependencies do
		if byName[alias] == nil then
			error(`{package.name} depends on {alias}, which is not a package in this repository`, 0)
		end
	end
end

return table.freeze({
	list = table.freeze(list),
	byName = table.freeze(byName),
	byDirectory = table.freeze(byDirectory),
})

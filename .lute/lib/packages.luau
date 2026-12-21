--- Every package's `pkg.luau`, read once. The commands and the lint rule find names, versions and dependencies here.

local config = require("./config")

export type Dependency = { sourceKind: string, source: string, version: string }
export type Manifest = {
	package: {
		name: string,
		version: string,
		content_root: string,
		readme: string?,
		dependencies: { [string]: Dependency },
	},
}
export type Package = {
	directory: string,
	name: string,
	manifest: Manifest,
}

-- `require` needs string literals, so each manifest is named here as well as in `config.PACKAGES`.
local MANIFESTS: { [string]: Manifest } = {
	core = require("../../packages/core/pkg"),
	segmentation = require("../../packages/segmentation/pkg"),
}

local list: { Package } = {}
local byDirectory: { [string]: Package } = {}
for _, entry in config.PACKAGES do
	local manifest = MANIFESTS[entry.directory]
	assert(manifest, `packages/{entry.directory}/pkg.luau is not listed in .lute/lib/packages.luau`)
	assert(
		manifest.package.name == entry.name,
		`packages/{entry.directory}/pkg.luau names the package {manifest.package.name}, not {entry.name}`
	)
	local package = table.freeze({ directory = entry.directory, name = entry.name, manifest = manifest })
	table.insert(list, package)
	byDirectory[entry.directory] = package
end

return table.freeze({
	list = table.freeze(list),
	byDirectory = table.freeze(byDirectory),
})

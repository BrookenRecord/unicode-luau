--- The source of truth for this package's name, version and dependencies. `lute run build` derives `wally.toml` from it.
return {
	package = {
		name = "unicode-core",
		version = "1.1.0",
		content_root = "src",
		readme = "README.md",
		metadata = {
			description = "Shared pieces of the unicode-luau packages: compressed Unicode range tables and their lookup.",
		},
		dependencies = {},
	},
}

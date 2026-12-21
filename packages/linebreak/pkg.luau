--- The source of truth for this package's name, version and dependencies. `lute run build` derives `wally.toml` from it.
return {
	package = {
		name = "unicode-linebreak",
		version = "1.1.0",
		content_root = "src",
		readme = "README.md",
		metadata = {
			description = "Unicode line breaking (UAX #14): where text may wrap, and where it must.",
		},
		dependencies = {
			["unicode-core"] = { sourceKind = "path", source = "../core", version = "^1.1.0" },
		},
	},
}

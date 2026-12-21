--- The source of truth for this package's name, version and dependencies. `lute run build` derives `wally.toml` from it.
return {
	package = {
		name = "unicode-width",
		version = "1.1.0",
		content_root = "src",
		readme = "README.md",
		metadata = {
			description = "Monospace display width: how many columns text takes in a terminal or code editor.",
		},
		dependencies = {
			["unicode-core"] = { sourceKind = "path", source = "../core", version = "^1.1.0" },
			["unicode-segmentation"] = { sourceKind = "path", source = "../segmentation", version = "^1.1.0" },
		},
	},
}

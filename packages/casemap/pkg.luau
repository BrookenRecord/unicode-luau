--- The source of truth for this package's name, version and dependencies. `lute run build` derives `wally.toml` from it.
return {
	package = {
		name = "unicode-casemap",
		version = "1.1.0",
		content_root = "src",
		readme = "README.md",
		metadata = {
			description = "Unicode case mapping and case folding: full lowercase, uppercase and titlecase, and caseless matching.",
		},
		dependencies = {
			["unicode-core"] = { sourceKind = "path", source = "../core", version = "^1.1.0" },
			["unicode-segmentation"] = { sourceKind = "path", source = "../segmentation", version = "^1.1.0" },
		},
	},
}

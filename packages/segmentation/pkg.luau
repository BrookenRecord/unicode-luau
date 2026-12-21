--- The source of truth for this package's name, version and dependencies. `lute run build` derives `wally.toml` from it.
return {
	package = {
		name = "unicode-segmentation",
		version = "1.1.0",
		content_root = "src",
		readme = "README.md",
		metadata = {
			description = "Unicode text segmentation (UAX #29): grapheme clusters, words and sentences.",
		},
		dependencies = {
			["unicode-core"] = { sourceKind = "path", source = "../core", version = "^1.1.0" },
		},
	},
}

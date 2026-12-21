--- The source of truth for this package's name, version and dependencies. `lute run build` derives `wally.toml` from it.
return {
	package = {
		name = "unicode-normalization",
		version = "1.1.0",
		content_root = "src",
		readme = "README.md",
		metadata = {
			description = "Unicode Normalization Forms (UAX #15): NFC, NFD, NFKC and NFKD.",
		},
		dependencies = {
			["unicode-core"] = { sourceKind = "path", source = "../core", version = "^1.1.0" },
		},
	},
}

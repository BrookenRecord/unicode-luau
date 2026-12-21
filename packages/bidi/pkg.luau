--- The source of truth for this package's name, version and dependencies. `lute run build` derives `wally.toml` from it.
return {
	package = {
		name = "unicode-bidi",
		version = "1.1.0",
		content_root = "src",
		readme = "README.md",
		metadata = {
			description = "The Unicode Bidirectional Algorithm (UAX #9): embedding levels and visual order for right-to-left and mixed text.",
		},
		dependencies = {
			["unicode-core"] = { sourceKind = "path", source = "../core", version = "^1.1.0" },
		},
	},
}

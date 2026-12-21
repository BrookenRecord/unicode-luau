--- The source of truth for this package's name, version and dependencies. `lute run build` derives `wally.toml` from it.
return {
	package = {
		name = "unicode-properties",
		version = "1.1.0",
		content_root = "src",
		readme = "README.md",
		metadata = {
			description = "Unicode character properties: General_Category, East_Asian_Width, Script, Script_Extensions and emoji.",
		},
		dependencies = {
			["unicode-core"] = { sourceKind = "path", source = "../core", version = "^1.1.0" },
		},
	},
}

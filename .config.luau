return {
	luau = {
		languagemode = "strict",
		-- Each package's code reaches the other packages through these aliases. Builds for Roblox and Wally replace
		-- them with a `.config.luau` inside each package (see `.lute/build.luau`).
		aliases = {
			["unicode-core"] = "./packages/core/src",
			["unicode-properties"] = "./packages/properties/src",
			["unicode-segmentation"] = "./packages/segmentation/src",
			["unicode-linebreak"] = "./packages/linebreak/src",
			["unicode-bidi"] = "./packages/bidi/src",
			["unicode-normalization"] = "./packages/normalization/src",
			["unicode-casemap"] = "./packages/casemap/src",
			["unicode-width"] = "./packages/width/src",
		},
	},
	lute = {
		lint = {
			-- Any reported violation fails `lute run check`, whatever its severity.
			ruleconfigs = {
				no_any = { off = false },
				prefer_const = { off = false },
			},
			overrides = {
				-- Package code must load in any Luau runtime; tests and commands may use Lute.
				{ paths = { "packages/*/src/**" }, rulepaths = { ".lute/lints" } },
			},
		},
	},
}

return {
	luau = {
		languagemode = "strict",
		lint = { ["*"] = true },
		linterrors = true,
		aliases = {
			batteries = "./Packages/lute/batteries",
			src = "./src",
			std = "~/.lute/typedefs/0.1.0/std",
		},
	},
}

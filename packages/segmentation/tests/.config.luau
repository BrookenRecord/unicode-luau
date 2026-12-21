--- Tells editors and the checker where `@std` and `@lute` are. `lute setup` installs the definitions; Lute itself does not need them.
return {
	luau = {
		languagemode = "strict",
		aliases = {
			std = "~/.lute/typedefs/1.0.1/std",
			lute = "~/.lute/typedefs/1.0.1/lute",
		},
	},
}

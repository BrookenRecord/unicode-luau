--- Keeps package code readable by stock Luau. `.config.luau` applies this rule to `packages/*/src/`.
---
--- Lute turns on syntax that Luau itself keeps behind an experimental flag, such as `if const x = f() then`. A runtime
--- without the flag fails to load the whole package.

const fs = require("@std/fs")
const path = require("@std/path")
const syntax = require("@std/syntax")

const NAME = "portable_syntax"

const EXPERIMENTAL = {
	"%f[%w_]if%s+const%s+[%a_]",
	"%f[%w_]if%s+local%s+[%a_]",
	"%f[%w_]elseif%s+const%s+[%a_]",
	"%f[%w_]elseif%s+local%s+[%a_]",
	"%f[%w_]while%s+const%s+[%a_]",
	"%f[%w_]while%s+local%s+[%a_]",
}

export type Violation = {
	lintname: string,
	location: syntax.Span,
	message: string,
	severity: "error",
	sourcepath: path.Path?,
}

const function lint(cst: syntax.CstStatBlock, sourcepath: path.Path?): { Violation }
	const violations: { Violation } = {}
	if sourcepath == nil then
		return violations
	end
	const source = fs.readFileToString(path.format(sourcepath))
	const code = string.gsub(source, "%-%-[^\n]*", "")
	for _, pattern in EXPERIMENTAL do
		const found = string.match(code, `{pattern}[^\n]*`)
		if found then
			table.insert(violations, {
				lintname = NAME,
				location = cst.location,
				message = `"{found}" is experimental in Luau. Declare the constant on a line of its own.`,
				severity = "error" :: "error",
				sourcepath = sourcepath,
			})
		end
	end
	return violations
end

return table.freeze({ name = NAME, lint = lint })

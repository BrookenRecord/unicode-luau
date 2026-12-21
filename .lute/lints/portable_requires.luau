--- Keeps package code loadable in any Luau runtime. `.config.luau` applies this rule to `packages/*/src/`.
---
--- A module may require its own package's files with `./`, `../` and `@self/`, and another package by its alias, such
--- as `@unicode-core`, if its `pkg.luau` lists that package as a dependency. A package's `init.luau` may not use those
--- aliases: neither Roblox nor Lute applies a package's own `.config` to its `init`, so `init` reaches other packages
--- only through its child modules. `--!native` is rejected too: hot functions take the `@native` attribute instead.

local fs = require("@std/fs")
local path = require("@std/path")
local query = require("@std/syntax/query")
local syntax = require("@std/syntax")

local packages = require("../lib/packages")

local NAME = "portable_requires"

export type Violation = {
	lintname: string,
	location: syntax.Span,
	message: string,
	severity: "error",
	sourcepath: path.Path?,
}

type Context = {
	-- The directory under `packages/`, or nil when the file is outside the packages.
	package: string?,
	isInit: boolean,
}

local function contextOf(sourcepath: path.Path?): Context
	if sourcepath == nil then
		return { package = nil, isInit = false }
	end
	local text = string.gsub(path.format(sourcepath), "\\", "/")
	local package = string.match(text, "packages/([^/]+)/src/")
	local isInit = string.find(text, "packages/[^/]+/src/init%.luau$") ~= nil
	return { package = package, isInit = isInit }
end

local function isRelative(target: string): boolean
	return string.find(target, "^%.%.?/") ~= nil or string.find(target, "^@self/") ~= nil
end

--- Returns what is wrong with a call to `require`, or nil when it is allowed.
local function findProblem(call: syntax.CstExprCall, context: Context): string?
	local argument = call.arguments[1]
	if argument == nil or argument.kind ~= "expr" or argument.tag ~= "string" then
		return "Pass `require` one string literal, so that every runtime and tool can resolve it."
	end
	local target = argument.value.text
	if isRelative(target) then
		return nil
	end

	local alias = string.match(target, "^@([%w%-]+)$")
	local entry = if context.package then packages.byDirectory[context.package] else nil
	if alias == nil or entry == nil or entry.manifest.package.dependencies[alias] == nil then
		return `"{target}" is not part of this package or one of its dependencies. Require "./", "../" and "@self/" `
			.. 'paths, or a package that pkg.luau lists by its alias, such as "@unicode-core".'
	end
	if context.isInit then
		return `init.luau may not require "{target}": Roblox and Lute do not apply the package's own .config to init. `
			.. "Require it from a child module instead."
	end
	return nil
end

local function lint(cst: syntax.CstStatBlock, sourcepath: path.Path?): { Violation }
	local context = contextOf(sourcepath)
	local violations: { Violation } = {}

	if sourcepath then
		local source = fs.readFileToString(path.format(sourcepath))
		if string.find(source, "^%-%-!native") or string.find(source, "\n%-%-!native") then
			table.insert(violations, {
				lintname = NAME,
				location = cst.location,
				message = "Do not use --!native. Put the @native attribute on the functions that need it.",
				severity = "error" :: "error",
				sourcepath = sourcepath,
			})
		end
	end

	local calls = query.findAllFromRoot(cst, function(node): syntax.CstExprCall?
		return if node.kind == "expr" and node.tag == "call" then node else nil
	end).nodes

	for _, call in calls do
		local func = call.func
		if func.tag ~= "global" or func.name.text ~= "require" then
			continue
		end
		local message = findProblem(call, context)
		if message then
			table.insert(violations, {
				lintname = NAME,
				location = call.location,
				message = message,
				severity = "error" :: "error",
				sourcepath = sourcepath,
			})
		end
	end
	return violations
end

return table.freeze({ name = NAME, lint = lint })

# unicode-luau

unicode-luau implements Unicode algorithms in pure Luau, as a family of small packages. They run in any Luau runtime:
Roblox, Lute, Lune or an embedded VM.

**Goals**

- Results that match the Unicode specifications, checked against the official test files.
- Small, independent packages with no third-party dependencies, which are easy to review.
- One data pipeline and one Unicode version for every package.
- Fast enough for per-keystroke use, with little garbage.

**Non-goals**

- Rendering, shaping or locale-specific tailoring.
- Dictionary-based word breaking for scripts such as Thai.

The model is ICU4X: separate packages from one data source, released together. Luau has no tree shaking, so a package
carries only the data and code it needs.

## Commands

Run `rokit install` once to get the pinned tools. Nothing else needs installing.

| Command | Does |
| --- | --- |
| `lute run check` | Checks formatting (StyLua), lint and types. Runs all three even if one fails |
| `lute run test` | Runs every package's tests, then the tests of the commands |
| `lute run format` | Formats the repository in place |
| `lute run generate` | Rewrites every package's `src/generated/` and test data from `unicode-data/` |
| `lute run fetch-data` | Downloads the Unicode files that `.lute/lib/config.luau` lists into `unicode-data/` |
| `lute run bench [text]` | Times segmentation, line breaking, bidi, normalization, case mapping and width interpreted, as written and all native, or only the cases whose name contains the text |
| `lute run fuzz <target> exhaustive 3` | Compares a package with ICU: `grapheme`, `word`, `sentence`, `line`, `normalization`, `casemap` or `titlecase`. Needs a C compiler, `pkg-config` and ICU 78 (`brew install icu4c@78`) |
| `lute run fuzz bidi exhaustive 3` | Compares levels and order with Unicode's own implementation of UAX #9. Needs a C compiler |
| `lute run fuzz width exhaustive 3` | Compares string and code point widths with Rust's `unicode-width`. Needs `cargo` |
| `lute run build` | Builds each package into `build/<name>/` for Wally and Rojo |
| `lute run smoke` | Builds `build/smoke/smoke.rbxl`, which installs the packages the way Wally does and runs smoke cases |

Run `check` and `test` before calling work finished. CI runs them, checks that `generate` changes nothing, builds the
packages and the smoke place, and fuzzes. For a quicker loop, call Lute directly:

```sh
lute test packages/segmentation            # one package
lute test -c "WordBreakTest" packages      # cases by name
lute check packages/core/src/rangeTable.luau
```

`lute setup` is optional. It installs type definitions for `@std` and `@lute` so that editors can resolve them.

## Repository map

| Path | Contents |
| --- | --- |
| `packages/<name>/` | One package: `pkg.luau`, `README.md`, `src/` (its code; `src/init.luau` is the public API), `tests/` |
| `packages/*/src/generated/` | Unicode data, written by `lute run generate`. Never edit it |
| `packages/*/benches/` | What `lute run bench` runs |
| `unicode-data/` | The Unicode files for the version in `.lute/lib/config.luau` |
| `unicode-data/bidi-reference/` | The sources of Unicode's own implementation of UAX #9, unmodified |
| `.lute/*.luau` | The commands above. `.lute/lib/command.luau` lists the paths they cover |
| `.lute/lib/` | Parsers, emitters and the package list shared by the commands |
| `.lute/lints/` | Custom lint rules, applied to `packages/*/src/` only |
| `.lute/smoke/cases.luau` | Smoke cases, run in Roblox by `lute run smoke` and in Lute by `lute run test` |
| `.lute/tests/` | Tests of the commands themselves |
| `fuzz/icu/` | The C program that prints what ICU makes of a text, for every fuzz target but `bidi` and `width` |
| `fuzz/bidi-reference/` | The C program that prints what Unicode's implementation of UAX #9 makes of a text |
| `fuzz/width-rust/` | The Rust program that prints what the `unicode-width` crate makes of a text |
| `fuzz/input.h` | How the C programs read a text |
| `.config.luau` | Luau language mode, lint rules and the aliases between packages |

## Packages

- Every package lives in `packages/<directory>/` and is listed in `.lute/lib/config.luau` and `.lute/lib/packages.luau`.
- `pkg.luau` is the source of truth for name, version and dependencies. `lute run build` derives `wally.toml`,
  `default.project.json` and the Roblox `.config.luau` from it. Never commit those files.
- Every package has the same version and is released together. `.lute/lib/packages.luau` fails when they differ.
- On Wally they are published as `brookenrecord/<name>`. Wally accepts only lowercase scopes.
- Packages depend on each other by path in `pkg.luau`, and require each other by alias: `require("@unicode-core")`.
- Depend on another package for its code or its large tables, not for one small table: requiring a package loads all
  of its data. Generate the small table into the package that needs it instead, and test that it agrees with the other
  package for every code point, as `packages/segmentation/tests/properties.test.luau` does.

## Code rules

- `packages/*/src/` uses only standard Luau. No Roblox globals (the type checker rejects them) and no `@std` or `@lute`.
  The `portable_syntax` lint rejects syntax that stock Luau keeps behind an experimental flag, though Lute accepts it.
  The `portable_requires` lint enforces the require rules:
  - Require the package's own files with `./`, `../` or `@self/` and a string literal.
  - Require another package only by its alias, and only if `pkg.luau` lists it.
  - `init.luau` never requires another package. Neither Roblox nor Lute applies a package's own `.config` to its
    `init`, so `init` reaches other packages through its child modules.
- Native code is explicit: put `@native` on the functions that run for each code point or each segment, and never
  `--!native` on a file. Code that runs once, such as decoding tables, stays interpreted. Back each `@native` with
  `lute run bench`: "as written" should match "all native".
- Luau inlines functions only within a module. A lookup that runs for each code point belongs in the module that calls
  it, even if that repeats a few lines of `unicode-core`; then add a test that the copy agrees with core for every
  code point, as `packages/segmentation/tests/lookup.test.luau` does.
- Everything is `--!strict` by default. Annotate function parameters and returns.
- Never use `any`. Use `unknown` and narrow it.
- Fix the cause of a type or lint error. Do not cast or suppress to silence it unless the tool is wrong, and then say
  why in a comment.
- Files and functions are `camelCase`, types are `PascalCase`, constants are `UPPER_CASE`. Generated files and
  commands use `kebab-case`. Lint rule files use the rule's `snake_case` name.
- Comments explain what the code cannot: a rule of the specification, an invariant, a trade-off.
- Keep status out of docs and comments: what is built, planned or blocked. Write lasting rules and reasons; leave status
  to issues, pull requests and commit messages.
- A public API changes only in a major version. `packages/segmentation/tests/api.test.luau` pins unicode-segmentation's.

## Modern Luau

**Your training data predates much of this syntax. Use the newest form the pinned tools support, and do not "correct"
it to older Luau.** When unsure whether something is supported, try it: `lute run check` decides.

### Use

| Feature | Form | Notes |
| --- | --- | --- |
| Constants | `const x = 1`, `const function f() end` | For every binding that is never reassigned; `prefer_const` enforces it. This fixes the binding, not the table it holds: use `table.freeze` for that |
| Conditional bindings | `if const x = find() then`, `elseif const`, `while const`, and in `if` expressions | One name, no compound conditions. `false` fails the test as well as `nil` Not in `packages/*/src/`: stock Luau keeps it behind an experimental flag |
| Read-only types | `{ read T }`, `{ read [K]: V }`, `{ read x: T }` | For parameters a function does not modify. Callers can then pass narrower types |
| Explicit type arguments | `newList<<number>>()` | When `T` cannot be inferred. Better than a cast |
| Derived types | `keyof<T>`, `index<T, "key">`, `setmetatable<T, M>` | Instead of repeating a type |
| Type functions | `type function f(t) ... end` | Only when the built-in ones cannot express it |
| `unknown`, `never` | `const unreachable: never = kind` | Untyped input, and proving that every case is handled |
| Library | `math.isfinite`, `math.isnan`, `table.freeze`, `table.clone`, `table.create` | |
| Older, often missed | `for k, v in t`, `` `{x}` ``, `if a then b else c`, `//`, `+=`, `continue` | Instead of `pairs`, `..` chains, `a and b or c` |

```luau
type Display = "flex" | "grid"

const function widest(widths: { read number }): number?
	local result: number? = nil
	for _, width in widths do
		result = math.max(result or width, width)
	end
	return result
end

const function describe(display: Display, widths: { read number }): string
	const width = widest(widths)
	return if width then `{display}, {width} wide` else display
end
```

### Exported values

`export const` and `export function` are the preferred module style, provided `lute run check` accepts them. If it does
not, end the module with `return table.freeze({ ... })`. Callers of `require` see no difference.

### Do not use

- Anything behind an experimental Luau flag, even if its RFC is accepted.
- Library functions that only some runtimes provide.
- Cyclic requires.

### Finding new syntax

When bumping Lute or StyLua, read the [Luau releases](https://github.com/luau-lang/luau/releases) and
[syntax docs](https://luau.org/syntax), and add what these packages should use to the table above. An accepted RFC does not prove
that a feature has shipped.

When Lute's version number changes, also update the `~/.lute/typedefs/` paths in `.lute/.config.luau`,
`packages/*/tests/.config.luau` and `.vscode/settings.json`, and run `lute setup`. `check` does not notice old paths.

## Unicode data

- `.lute/lib/config.luau` pins one Unicode version for every package. Changing it is one change for the whole
  repository: fetch the data, regenerate, and release every package together.
- `lute run fetch-data` downloads the files that `.lute/lib/config.luau` lists. `lute run generate` writes each package's
  `src/generated/` and the conformance test data, then formats them, so a run on unchanged data changes nothing.
- Generated data is a packed range table (see `packages/core/README.md`), base64-encoded in the module.

## Tests

Test behaviour through the public API where possible. A bug fix starts with a test that fails without it.

- Unit tests use Lute's `@std/test`. Note the argument order of `assert.throwsWith(expectedEnding, func, ...)`.
- Conformance tests run every case of the official Unicode test files. Never skip or edit a case to make it pass.
- Every table that a package generates has a test that compares it with the Unicode files for every code point, through
  the test's own reading of the files, as `packages/casemap/tests/data.test.luau` does. A test that reuses the
  generator's parser or the package's own table repeats their mistakes.
- A conformance test checks how many cases it ran against the total in the official file.
- A test file too large to generate into a module, such as the bidi ones, is read from `unicode-data/` at test time,
  as `packages/bidi/tests/unicodeData.luau` does.
- Test files can share modules: one worker of `lute test` runs several files. A test undoes what it changes in shared
  state, also when it fails.
- `.lute/smoke/cases.luau` holds a few cases per package that run on Roblox as installed by Wally. Keep them few: the
  conformance suites run in Lute.

### Fuzzing

The official test files are samples. The fuzzers find what they leave out, and only an independent reference makes a
fuzzer worth having.

- Never change, correct or excuse the reference to make a comparison pass: no reimplemented rule in `fuzz/`, and no
  skipped check. A difference is a bug in the package until the text of the standard says otherwise. Read all of the
  text around a rule, not only its table or regular expression.
- Where a package differs from its reference on purpose, the fuzzer sends the reference an equivalent text and compares
  its whole answer, as `forReference` in `.lute/lib/fuzz-width.luau` does. The package's README lists each difference.
- Where the text of the standard shows that a reference has a bug, end or leave out only the texts that reach it. Name
  the function in the reference that is wrong, and test those texts in the package with results from the standard.
- Leave a code point out of the inputs only where the reference deliberately implements something else, such as
  dictionaries for words, and say why where it is left out.
- A test that asserts what the package does is no evidence that it is right. Say which rule or example of the standard
  an expected value comes from.
- Build pools and exclusions from the Unicode files, never from a package's own tables: a table that lacks a distinction
  would hide the mistake.
- Each target sweeps every code point in contexts that tell its classes apart. `.lute/tests/fuzz-sweeps.test.luau`
  fails when two classes give the same results.

## Benchmarks

`lute run bench` times segmentation, line breaking, bidi, normalization, case mapping and width in new processes, in three modes: interpreted, as written, and
with every module native. Times vary, so `lute run test` and CI do not run it.

To find out whether a change makes a package faster, keep a copy of the repository without the change and one more,
identical copy, run the benchmark in all of them in turns with nothing else running, and compare medians. The
difference between the two identical copies is noise. Put results in the pull request, not in docs or comments.

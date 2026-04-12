# Contributing

Thanks for taking the time to contribute! This project focuses on a pure-Luau
implementation of Unicode text segmentation (UAX #29). Please keep changes
small, well-tested, and aligned with the Unicode specification.

## Getting Started

### Tooling

We use Lute for running, testing, and linting Luau code.

- Install toolchain via Rokit:

```shell
rokit install
```

### Unicode Data

Unicode data files live in `unicode-data/`. You only need to refresh them when
updating Unicode version or codegen logic:

```shell
lute run fetch-data
lute run generate
stylua .
```

## Development Workflow

### Run tests

```shell
lute test tests
```

### Lint and format

```shell
lute lint src tests .lute
stylua --check .
```

### Optional fuzzing

The fuzz harness compares the Luau word segmenter against Rust's
`unicode-segmentation` implementation. It is opt-in and requires a Rust
toolchain with `cargo` available.

Run the full comparison (category sequences + single-codepoint sweep):

```shell
lute run fuzz exhaustive 5
```

To run only the sweep:

```shell
lute run fuzz sweep
```

The runner logs each step and stores intermediate files (cases, Rust output,
Luau output, and diff) in a temporary directory.

## Code Style

- Keep `src/` free of `@std` and `@lute` dependencies (runtime compatibility).
- Use relative requires inside `src/` modules; use `@self` only in `src/init.luau`.
- Follow the existing flat-loop style for segmentation state machines.
- Prefer ASCII-only comments unless Unicode is required for clarity.

## Tests

Add tests alongside the existing suites in `tests/` and ensure new rules are
covered by official Unicode test data where possible. When adding additional
edge cases, prefer small, focused strings with clear expected output.

## Submitting Changes

- Keep changes focused and include tests.
- Update README or docs if you change public APIs or workflows.
- Avoid editing generated files directly (`src/generated/*` and `tests/test-data.luau`).

Thanks again for contributing!

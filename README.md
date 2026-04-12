<div align="center">

# `✂️ Unicode Segmentation`

**Iterators which split strings on Grapheme Cluster, Word, or Sentence boundaries, according to the [Unicode Standard Annex #29](https://www.unicode.org/reports/tr29/) rules.**

</div>

A lightweight implementation of UAX #29

- **Spec compliant**: Up-to-date Unicode data, verified by the official Unicode test suites, fuzzed against Rust's own unicode segmentation, and maintains 100% test coverage.

- **Excellent compatibility**: It works well in all Luau environments, on or off Roblox.

- **Zero-dependencies**: It doesn't bloat your packages and is very easy to review.

- **Small bundle size**: It compresses the Unicode data and maintains a very small memory footprint.

- **Extremely efficient**: It's carefully optimized for runtime performance.

- **Modern Luau**: It's fully type-checked, runs on the new solver, and takes advantage of modern Luau features.

## Unicode® Version

Unicode® 17.0.0

Unicode® Standard Annex \#29 - [Revision 47](https://www.unicode.org/reports/tr29/tr29-47.html) (2025-08-17)

## Optional Exhaustive Word Fuzzing

The exhaustive word fuzz harness compares this implementation against Rust's
`unicode-segmentation` output. It is opt-in and does not run as part of
`lute test`.

Prerequisites:

- Rust toolchain with `cargo` available.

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

## Acknowledgments

- **The Rust Unicode team ([@unicode-rs](https://github.com/unicode-rs))**:\
   The implementation is based heavily on Rust's [unicode-segmentation] library.

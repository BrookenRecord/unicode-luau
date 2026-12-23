# Migrating from `grilme99/unicode-segmentation`

unicode-segmentation moved into the unicode-luau repository, which holds a family of Unicode packages, and its Wally
scope changed with its owner's GitHub name.

## What you need to change

Change the package name in your `wally.toml`, then run `wally install`:

```toml
[dependencies]
# Before
UnicodeSegmentation = "grilme99/unicode-segmentation@1.0.0"
# After
UnicodeSegmentation = "brookenrecord/unicode-segmentation@1.1.0"
```

`grilme99/unicode-segmentation` gets no more releases.

## What stays the same

- The API: the same functions, category tables and types, with the same names. A test pins them, so they change only
  in a major version.
- The results: the same Unicode version (17.0.0), and the same segments wherever 1.0.0 followed UAX #29. It did not in a
  few rare cases: Indic conjuncts with a zero width non-joiner, a spacing mark or a prepended character, or with another
  mark before the virama, a zero width
  joiner before a pictographic character in a word, and `isWordLike` for some words with marks.
- Runtimes: Roblox, Lute and any other Luau runtime.
- Speed: the same as 1.0.0, within measurement noise, on every benchmark.

## What is new

- The package now depends on `brookenrecord/unicode-core`, which Wally installs with it. It holds the compressed
  Unicode tables that the packages share.
- On Roblox, the package finds unicode-core through a `.config` module inside the package, using Roblox's
  require-by-string aliases. Your code requires the package the same way as before.

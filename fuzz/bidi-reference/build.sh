#!/bin/sh
# Builds main.c with Unicode's reference implementation of UAX #9, into the file named by the first argument.
set -eu

here=$(dirname "$0")
reference="$here/../../unicode-data/bidi-reference"
# The reference is not ours to fix, so its warnings are off.
flags="-O2 -std=gnu11 -w"

mkdir -p "$(dirname "$1")"
# The reference is a program too, whose `main` gets another name. The rest of that file has a variable it needs.
# shellcheck disable=SC2086 # The flags are separate words.
cc $flags -Dmain=referenceMain -I "$here/include" -I "$reference/include" -c -o "$1.$$.o" "$reference/source/bidiref.c"
# shellcheck disable=SC2086
cc $flags -I "$here/include" -I "$reference/include" -o "$1.$$" "$here/main.c" "$1.$$.o" \
	"$reference/source/brinput.c" "$reference/source/brrule.c" "$reference/source/brtable.c" \
	"$reference/source/brtest.c" "$reference/source/brutils.c"
rm "$1.$$.o"
# In one step, so that several fuzz targets can build and run at once.
mv "$1.$$" "$1"

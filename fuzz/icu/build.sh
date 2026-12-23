#!/bin/sh
# Builds main.c against the ICU that pkg-config finds, into the file named by the first argument.
set -eu

# Homebrew does not link its ICU, so pkg-config needs to be told where it is.
for prefix in /opt/homebrew /usr/local; do
	PKG_CONFIG_PATH="${PKG_CONFIG_PATH:+$PKG_CONFIG_PATH:}$prefix/opt/icu4c@78/lib/pkgconfig"
done
export PKG_CONFIG_PATH

mkdir -p "$(dirname "$1")"
libraries=$(pkg-config --variable=libdir icu-uc)
# shellcheck disable=SC2046 # The flags are separate words.
cc -O2 -std=gnu11 -Wall -Wextra -o "$1.$$" "$(dirname "$0")/main.c" \
	$(pkg-config --cflags --libs icu-i18n icu-uc) "-Wl,-rpath,$libraries"
# In one step, so that several fuzz targets can build and run at once.
mv "$1.$$" "$1"

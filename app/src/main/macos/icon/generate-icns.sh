#!/bin/sh
# Makes ../Hexagram.icns, the icon of Hexagram.app, from hexagram-macos.svg:
# run it after changing the SVG and commit the result.  Needs rsvg-convert
# (librsvg) and macOS's iconutil.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# An iconset of 16 to 512 points, each at 1x and 2x.
mkdir "$work/hexagram.iconset"
for size in 16 32 128 256 512; do
    rsvg-convert -w "$size" -h "$size" "$here/hexagram-macos.svg" \
        -o "$work/hexagram.iconset/icon_${size}x${size}.png"
    rsvg-convert -w $((size * 2)) -h $((size * 2)) "$here/hexagram-macos.svg" \
        -o "$work/hexagram.iconset/icon_${size}x${size}@2x.png"
done
iconutil -c icns "$work/hexagram.iconset" -o "$here/../Hexagram.icns"

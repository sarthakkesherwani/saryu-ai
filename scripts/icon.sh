#!/bin/bash
# Turn the transparent master into the ten raster sizes expected by iconutil.
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
source_png="$root/Resources/web/saryu.png"
output="${1:?Usage: scripts/icon.sh path/to/Saryu.icns}"
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
setdir="$temp/Saryu.iconset"
mkdir -p "$setdir" "$(dirname "$output")"
for size in 16 32 128 256 512; do
    for scale in 1 2; do
        suffix=""
        if [ "$scale" -eq 2 ]; then suffix="@2x"; fi
        pixels=$((size * scale))
        sips -z "$pixels" "$pixels" "$source_png" \
          --out "$setdir/icon_${size}x${size}${suffix}.png" >/dev/null
    done
done
iconutil -c icns "$setdir" -o "$output"

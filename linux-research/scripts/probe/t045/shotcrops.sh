#!/usr/bin/env bash
# The same region (fractions of each image's size) of several editor screenshots, zoomed, stacked with labels.
# Usage: shotcrops.sh <out.png> "<x0> <y0> <x1> <y1>" <zoom%> <img> <label> [<img> <label>]...
set -euo pipefail
OUT="$1"; read -r x0 y0 x1 y1 <<< "$2"; ZOOM="$3"; shift 3
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
parts=()
while [ $# -ge 2 ]; do
  read -r W H < <(magick identify -format '%w %h\n' "$1")
  geo=$(awk -v W="$W" -v H="$H" -v a="$x0" -v b="$y0" -v c="$x1" -v d="$y1" \
    'BEGIN{x=int(a*W); y=int(b*H); printf "%dx%d+%d+%d", int(c*W)-x, int(d*H)-y, x, y}')
  part="$TMP/${#parts[@]}.png"
  magick "$1" -crop "$geo" +repage -filter point -resize "$ZOOM%" -background '#222' -fill '#ff0' \
    -gravity northwest -splice 0x22 -pointsize 16 -annotate +4+2 "$2 (${W}x${H})" "$part"
  parts+=("$part"); shift 2
done
magick "${parts[@]}" -background '#222' -gravity northwest -append "$OUT"

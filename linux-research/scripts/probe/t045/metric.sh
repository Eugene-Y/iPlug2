#!/usr/bin/env bash
# shotmetric over regions of an editor screenshot given as fractions of its size (so one spec fits every scale).
# Usage: metric.sh <editor.png> "<name> <x0> <y0> <x1> <y1>"...   (fractions 0..1)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
BIN="${TMPDIR:-/tmp}/t045-shotmetric"
[ "$BIN" -nt "$HERE/shotmetric.c" ] || cc -O2 "$HERE/shotmetric.c" -o "$BIN"
IMG="$1"; shift
read -r W H < <(magick identify -format '%w %h\n' "$IMG")
for spec in "$@"; do
  read -r name x0 y0 x1 y1 <<< "$spec"
  geo=$(awk -v W="$W" -v H="$H" -v a="$x0" -v b="$y0" -v c="$x1" -v d="$y1" \
    'BEGIN{x=int(a*W); y=int(b*H); printf "%dx%d+%d+%d", int(c*W)-x, int(d*H)-y, x, y}')
  magick "$IMG" -crop "$geo" +repage -colorspace gray pgm:- | "$BIN" "$name"
done

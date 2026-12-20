#!/usr/bin/env bash
# Side-by-side 4x crops of run-textprobe.sh output (logical region 0,0 210x140 at each scale).
# Usage: crops.sh <probe-outdir> <font-basename> <out.png> "<variant> <scale> <dpr>"...
set -euo pipefail
DIR="$1"; FONT="$2"; OUT="$3"; shift 3
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
parts=()
for spec in "$@"; do
  read -r v s d <<< "$spec"
  w=$(awk -v s="$s" -v d="$d" 'BEGIN{print int(210*s*d)}'); h=$(awk -v s="$s" -v d="$d" 'BEGIN{print int(140*s*d)}')
  zoom=$(awk -v d="$d" 'BEGIN{print int(400/d)}')
  part="$TMP/${#parts[@]}.png"
  magick "$DIR/$v-$FONT-s$s-d$d-r0.ppm" -crop "${w}x${h}+0+0" +repage -filter point -resize "${zoom}%" \
    -background '#333' -fill '#ff0' -gravity north -splice 0x24 -pointsize 18 -annotate +0+2 "$v scale $s dpr $d" "$part"
  parts+=("$part")
done
magick "${parts[@]}" -background '#222' -gravity northwest +append "$OUT"

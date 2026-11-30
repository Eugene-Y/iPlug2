#!/usr/bin/env bash
# Builds textprobe.c against NanoVG sources (a git rev's and this tree's, stb_truetype and FreeType) and renders
# the sheet at several draw scales / device pixel ratios. Run inside the iplug2-linux container (dock.sh).
# Usage: run-textprobe.sh <outdir> <old-rev> <font.ttf>...
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(git -C "$HERE" rev-parse --show-toplevel)"
OUT="$1"; OLD="$2"; shift 2
mkdir -p "$OUT/src-old" "$OUT/bin"
for f in nanovg.c nanovg.h fontstash.h stb_truetype.h stb_image.h; do
  git -C "$REPO" show "$OLD:Dependencies/IGraphics/NanoVG/src/$f" > "$OUT/src-old/$f"
done
NEW="$REPO/Dependencies/IGraphics/NanoVG/src"
FT_CFLAGS="$(pkg-config --cflags freetype2)"; FT_LIBS="$(pkg-config --libs freetype2)"
cc -O1 -w -I"$OUT/src-old" "$HERE/textprobe.c" -lm -o "$OUT/bin/old-stb"
cc -O1 -w -I"$NEW" "$HERE/textprobe.c" -lm -o "$OUT/bin/new-stb"
cc -O1 -w -DFONS_USE_FREETYPE $FT_CFLAGS -I"$OUT/src-old" "$HERE/textprobe.c" $FT_LIBS -lm -o "$OUT/bin/old-ft"
cc -O1 -w -DFONS_USE_FREETYPE $FT_CFLAGS -I"$NEW" "$HERE/textprobe.c" $FT_LIBS -lm -o "$OUT/bin/new-ft"
for font in "$@"; do
  fn="$(basename "$font" .ttf)"
  for cfg in "1 1 0" "1 2 0" "1 1.5 0" "2 1 0" "1.137 1 0" "1.137 2 0" "1.25 1 0" "0.87 1 0" "1 1 0.3" "1 1 0.7853982" "1 1 1.0" "1.137 1 0.3"; do
    set -- $cfg
    tag="$fn-s$1-d$2-r$3"
    for v in old-stb new-stb old-ft new-ft; do
      "$OUT/bin/$v" "$font" "$OUT/$v-$tag" "$1" "$2" "$3" >> "$OUT/metrics.txt"
    done
    if cmp -s "$OUT/old-stb-$tag.verts" "$OUT/new-stb-$tag.verts" && cmp -s "$OUT/old-stb-$tag.ppm" "$OUT/new-stb-$tag.ppm"; then
      echo "$tag: stb old == new (vertices and image bit-identical)" >> "$OUT/identical.txt"
    else
      echo "$tag: stb old != new" >> "$OUT/identical.txt"
    fi
  done
done
cat "$OUT/identical.txt"
# Width deltas (nvgTextBounds, logical px) per label: FreeType alone (new-ft vs new-stb) and both changes
# (new-ft vs old-stb).
widths() {  # <a> <b>
  for f in "$OUT"/$2-*-r0.bounds; do
    tag="${f#"$OUT"/$2-}"; tag="${tag%.bounds}"
    paste "$OUT/$1-$tag.bounds" "$f" | awk -v t="$tag" -v ab="$2 - $1" -F'width' '{ split($2, a, " "); split($3, b, " ");
      d = b[1] - a[1]; if (n == 0 || d > max) max = d; if (n == 0 || d < min) min = d; n++ }
      END { printf "%s: %d labels, width %s from %+.2f to %+.2f px\n", t, n, ab, min, max }'
  done
}
{ widths new-stb new-ft; widths old-stb new-ft; } | tee "$OUT/widths.txt"

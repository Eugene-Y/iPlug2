#!/usr/bin/env bash
# Reviewer's extra textprobe cases: a translation in the transform (IGraphics layers translate by -bounds) and
# rotations at draw scale 1 whose average scale rounds to 0.99999994 (45 deg, 1 rad). Builds textprobe.c with an optional TX/TY translation after nvgScale.
# Run inside the container: run.sh <outdir> <old-rev> <font.ttf>
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(git -C "$HERE" rev-parse --show-toplevel)"
OUT="$1"; OLD="$2"; FONT="$3"
mkdir -p "$OUT/src-old" "$OUT/bin"
for f in nanovg.c nanovg.h fontstash.h stb_truetype.h stb_image.h; do
  git -C "$REPO" show "$OLD:Dependencies/IGraphics/NanoVG/src/$f" > "$OUT/src-old/$f"
done
sed 's|nvgScale(vg, drawScale, drawScale);.*|nvgScale(vg, drawScale, drawScale); nvgTranslate(vg, getenv("TX") ? atof(getenv("TX")) : 0, getenv("TY") ? atof(getenv("TY")) : 0);|' \
  "$REPO/linux-research/scripts/probe/t045/textprobe.c" > "$OUT/textprobe_tx.c"
grep -q 'getenv("TX")' "$OUT/textprobe_tx.c"
cc -O1 -w -I"$OUT/src-old" "$OUT/textprobe_tx.c" -lm -o "$OUT/bin/old-stb"
cc -O1 -w -I"$REPO/Dependencies/IGraphics/NanoVG/src" "$OUT/textprobe_tx.c" -lm -o "$OUT/bin/new-stb"
: > "$OUT/identical.txt"; : > "$OUT/metrics.txt"
for cfg in "1 1 0 -7 -3" "1 2 0 -7 -3" "1 1.5 0 -8 -4" "1 1 0 -7.5 -3.5" "1 1.5 0 -7 -3" "1 2 0 -7.25 -3.25" "1 1 0.7853982 0 0" "1 1 1.0 0 0" "1 1 1.5707964 0 0" "1.137 1 0 -7 -3"; do
  set -- $cfg
  tag="s$1-d$2-r$3-tx$4-ty$5"
  for v in old-stb new-stb; do
    TX=$4 TY=$5 "$OUT/bin/$v" "$FONT" "$OUT/$v-$tag" "$1" "$2" "$3" >> "$OUT/metrics.txt"
  done
  if cmp -s "$OUT/old-stb-$tag.verts" "$OUT/new-stb-$tag.verts" && cmp -s "$OUT/old-stb-$tag.ppm" "$OUT/new-stb-$tag.ppm"; then r="bit-identical"
  elif cmp -s "$OUT/old-stb-$tag.ppm" "$OUT/new-stb-$tag.ppm"; then r="image identical, vertices differ"
  else r="DIFFER"; fi
  echo "$tag: stb old vs new: $r" >> "$OUT/identical.txt"
done
python3 "$HERE/ppmdiff.py" "$OUT" >> "$OUT/identical.txt"
cat "$OUT/identical.txt"

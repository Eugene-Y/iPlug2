#!/usr/bin/env bash
# Counts black frames of an editor in REAPER while it is resized, by grabbing its screen area as fast as possible.
# Runs INSIDE the GUI container (gx.sh). Usage: blink.sh <outdir> "<FMT: Name>" <plugin> <mode> [steps]
#   mode corner: a held-mouse drag of iPlug's corner resizer, out and back, <steps> moves each way (default 60);
#   mode host:   REAPER's FX window resized by the window manager (xdotool windowsize), <steps> sizes each way;
#   mode idle:   no resize (the baseline: an editor that is never black).
# The grabbed area is the editor's opening size from its top-left corner (the part present at every size), plus
# GRAB_PAD=<dx>x<dy> pixels to the right and below (to cover what a growing editor adds).
set -uo pipefail
OUT="$1"; FX="$2"; PLUG="$3"; MODE="$4"; STEPS="${5:-60}"
HERE="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$OUT"
BF=/tmp/t043-blackframes
gcc -O2 -o "$BF" "$HERE/probe/t043/blackframes.c" -lX11 -lXext || exit 1
"$HERE/reaper-up.sh" "$PLUG" >/dev/null
"$HERE/rpr.sh" "reaper.InsertTrackAtIndex(0,true); local t=reaper.GetTrack(0,0); reaper.TrackFX_AddByName(t,\"$FX\",false,-1); reaper.TrackFX_Show(t,0,3)" >/dev/null
sleep 3
top=$(xdotool search --onlyvisible --name "${FX#*: }.*Track 1" | tail -1)
# the editor = the largest window inside the FX window
read -r OX OY W H < <(xwininfo -id "$top" -tree | awk '/^ +0x/{ split($(NF-1),g,"[x+]"); split($NF,a,"+"); if (g[1]*g[2] > best) { best=g[1]*g[2]; r=a[2]" "a[3]" "g[1]" "g[2] } } END { print r }')
echo "editor at $OX,$OY ${W}x${H}; FX window $top" | tee "$OUT/geometry.txt"
import -window root "$OUT/before.png"
PAD="${GRAB_PAD:-0x0}"; PX="${PAD%x*}"; PY="${PAD#*x}"
SECS=$(( STEPS / 10 + 4 ))
DARKEST="$OUT/darkest.ppm" "$BF" "$OX" "$OY" $((W + PX)) $((H + PY)) "$SECS" > "$OUT/frames.txt" 2> "$OUT/summary.txt" &
BFPID=$!
sleep 0.5
case "$MODE" in
  corner)
    xdotool mousemove $((OX + W - 4)) $((OY + H - 4)); sleep 0.3
    xdotool mousedown 1; sleep 0.1
    for i in $(seq "$STEPS"); do xdotool mousemove_relative -- 4 2; sleep 0.02; done
    for i in $(seq "$STEPS"); do xdotool mousemove_relative -- -4 -2; sleep 0.02; done
    xdotool mouseup 1;;
  host)
    read -r TW TH < <(xdotool getwindowgeometry "$top" | awk '/Geometry/{ split($2,g,"x"); print g[1], g[2] }')
    for i in $(seq "$STEPS"); do xdotool windowsize "$top" $((TW + 4 * i)) $((TH + 2 * i)); sleep 0.02; done
    for i in $(seq "$STEPS" -1 0); do xdotool windowsize "$top" $((TW + 4 * i)) $((TH + 2 * i)); sleep 0.02; done;;
  idle) sleep $(( STEPS / 25 ));;
esac
wait $BFPID
import -window root "$OUT/after.png"
echo "mode $MODE steps $STEPS: $(cat "$OUT/summary.txt")" | tee -a "$OUT/summary.txt"
convert "$OUT/darkest.ppm" "$OUT/darkest.png" && rm -f "$OUT/darkest.ppm"
gzip -9f "$OUT/frames.txt"
pkill -f '^/opt/REAPER/reaper -nonewinst' 2>/dev/null; pkill -x reaper 2>/dev/null; true

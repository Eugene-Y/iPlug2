#!/usr/bin/env bash
# Every state a screen area passes through while REAPER opens an editor, closes it and opens it twice more: what
# the editor's window shows before its first frame. Runs INSIDE the GUI container (gx.sh).
# Usage: open.sh <outdir> "<FMT: Name>" <plugin> <x> <y> <w> <h>   (the area where the FX window opens)
# Out: distinct/*.png (named by ms since the grab started), sheet.png, events.txt (ms of each open/close).
set -uo pipefail
OUT="$1"; FX="$2"; PLUG="$3"; X="$4"; Y="$5"; W="$6"; H="$7"
HERE="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$OUT/distinct"
BF=/tmp/t043-blackframes
gcc -O2 -o "$BF" "$HERE/probe/t043/blackframes.c" -lX11 -lXext || exit 1
"$HERE/reaper-up.sh" "$PLUG" >/dev/null
"$HERE/rpr.sh" "reaper.InsertTrackAtIndex(0,true); reaper.TrackFX_AddByName(reaper.GetTrack(0,0),\"$FX\",false,-1)" >/dev/null
sleep 1
T0=$(date +%s%3N)
DISTINCT="$OUT/distinct" "$BF" "$X" "$Y" "$W" "$H" 75 > "$OUT/frames.txt" 2> "$OUT/summary.txt" &
BFPID=$!
show() { echo "$(( $(date +%s%3N) - T0 )) $1" >> "$OUT/events.txt"; "$HERE/rpr.sh" "reaper.TrackFX_Show(reaper.GetTrack(0,0),0,$2)" >/dev/null; }
sleep 1; show open 3; sleep 3; show close 2; sleep 1; show reopen 3; sleep 2; show close 2; sleep 1; show reopen 3
wait $BFPID
for f in "$OUT"/distinct/*.ppm; do convert "$f" "${f%.ppm}.png" && rm -f "$f"; done
gzip -9f "$OUT/frames.txt"
(cd "$OUT/distinct" && montage -label '%t' ./*.png -tile 6x -geometry "$((W / 2))x$((H / 2))+4+4" ../sheet.png)
echo "$(ls "$OUT/distinct" | wc -l) distinct states; $(cat "$OUT/summary.txt")" | tee -a "$OUT/summary.txt"
pkill -f '^/opt/REAPER/reaper -nonewinst' 2>/dev/null; pkill -x reaper 2>/dev/null; true

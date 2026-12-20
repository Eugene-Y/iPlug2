#!/usr/bin/env bash
# Start REAPER with one plug-in, open its editor, right-click (held, as a person does) at <x> <y> inside the editor,
# screenshot the open menu. Leaves REAPER and the menu running for the next step. Runs INSIDE the GUI container.
# Usage: open-menu.sh <out> "<VST3: Name>" <plugin> <x> <y>
# Env: ASAN=1 preloads libasan (for a plug-in built with -fsanitize=address); its reports go to /tmp/asan.*
set -uo pipefail
OUT="$1"; FX="$2"; PLUG="$3"; X="$4"; Y="$5"; NAME="${FX#*: }"
HERE="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$OUT"
WRAP="stdbuf -oL -eL"
[ "${ASAN:-}" = 1 ] && WRAP="env LD_PRELOAD=$(gcc -print-file-name=libasan.so) ASAN_OPTIONS=detect_leaks=0:log_path=/tmp/asan $WRAP"
rm -f /tmp/asan.*
REAPER_WRAPPER="$WRAP" "$HERE/reaper-up.sh" "$PLUG" > "$OUT/reaper-up.txt" 2>&1
"$HERE/rpr.sh" "reaper.InsertTrackAtIndex(0,true); local t=reaper.GetTrack(0,0); reaper.TrackFX_AddByName(t,\"$FX\",false,-1); reaper.TrackFX_Show(t,0,3)" >/dev/null
sleep 3
w=$(for x in $(xdotool search --onlyvisible --name "$NAME.*Track 1"); do xprop -id "$x" WM_CLASS | grep -q '"REAPER"' && echo "$x"; done | tail -1)
echo "$w" > /tmp/t040-fxwin
read -r OX OY < <(xwininfo -id "$w" -tree | awk '/^ +0x[0-9a-f]+ /{ split($(NF-1),g,"[x+]"); split($NF,a,"+"); if (g[1]*g[2] > best) { best=g[1]*g[2]; r=a[2]" "a[3] } } END { print r }')
echo "$OX $OY" > /tmp/t040-origin
import -window root "$OUT/e01-editor.png"
xdotool mousemove $((OX + X)) $((OY + Y)) mousedown 3; sleep 0.15; xdotool mouseup 3; sleep 1.5
import -window root "$OUT/e02-menu.png"
echo "FX window $w, editor origin $OX $OY, click at $((OX + X)) $((OY + Y))"

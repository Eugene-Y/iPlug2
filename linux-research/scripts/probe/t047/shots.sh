#!/usr/bin/env bash
# Editor grabs at open size and after a corner drag to another scale, optionally after clicking a tab first.
# Runs INSIDE the GUI container (gx.sh). Usage: shots.sh <outdir> "<FMT: Name>" <plugin> <dx> <dy> [<tabx> <taby>]
# Writes open.png, scaled.png, geometry.txt.
set -uo pipefail
OUT="$1"; FX="$2"; PLUG="$3"; DX="$4"; DY="$5"; TABX="${6:-}"; TABY="${7:-}"
HERE="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$OUT"
"$HERE/reaper-up.sh" "$PLUG" >/dev/null
"$HERE/rpr.sh" "reaper.InsertTrackAtIndex(0,true); local t=reaper.GetTrack(0,0); reaper.TrackFX_AddByName(t,\"$FX\",false,-1); reaper.TrackFX_Show(t,0,3)" >/dev/null
sleep 4
editor() {
  local top; top=$(xdotool search --onlyvisible --name "${FX#*: }.*Track 1" | tail -1)
  xwininfo -id "$top" -tree | awk '/^ +0x/{ split($(NF-1),g,"[x+]"); split($NF,a,"+"); if (g[1]*g[2] > best) { best=g[1]*g[2]; r=a[2]" "a[3]" "g[1]" "g[2] } } END { print r }'
}
grab() { read -r OX OY W H < <(editor); echo "$1: editor at $OX,$OY ${W}x${H}" >> "$OUT/geometry.txt"; import -window root -crop "${W}x${H}+$OX+$OY" +repage "$OUT/$1.png"; }
: > "$OUT/geometry.txt"
read -r OX OY W H < <(editor)
[ -n "$TABX" ] && { xdotool mousemove $((OX + TABX)) $((OY + TABY)) click 1; sleep 0.5; }
xdotool mousemove 0 0; sleep 0.5
grab open
xdotool mousemove $((OX + W - 4)) $((OY + H - 4)); sleep 0.3
xdotool mousedown 1; sleep 0.1
for i in $(seq 20); do xdotool mousemove $((OX + W - 4 + DX * i / 20)) $((OY + H - 4 + DY * i / 20)); sleep 0.03; done
sleep 0.5; xdotool mouseup 1; xdotool mousemove 0 0; sleep 1.5
grab scaled
pkill -f '^/opt/REAPER/reaper -nonewinst' 2>/dev/null; pkill -x reaper 2>/dev/null; true

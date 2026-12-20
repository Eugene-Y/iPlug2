#!/usr/bin/env bash
# The corner resizer's scale readout: editor grabs before, during (button held) and after a corner drag.
# Runs INSIDE the GUI container (gx.sh). Usage: readout.sh <outdir> "<FMT: Name>" <plugin> [<dx> <dy>]
# Writes open.png, dragging.png (button still down), released.png, geometry.txt.
set -uo pipefail
OUT="$1"; FX="$2"; PLUG="$3"; DX="${4:-60}"; DY="${5:-40}"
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
xdotool mousemove 0 0; sleep 0.5
grab open
xdotool mousemove $((OX + W - 4)) $((OY + H - 4)); sleep 0.3
xdotool mousedown 1; sleep 0.1
for i in $(seq 20); do xdotool mousemove $((OX + W - 4 + DX * i / 20)) $((OY + H - 4 + DY * i / 20)); sleep 0.03; done
sleep 1.5
grab dragging
xdotool mouseup 1; xdotool mousemove 0 0; sleep 1.5
grab released
pkill -f '^/opt/REAPER/reaper -nonewinst' 2>/dev/null; pkill -x reaper 2>/dev/null; true

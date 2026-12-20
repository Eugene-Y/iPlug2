#!/usr/bin/env bash
# A parameter's context menu in REAPER: right press held long enough for the host menu to stay, a grab of the screen
# around the editor with the menu open, then the pointer rests on each point (editor-relative; submenus open) and the
# last one is clicked; a grab per point, one after the click, and one with the menu opened again
# and the pointer back on the first point.
# Runs INSIDE the GUI container (gx.sh).
# Usage: menu.sh <outdir> "<FMT: Name>" <plugin> <x> <y> [<hx> <hy>]...
set -uo pipefail
OUT="$1"; FX="$2"; PLUG="$3"; X="$4"; Y="$5"; shift 5
HERE="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$OUT"
"$HERE/reaper-up.sh" "$PLUG" >/dev/null
"$HERE/rpr.sh" "reaper.InsertTrackAtIndex(0,true); local t=reaper.GetTrack(0,0); reaper.TrackFX_AddByName(t,\"$FX\",false,-1); reaper.TrackFX_Show(t,0,3)" >/dev/null
sleep 4
top=$(xdotool search --onlyvisible --name "${FX#*: }.*Track 1" | tail -1)
read -r OX OY W H < <(xwininfo -id "$top" -tree | awk '/^ +0x/{ split($(NF-1),g,"[x+]"); split($NF,a,"+"); if (g[1]*g[2] > best) { best=g[1]*g[2]; r=a[2]" "a[3]" "g[1]" "g[2] } } END { print r }')
echo "editor at $OX,$OY ${W}x${H}" > "$OUT/geometry.txt"
grab() { import -window root -crop "$((W + 500))x$((H + 300))+$OX+$OY" +repage "$OUT/$1.png"; }
xdotool mousemove $((OX + X)) $((OY + Y)); sleep 0.3
xdotool mousedown 3; sleep 0.25; xdotool mouseup 3; sleep 1
grab menu
n=0; FX1="${1:-}"; FY1="${2:-}"
while [ $# -ge 2 ]; do
  n=$((n + 1)); xdotool mousemove $((OX + $1)) $((OY + $2)); sleep 0.8; grab "point$n"; shift 2
done
if [ $n -gt 0 ]; then
  xdotool click 1; sleep 1; grab after
  xdotool mousemove $((OX + X)) $((OY + Y)); sleep 0.3
  xdotool mousedown 3; sleep 0.25; xdotool mouseup 3; sleep 1
  xdotool mousemove $((OX + FX1)) $((OY + FY1)); sleep 0.8; grab reopened; xdotool key Escape; sleep 0.5
fi
ABS="$(cd "$OUT" && pwd)"
"$HERE/rpr.sh" "local t=reaper.GetTrack(0,0); local f=io.open('$ABS/envelopes.txt','w'); f:write(reaper.CountTrackEnvelopes(t)..' '..reaper.CountTrackEnvelopes(t)); f:close()" >/dev/null 2>&1
pkill -f '^/opt/REAPER/reaper -nonewinst' 2>/dev/null; pkill -x reaper 2>/dev/null; true

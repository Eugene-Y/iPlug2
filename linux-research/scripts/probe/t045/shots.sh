#!/usr/bin/env bash
# Editor screenshots in REAPER at its opening size and after a corner-resizer drag (a non-round draw scale).
# Runs INSIDE the GUI container (gx.sh). Usage: shots.sh <outdir> "<FMT: Name>" <plugin> [<dx> <dy>]
#   dx, dy: the corner drag in screen pixels (default 60 40), done in small moves so the final scale is the same
#   for every build of one UI. Env PRE: a command run once REAPER is up, before the plug-in loads (HOME is
#   REAPER's fresh profile), e.g. to write a plug-in's saved scale.
# Writes open.png / scaled.png (the editor area, 1:1), geometry.txt.
set -uo pipefail
OUT="$1"; FX="$2"; PLUG="$3"; DX="${4:-60}"; DY="${5:-40}"
HERE="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$OUT"
"$HERE/reaper-up.sh" "$PLUG" >/dev/null
[ -z "${PRE:-}" ] || HOME=/tmp/rhome bash -c "$PRE"
"$HERE/rpr.sh" "reaper.InsertTrackAtIndex(0,true); local t=reaper.GetTrack(0,0); reaper.TrackFX_AddByName(t,\"$FX\",false,-1); reaper.TrackFX_Show(t,0,3)" >/dev/null
sleep 4
editor() {  # the largest window inside the FX window: x y w h
  local top; top=$(xdotool search --onlyvisible --name "${FX#*: }.*Track 1" | tail -1)
  xwininfo -id "$top" -tree | awk '/^ +0x/{ split($(NF-1),g,"[x+]"); split($NF,a,"+"); if (g[1]*g[2] > best) { best=g[1]*g[2]; r=a[2]" "a[3]" "g[1]" "g[2] } } END { print r }'
}
read -r OX OY W H < <(editor)
echo "open: editor at $OX,$OY ${W}x${H}" | tee "$OUT/geometry.txt"
xdotool mousemove 0 0; sleep 0.5
import -window root -crop "${W}x${H}+$OX+$OY" +repage "$OUT/open.png"
if [ "$DX" != 0 ] || [ "$DY" != 0 ]; then
  xdotool mousemove $((OX + W - 4)) $((OY + H - 4)); sleep 0.3
  xdotool mousedown 1; sleep 0.1
  for i in $(seq 20); do xdotool mousemove $((OX + W - 4 + DX * i / 20)) $((OY + H - 4 + DY * i / 20)); sleep 0.03; done
  sleep 0.3; xdotool mouseup 1
  xdotool mousemove 0 0; sleep 2
  read -r OX OY W H < <(editor)
  echo "after drag $DX,$DY: editor at $OX,$OY ${W}x${H}" | tee -a "$OUT/geometry.txt"
  import -window root -crop "${W}x${H}+$OX+$OY" +repage "$OUT/scaled.png"
fi
pkill -f '^/opt/REAPER/reaper -nonewinst' 2>/dev/null; pkill -x reaper 2>/dev/null; true

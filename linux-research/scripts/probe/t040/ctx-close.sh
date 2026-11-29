#!/usr/bin/env bash
# REAPER's VST3 parameter context menu open, then the plug-in's FX window asked to close (as Alt+F4 does), then the
# menu dismissed. Before T-040 the menu's destruction released an IContextMenuTarget that the closed editor had
# already deleted. Runs INSIDE the GUI container.
# Usage: ctx-close.sh <out> "<VST3: IPlugControls>" <plugin.vst3>
set -uo pipefail
OUT="$1"; FX="$2"; PLUG="$3"; NAME="${FX#*: }"
HERE="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$OUT"; R="$OUT/RESULT.txt"; : > "$R"
log() { echo "$*" | tee -a "$R"; }
g++ -O1 -o /tmp/wm-delete "$(dirname "$0")/wm-delete.c" -lX11 || { log "wm-delete build FAILED"; exit 2; }
REAPER_WRAPPER="stdbuf -oL -eL" "$HERE/reaper-up.sh" "$PLUG" > "$OUT/reaper-up.txt" 2>&1; RPID=$(cat /tmp/reaper.pid)
"$HERE/rpr.sh" "reaper.InsertTrackAtIndex(0,true); local t=reaper.GetTrack(0,0); reaper.TrackFX_AddByName(t,\"$FX\",false,-1); reaper.TrackFX_Show(t,0,3)" >/dev/null
sleep 2.5
w=$(for x in $(xdotool search --onlyvisible --name "$NAME.*Track 1"); do xprop -id "$x" WM_CLASS | grep -q '"REAPER"' && echo "$x"; done | tail -1)
log "FX window: $w"
read -r OX OY < <(xwininfo -id "$w" -tree | awk '/^ +0x[0-9a-f]+ /{ split($(NF-1),g,"[x+]"); split($NF,a,"+"); if (g[1]*g[2] > best) { best=g[1]*g[2]; r=a[2]" "a[3] } } END { print r }')
xdotool mousemove $((OX + 322)) $((OY + 237)) mousedown 3; sleep 0.15; xdotool mouseup 3; sleep 1.5
import -window root "$OUT/m01-menu-open.png"
log "menu windows: $(xdotool search --onlyvisible --name '^menu$' 2>/dev/null | wc -l)"
/tmp/wm-delete "$w"; sleep 1.5
import -window root "$OUT/m02-after-close-request.png"
xdotool key Escape; sleep 0.5; xdotool mousemove 5 5 click 1; sleep 2
import -window root "$OUT/m03-after-menu.png"
log "FX window still mapped: $(xdotool search --onlyvisible --name "$NAME.*Track 1" 2>/dev/null | wc -l)"
if kill -0 "$RPID" 2>/dev/null; then log "REAPER alive"; else log "REAPER DEAD"; fi
log "fx count: $("$HERE/rpr.sh" 'out(reaper.TrackFX_GetCount(reaper.GetTrack(0,0)))' 2>/dev/null)"
pkill -x reaper 2>/dev/null; pkill -f '^/opt/REAPER/reaper -nonewinst' 2>/dev/null
true

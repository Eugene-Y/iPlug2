#!/usr/bin/env bash
# The editor destroyed inside IContextMenu::popup(): REAPER runs reaper.defer callbacks within the parameter menu's
# modal loop, so a deferred "close the FX window" armed just before the right-click fires while the menu is open.
# Before T-040 that crashed REAPER when the menu was destroyed (the deleted IControl was an item target).
# Runs INSIDE the GUI container. Usage: defer-close.sh <out> "<VST3: Name>" <plugin.vst3> <x> <y>
# Env: ASAN=1 preloads libasan (plug-in built with -fsanitize=address); reports are copied to <out>/asan.log.
set -uo pipefail
OUT="$1"; FX="$2"; PLUG="$3"; X="$4"; Y="$5"; NAME="${FX#*: }"
HERE=/Volumes/Storage/code/IPlug2-T-042/linux-research/scripts
mkdir -p "$OUT"; R="$OUT/RESULT.txt"; : > "$R"
log() { echo "$*" | tee -a "$R"; }
WRAP="stdbuf -oL -eL"
[ "${ASAN:-}" = 1 ] && WRAP="env LD_PRELOAD=$(gcc -print-file-name=libasan.so) ASAN_OPTIONS=detect_leaks=0:log_path=/tmp/asan $WRAP"
rm -f /tmp/asan.*
REAPER_WRAPPER="$WRAP" "$HERE/reaper-up.sh" "$PLUG" > "$OUT/reaper-up.txt" 2>&1; RPID=$(cat /tmp/reaper.pid)
"$HERE/rpr.sh" "reaper.InsertTrackAtIndex(0,true); local t=reaper.GetTrack(0,0); reaper.TrackFX_AddByName(t,\"$FX\",false,-1); reaper.TrackFX_Show(t,0,3)" >/dev/null
sleep 3
w=$(for x in $(xdotool search --onlyvisible --name "$NAME.*Track 1"); do xprop -id "$x" WM_CLASS | grep -q '"REAPER"' && echo "$x"; done | tail -1)
[ -n "$w" ] || { log "no FX window: the plug-in did not load (an ASan build needs ASAN=1)"; pkill -x reaper; exit 1; }
read -r OX OY < <(xwininfo -id "$w" -tree | awk '/^ +0x[0-9a-f]+ /{ split($(NF-1),g,"[x+]"); split($NF,a,"+"); if (g[1]*g[2] > best) { best=g[1]*g[2]; r=a[2]" "a[3] } } END { print r }')
log "armed: $("$HERE/rpr.sh" 'local t0 = reaper.time_precise()
local function closeLater()
  if reaper.time_precise() - t0 > 2.0 then reaper.TrackFX_Delete(reaper.GetTrack(0,0), 0) else reaper.defer(closeLater) end
end
reaper.defer(closeLater); out("yes")')"
xdotool mousemove $((OX + X)) $((OY + Y)) mousedown 3; sleep 0.15; xdotool mouseup 3; sleep 1
import -window root "$OUT/d01-menu-armed.png"
sleep 2.5
import -window root "$OUT/d02-after-deferred-close.png"
xdotool key Escape; sleep 2
import -window root "$OUT/d03-menu-dismissed.png"
if kill -0 "$RPID" 2>/dev/null; then
  log "REAPER alive"
  log "fx count: $("$HERE/rpr.sh" 'out(reaper.TrackFX_GetCount(reaper.GetTrack(0,0)))')"
  "$HERE/rpr.sh" 'reaper.TrackFX_Show(reaper.GetTrack(0,0),0,3)' >/dev/null; sleep 2
  import -window root "$OUT/d04-reopened.png"
  log "editor reopened: $(xdotool search --onlyvisible --name "$NAME.*Track 1" 2>/dev/null | wc -l)"
  pkill -x reaper; sleep 2
else
  log "REAPER DEAD"
fi
cat /tmp/asan.* > "$OUT/asan.log" 2>/dev/null && log "ASan report: $(grep -m1 -oE 'ERROR: AddressSanitizer: [a-zA-Z-]+' "$OUT/asan.log")" || log "no ASan report"
true

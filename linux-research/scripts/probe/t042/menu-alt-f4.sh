#!/usr/bin/env bash
# What does Alt+F4 do while REAPER's VST3 parameter menu is open? Opens the menu (held right click at <x> <y> in the
# editor), presses Alt+F4 through XTEST (so the window manager's key grabs apply, as for a real key), and records
# whether the menu and the FX window are still there, and who has the X input focus.
# Runs INSIDE the GUI container or on the VM (vm-run.sh). Usage: menu-alt-f4.sh <out> "<VST3: Name>" <plugin> <x> <y>
# Env: AT_SCREEN=1: <x> <y> are screen coordinates (e.g. REAPER's own empty track area, for REAPER's own menu).
set -uo pipefail
OUT="$1"; FX="$2"; PLUG="$3"; X="$4"; Y="$5"; NAME="${FX#*: }"
HERE="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$OUT"; R="$OUT/RESULT.txt"; : > "$R"
log() { echo "$*" | tee -a "$R"; }
"$HERE/reaper-up.sh" "$PLUG" > "$OUT/reaper-up.txt" 2>&1; RPID=$(cat /tmp/reaper.pid)
"$HERE/rpr.sh" "reaper.InsertTrackAtIndex(0,true); local t=reaper.GetTrack(0,0); reaper.TrackFX_AddByName(t,\"$FX\",false,-1); reaper.TrackFX_Show(t,0,3)" >/dev/null
sleep 3
fxwin() { for x in $(xdotool search --onlyvisible --name "$NAME.*Track 1" 2>/dev/null); do xprop -id "$x" WM_CLASS | grep -q '"REAPER"' && echo "$x"; done | tail -1; }
w=$(fxwin)
[ -n "$w" ] || { log "no FX window"; pkill -x reaper; exit 1; }
read -r OX OY < <(xwininfo -id "$w" -tree | awk '/^ +0x[0-9a-f]+ /{ split($(NF-1),g,"[x+]"); split($NF,a,"+"); if (g[1]*g[2] > best) { best=g[1]*g[2]; r=a[2]" "a[3] } } END { print r }')
menus() { xwininfo -root -children | grep -c '"menu"'; }
focus() { xdotool getwindowfocus getwindowname 2>/dev/null || echo "?"; }
[ -n "${AT_SCREEN:-}" ] && OX=0 OY=0
xdotool mousemove $((OX + X)) $((OY + Y)) mousedown 3; sleep 0.15; xdotool mouseup 3; sleep 1
import -window root "$OUT/a01-menu.png"
log "menu open: menus=$(menus) fx-window=$(fxwin) focus=$(focus)"
xdotool key alt+F4; sleep 1.5
import -window root "$OUT/a02-after-alt-f4.png"
log "after Alt+F4: menus=$(menus) fx-window=$(fxwin) focus=$(focus)"
xdotool key Escape; sleep 1
import -window root "$OUT/a03-after-escape.png"
log "after Escape: menus=$(menus) fx-window=$(fxwin) focus=$(focus)"
if kill -0 "$RPID" 2>/dev/null; then log "REAPER alive"; else log "REAPER DEAD"; fi
pkill -x reaper; sleep 1
true

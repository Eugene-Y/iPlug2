#!/usr/bin/env bash
# A host process without GLib: the minimal CLAP host (scripts/probe/mini-clap-host-scale.cpp, X11 + libdl only) opens
# the editor, and clicks (left, held right, double) go to it. HandleButton then finds no GLib to put its nested-loop
# timeout on, and must go on as before. Runs INSIDE the GUI container.
# Usage: no-glib-host.sh <out> <plugin.clap> <x> <y>    (x y: a control inside the editor)
set -uo pipefail
OUT="$1"; PLUG="$2"; X="$3"; Y="$4"
HERE="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$OUT"; R="$OUT/RESULT.txt"; : > "$R"
log() { echo "$*" | tee -a "$R"; }
HOST=/tmp/t042-mini-clap-host
g++ -std=c++17 -O1 -g -I"$HERE/../../Dependencies/IPlug/CLAP_SDK/include" "$HERE/probe/mini-clap-host-scale.cpp" \
  -o "$HOST" -ldl -lX11 || { log "host build failed"; exit 1; }
"$HOST" "$PLUG" fd 8 > "$OUT/host.log" 2>&1 &
HPID=$!
sleep 2.5
w=$(xdotool search --name mini-clap-host | head -1)
read -r WX WY < <(xwininfo -id "$w" | awk '/Absolute upper-left X/{x=$NF} /Absolute upper-left Y/{y=$NF} END{print x,y}')
log "glib in the host process: $(grep -c libglib /proc/$HPID/maps)"
xdotool mousemove $((WX + X)) $((WY + Y)) click 1; sleep 0.3
xdotool mousedown 3; sleep 0.15; xdotool mouseup 3; sleep 0.5
import -window root "$OUT/n01-after-right-click.png"
xdotool key Escape; sleep 0.3
xdotool click --repeat 2 --delay 80 1; sleep 0.3
xdotool mousedown 1; xdotool mousemove_relative 0 -40; sleep 0.2; xdotool mouseup 1; sleep 0.5
import -window root "$OUT/n02-after-drag.png"
log "glib in the host process after the clicks: $(grep -c libglib /proc/$HPID/maps 2>/dev/null)"
wait "$HPID"; log "host exit status: $?"
tail -5 "$OUT/host.log" | sed 's/^/host: /' | tee -a "$R"

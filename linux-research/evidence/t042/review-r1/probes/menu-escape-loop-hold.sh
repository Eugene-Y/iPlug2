#!/usr/bin/env bash
# Opens and closes REAPER's VST3 parameter menu <n> times (held right click at <x> <y> in the editor, then Escape),
# optionally with the parameter automated (env: an envelope and playback), and counts the menus after each step.
# Runs INSIDE the GUI container. Usage: menu-escape-loop.sh <out> "<VST3: Name>" <plugin> <x> <y> <n> [none|env] [param]
set -uo pipefail
OUT="$1"; FX="$2"; PLUG="$3"; X="$4"; Y="$5"; N="$6"; MODE="${7:-none}"; PARAM="${8:-0}"; NAME="${FX#*: }"
HERE=/Volumes/Storage/code/IPlug2-T-042/linux-research/scripts
mkdir -p "$OUT"; R="$OUT/RESULT.txt"; : > "$R"
log() { echo "$*" | tee -a "$R"; }
"$HERE/reaper-up.sh" "$PLUG" > "$OUT/reaper-up.txt" 2>&1; RPID=$(cat /tmp/reaper.pid)
"$HERE/rpr.sh" "reaper.InsertTrackAtIndex(0,true); local t=reaper.GetTrack(0,0); reaper.TrackFX_AddByName(t,\"$FX\",false,-1); reaper.TrackFX_Show(t,0,3)" >/dev/null
sleep 3
fxwin() { for x in $(xdotool search --onlyvisible --name "$NAME.*Track 1" 2>/dev/null); do xprop -id "$x" WM_CLASS | grep -q '"REAPER"' && echo "$x"; done | tail -1; }
w=$(fxwin); [ -n "$w" ] || { log "no FX window"; pkill -x reaper; exit 1; }
read -r OX OY < <(xwininfo -id "$w" -tree | awk '/^ +0x[0-9a-f]+ /{ split($(NF-1),g,"[x+]"); split($NF,a,"+"); if (g[1]*g[2] > best) { best=g[1]*g[2]; r=a[2]" "a[3] } } END { print r }')
if [ "$MODE" = env ]; then
  "$HERE/rpr.sh" 'local t = reaper.GetTrack(0,0); local e = reaper.GetFXEnvelope(t, 0, '"$PARAM"', true)
for i = 0, 60 do reaper.InsertEnvelopePoint(e, i, (i % 2 == 0) and 0 or 1, 0, 0, false, true) end
reaper.Envelope_SortPoints(e); reaper.OnPlayButton(); out("ok")' >/dev/null
fi
menus() { xwininfo -root -children | grep -c '"menu"'; }
opened=0; closed=0
for i in $(seq "$N"); do
  xdotool mousemove $((OX + X)) $((OY + Y)) mousedown 3; sleep ${HOLD:-0.15}; xdotool mouseup 3; sleep 0.8
  m1=$(menus); f1=$(xdotool getwindowfocus getwindowname 2>/dev/null)
  xdotool key Escape; sleep 0.8
  m2=$(menus); f2=$(xdotool getwindowfocus getwindowname 2>/dev/null)
  [ "$m1" = 1 ] && opened=$((opened + 1)); [ "$m1" = 1 ] && [ "$m2" = 0 ] && closed=$((closed + 1))
  log "round $i: open=$m1 focus='$f1' -> after Escape=$m2 focus='$f2' fx-window=$([ -n "$(fxwin)" ] && echo yes || echo NO)"
  if [ "$m2" != 0 ] || [ -z "$(fxwin)" ]; then import -window root "$OUT/round$i.png"; break; fi
done
log "opened $opened, closed by Escape $closed, of $N"
if kill -0 "$RPID" 2>/dev/null; then log "REAPER alive"; else log "REAPER DEAD"; fi
[ -n "${KEEP:-}" ] || { pkill -x reaper; sleep 1; }
true

#!/usr/bin/env bash
# Does the editor keep drawing while REAPER's VST3 parameter menu is open, and does the menu survive automation of
# that parameter? Starts REAPER with one plug-in, opens its editor, optionally starts automating parameter <param>,
# right-clicks (held) at <x> <y> inside the editor, then screenshots twice, 1 s apart, with the menu open.
# Runs INSIDE the GUI container. Usage: menu-freeze.sh <out> "<VST3: Name>" <plugin> <x> <y> [none|lua|env] [param]
#   lua: a reaper.defer loop sets the parameter every 0.25 s (TrackFX_SetParamNormalized) while the menu is open;
#   env: an FX envelope on the parameter (a 2 s ramp, repeated) and playback.
# Also counts reaper.defer callbacks per second (they run from REAPER's SWELL timers, which the menu loop must keep
# running: a menu that stops closing on Escape is the symptom when they starve).
# Env: ASAN=1 preloads libasan. Output: <out>/RESULT.txt, f00 (before), f01..f03 (menu open), f04 (after Escape).
set -uo pipefail
OUT="$1"; FX="$2"; PLUG="$3"; X="$4"; Y="$5"; MODE="${6:-none}"; PARAM="${7:-0}"; NAME="${FX#*: }"
HERE="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$OUT"; R="$OUT/RESULT.txt"; : > "$R"
log() { echo "$*" | tee -a "$R"; }
WRAP="stdbuf -oL -eL"
[ "${ASAN:-}" = 1 ] && WRAP="env LD_PRELOAD=$(gcc -print-file-name=libasan.so) ASAN_OPTIONS=detect_leaks=0:log_path=/tmp/asan $WRAP"
rm -f /tmp/asan.* /tmp/t042-automation.log /tmp/t042-defer.log
REAPER_WRAPPER="$WRAP" "$HERE/reaper-up.sh" "$PLUG" > "$OUT/reaper-up.txt" 2>&1; RPID=$(cat /tmp/reaper.pid)
"$HERE/rpr.sh" "reaper.InsertTrackAtIndex(0,true); local t=reaper.GetTrack(0,0); reaper.TrackFX_AddByName(t,\"$FX\",false,-1); reaper.TrackFX_Show(t,0,3)" >/dev/null
sleep 3
w=$(for x in $(xdotool search --onlyvisible --name "$NAME.*Track 1"); do xprop -id "$x" WM_CLASS | grep -q '"REAPER"' && echo "$x"; done | tail -1)
[ -n "$w" ] || { log "no FX window"; pkill -x reaper; exit 1; }
read -r OX OY EW EH < <(xwininfo -id "$w" -tree | awk '/^ +0x[0-9a-f]+ /{ split($(NF-1),g,"[x+]"); split($NF,a,"+"); if (g[1]*g[2] > best) { best=g[1]*g[2]; r=a[2]" "a[3]" "g[1]" "g[2] } } END { print r }')
EDITOR="${EW}x${EH}+${OX}+${OY}"
log "editor $EDITOR, mode $MODE, param $PARAM"
case "$MODE" in
  lua) log "automation armed: $("$HERE/rpr.sh" 'local t0 = reaper.time_precise(); local n = 0
local function tick()
  local dt = reaper.time_precise() - t0
  if dt > 8 then return end
  if dt > 0.5 and math.floor(dt * 4) > n then
    n = math.floor(dt * 4)
    reaper.TrackFX_SetParamNormalized(reaper.GetTrack(0,0), 0, '"$PARAM"', (n % 8) / 8)
    local f = io.open("/tmp/t042-automation.log", "a"); f:write(string.format("%.2f set %d\n", dt, n % 8)); f:close()
  end
  reaper.defer(tick)
end
reaper.defer(tick); out("yes")')" ;;
  env) log "envelope: $("$HERE/rpr.sh" 'local t = reaper.GetTrack(0,0); local e = reaper.GetFXEnvelope(t, 0, '"$PARAM"', true)
for i = 0, 15 do reaper.InsertEnvelopePoint(e, i, (i % 2 == 0) and 0 or 1, 0, 0, false, true) end
reaper.Envelope_SortPoints(e); reaper.GetSetEnvelopeInfo_String(e, "ACTIVE", "1", true)
reaper.GetSetProjectInfo(0, "PROJECT_SRATE", 0, false); reaper.OnPlayButton(); out(reaper.CountEnvelopePoints(e))')"
       sleep 1 ;;
esac
"$HERE/rpr.sh" 'local t0 = reaper.time_precise(); local n = 0; local sec = 0
local function tick()
  n = n + 1
  local s = math.floor(reaper.time_precise() - t0)
  if s > sec then
    local f = io.open("/tmp/t042-defer.log", "a"); f:write(string.format("%d %d\n", sec, n)); f:close()
    sec = s; n = 0
  end
  if s < 12 then reaper.defer(tick) end
end
reaper.defer(tick); out("ok")' >/dev/null
menus() { echo "$(xwininfo -root -children | grep -c '"menu"') focus='$(xdotool getwindowfocus getwindowname 2>/dev/null)'"; }
log "menus before: $(menus)"
import -window root "$OUT/f00-before.png"
xdotool mousemove $((OX + X)) $((OY + Y)) mousedown 3; sleep 0.15; xdotool mouseup 3; sleep 1
import -window root "$OUT/f01-menu.png"; log "t+1s menus: $(menus)"
sleep 1
import -window root "$OUT/f02-menu-1s-later.png"; log "t+2s menus: $(menus)"
sleep 2
import -window root "$OUT/f03-menu-3s-later.png"; log "t+4s menus: $(menus)"
log "editor pixels changed f01->f02: $(compare -metric AE -crop "$EDITOR" "$OUT/f01-menu.png" "$OUT/f02-menu-1s-later.png" null: 2>&1)"
log "editor pixels changed f02->f03: $(compare -metric AE -crop "$EDITOR" "$OUT/f02-menu-1s-later.png" "$OUT/f03-menu-3s-later.png" null: 2>&1)"
xdotool key Escape; sleep 1
import -window root "$OUT/f04-after-escape.png"; log "after Escape menus: $(menus)"
[ -f /tmp/t042-automation.log ] && cp /tmp/t042-automation.log "$OUT/automation.log"
cp /tmp/t042-defer.log "$OUT/defer-per-second.log" 2>/dev/null
log "defer callbacks per second (second 0 = right-click - 0.x s; the menu is open in seconds 1-4): $(awk '{ printf "%s ", $2 }' "$OUT/defer-per-second.log" 2>/dev/null)"
if kill -0 "$RPID" 2>/dev/null; then log "REAPER alive"; else log "REAPER DEAD"; fi
cat /tmp/asan.* > "$OUT/asan.log" 2>/dev/null && log "ASan: $(grep -m1 -oE 'ERROR: AddressSanitizer: [a-zA-Z-]+' "$OUT/asan.log")"
[ -n "${KEEP:-}" ] || { pkill -x reaper; sleep 1; }
true

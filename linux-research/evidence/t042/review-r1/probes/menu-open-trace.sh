#!/usr/bin/env bash
# Under whatever load is running: right-click (held HOLD s) in the editor N times and poll the menu count every ~20 ms
# for 1.2 s after the press, to see whether a missed menu never maps or maps and closes again.
# Usage: menu-open-trace.sh <out> "<VST3: Name>" <plugin> <x> <y> <n>
set -uo pipefail
OUT="$1"; FX="$2"; PLUG="$3"; X="$4"; Y="$5"; N="$6"; NAME="${FX#*: }"
HERE=/Volumes/Storage/code/IPlug2-T-042/linux-research/scripts
mkdir -p "$OUT"; R="$OUT/RESULT.txt"; : > "$R"
log() { echo "$*" | tee -a "$R"; }
"$HERE/reaper-up.sh" "$PLUG" > "$OUT/reaper-up.txt" 2>&1
"$HERE/rpr.sh" "reaper.InsertTrackAtIndex(0,true); local t=reaper.GetTrack(0,0); reaper.TrackFX_AddByName(t,\"$FX\",false,-1); reaper.TrackFX_Show(t,0,3)" >/dev/null
sleep 3
w=$(for x in $(xdotool search --onlyvisible --name "$NAME.*Track 1"); do xprop -id "$x" WM_CLASS | grep -q '"REAPER"' && echo "$x"; done | tail -1)
read -r OX OY < <(xwininfo -id "$w" -tree | awk '/^ +0x[0-9a-f]+ /{ split($(NF-1),g,"[x+]"); split($NF,a,"+"); if (g[1]*g[2] > best) { best=g[1]*g[2]; r=a[2]" "a[3] } } END { print r }')
"$HERE/rpr.sh" 'local t = reaper.GetTrack(0,0); local e = reaper.GetFXEnvelope(t, 0, 0, true)
for i = 0, 60 do reaper.InsertEnvelopePoint(e, i, (i % 2 == 0) and 0 or 1, 0, 0, false, true) end
reaper.Envelope_SortPoints(e); reaper.OnPlayButton(); out("ok")' >/dev/null
for i in $(seq "$N"); do
  xdotool mousemove $((OX + X)) $((OY + Y)) mousedown 3; t0=$(date +%s%N); (sleep "${HOLD:-0.15}"; xdotool mouseup 3) &
  trace=""
  while [ $(( ($(date +%s%N) - t0) / 1000000 )) -lt 1200 ]; do
    trace="$trace $(( ($(date +%s%N) - t0) / 1000000 )):$(xwininfo -root -children | grep -c "\"menu\"")$(xdotool getwindowfocus getwindowname 2>/dev/null | cut -c1-6 | tr -d " ")"
  done
  wait
  log "round $i:$(echo "$trace" | awk '{ prev=""; for (k=1;k<=NF;k++) { split($k,a,":"); if (a[2]!=prev) { printf " %sms=%s", a[1], a[2]; prev=a[2] } } }')"
  xdotool key Escape; sleep 0.8
  [ -z "$(xdotool search --onlyvisible --name "$NAME.*Track 1" 2>/dev/null)" ] && { log "fx window gone"; break; }
done
pkill -x reaper; sleep 1; true

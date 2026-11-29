#!/usr/bin/env bash
# Laptop finding 4: REAPER's FX-chain "spls" readout while a plug-in's oversampling factor changes, next to a JSFX
# that reports a fixed small PDC. Runs INSIDE the GUI container. Usage: latency-readout.sh <out> <plugin> "<FX name>" <OS param name>
set -uo pipefail
OUT="$1"; PLUG="$2"; FX="$3"; PNAME="$4"
HERE="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$OUT"; R="$OUT/RESULT.txt"; : > "$R"
log() { echo "$*" | tee -a "$R"; }
"$HERE/reaper-up.sh" "$PLUG" > "$OUT/reaper-up.txt" 2>&1
mkdir -p /tmp/rhome/.config/REAPER/Effects
printf 'desc:pdc7 (reports 7 samples)\n@init\npdc_delay=7;\npdc_bot_ch=0;\npdc_top_ch=2;\n@sample\n' > /tmp/rhome/.config/REAPER/Effects/pdc7.jsfx
Q='local function q(t,k) local ok,v=reaper.TrackFX_GetNamedConfigParm(t,0,k) return ok and v or "-" end
local function rep(tag) for i=0,1 do local t=reaper.GetTrack(0,i) out(tag, "track"..(i+1), "pdc_actual="..q(t,"chain_pdc_actual"), "pdc_reporting="..q(t,"chain_pdc_reporting")) end end'
log "$("$HERE/rpr.sh" "reaper.InsertTrackAtIndex(0,true); reaper.InsertTrackAtIndex(1,true)
local t=reaper.GetTrack(0,0); reaper.TrackFX_AddByName(t,\"$FX\",false,-1)
local j=reaper.GetTrack(0,1); out('jsfx idx', reaper.TrackFX_AddByName(j,'JS:pdc7',false,-1))
local p=-1; for i=0,reaper.TrackFX_GetNumParams(t,0)-1 do local _,n=reaper.TrackFX_GetParamName(t,0,i) if n:lower():find(\"$PNAME\") then p=i out('param',i,n) end end
reaper.SetExtState('f4','p',tostring(p),false)
reaper.TrackFX_Show(t,0,1); reaper.TrackFX_Show(j,0,1)")"
sleep 3
OS=$("$HERE/rpr.sh" 'out(reaper.GetExtState("f4","p"))')
log "$("$HERE/rpr.sh" "$Q rep('start')")"
import -window root "$OUT/s00-start.png"
n=1
for v in 0.25 0.5 1.0 0.0 0.25 0.0; do
  log "$("$HERE/rpr.sh" "$Q local t=reaper.GetTrack(0,0); reaper.TrackFX_SetParamNormalized(t,0,$OS,$v); local _,f=reaper.TrackFX_GetFormattedParamValue(t,0,$OS); out('set', $v, f)")"
  sleep 2
  log "$("$HERE/rpr.sh" "$Q rep('after-set')")"
  import -window root "$OUT/s0$n-set-$v.png"
  "$HERE/rpr.sh" 'reaper.OnPlayButton()' >/dev/null; sleep 2
  log "$("$HERE/rpr.sh" "$Q rep('playing')")"
  import -window root "$OUT/s0$n-play-$v.png"
  "$HERE/rpr.sh" 'reaper.OnStopButton()' >/dev/null; sleep 1
  n=$((n+1))
done
pkill -x reaper
true

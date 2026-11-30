#!/usr/bin/env bash
# Opens and closes REAPER's VST3 parameter menu under CPU load (LOAD busy loops in the container, default 8), alternating two builds
# of a plug-in, with menu-escape-loop.sh (10 rounds per run, an envelope on <param>). Run from the HOST.
# Usage: load-escape-compare.sh <container> <outdir> <runs> "<VST3: Name>" <x> <y> <param> <label>=<plugin.vst3>...
# e.g. load-escape-compare.sh t042 evidence/t042/load-r2 3 "VST3: IPlugControls" 322 232 0 \
#        before=build/t042-ctl-before/out/IPlugControls.vst3 after=build/t042-ctl/out/IPlugControls.vst3
# (T-042's "repeating" variant was this branch with HostGLibTimeout::OnTimeout returning TRUE instead of re-arming.)
set -uo pipefail
CTR="$1"; OUT="$2"; RUNS="$3"; FX="$4"; X="$5"; Y="$6"; PARAM="$7"; shift 7
HERE="$(cd "$(dirname "$0")/../.." && pwd)"
"$HERE/gx.sh" "$CTR" bash -c "for i in \$(seq ${LOAD:-8}); do (timeout 3000 sh -c 'while :; do :; done' &); done; true"
for run in $(seq "$RUNS"); do
  for build in "$@"; do
    label="${build%%=*}"; plug="${build#*=}"
    "$HERE/gx.sh" "$CTR" scripts/probe/t042/menu-escape-loop.sh "$OUT/$label-$run" "$FX" "$plug" "$X" "$Y" 10 env "$PARAM" \
      | grep -E "opened" | sed "s/^/$label $run: /"
  done
done | tee "$OUT/summary.txt"
"$HERE/gx.sh" "$CTR" bash -c 'pkill -f "while :; do"; true'

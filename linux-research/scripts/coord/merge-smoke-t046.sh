#!/usr/bin/env bash
# Coordinator smoke after merging T-046 (corner resizer's optional scale readout) into hvoya-linux: readout
# grabs before/during/after a corner drag (Gneiss VST3, Sand VST3, readout enabled in temporary plug-in copies),
# T-043 corner drag on IPlugEffect CLAP (readout off: the stock corner unchanged), IPlugControls P3b CLAP + VST3.
set -o pipefail
L=/Volumes/Storage/code/IPlug2-linux; cd $L/linux-research
E=evidence/merge-smoke; B=build/m046
G=${GNEISS:-/Volumes/Storage/code/hvoya/Gneiss-t046}; S=${SAND:-/Volumes/Storage/code/hvoya/Sand-t046}
[ -e $B-ex/out/IPlugControls.vst3 ] || scripts/dock.sh -- scripts/build-cmake.sh .. $B-ex IPlugEffect-clap IPlugControls-clap IPlugControls-vst3 2>&1 | grep -E ' error|RESULT|FAILED'
[ -e $B-Gneiss/out/Gneiss.vst3 ] || DOCK_MOUNTS="$G /Volumes/Storage/code/hvoya/Gneiss/.git:ro" DOCK_ENV="EXTRA_CMAKE_ARGS=-DIPLUG2_DIR=$L" scripts/dock.sh -- scripts/build-cmake.sh $G $B-Gneiss Gneiss-vst3 2>&1 | grep -E ' error|RESULT|FAILED'
[ -e $B-sand/out/Sand.vst3 ] || scripts/sand-build.sh $S $B-sand release Sand-vst3 2>&1 | grep -E " error|RESULT|FAILED"
for so in $B-ex/out/IPlugControls.vst3 $B-Gneiss/out/Gneiss.vst3 $B-sand/out/Sand.vst3; do
  [ -n "$(find $so -name '*.so' 2>/dev/null)" ] || { echo "MISSING build: $so"; exit 1; }
done
scripts/gui-up.sh m046 >/dev/null
t() { perl -e 'alarm 240; exec @ARGV' "$@"; }
k() { docker exec m046 pkill -x reaper; sleep 1; }
t scripts/gx.sh m046 scripts/probe/t046/readout.sh $E/t046m-readout-gneiss "VST3: Gneiss" $B-Gneiss/out/Gneiss.vst3; k; echo "== readout Gneiss: $(tr '\n' ' ' < $E/t046m-readout-gneiss/geometry.txt)"
t scripts/gx.sh m046 scripts/probe/t046/readout.sh $E/t046m-readout-sand "VST3: Sand" $B-sand/out/Sand.vst3; k; echo "== readout Sand: $(tr '\n' ' ' < $E/t046m-readout-sand/geometry.txt)"
t scripts/gx.sh m046 scripts/probe/t043/blink.sh $E/t046m-blink-effect-clap "CLAP: IPlugEffect" $B-ex/out/IPlugEffect.clap corner | tail -1; k; echo "== corner IPlugEffect (T-043)"
for f in clap vst3; do
  GUI=m046 t scripts/run-gui-test.sh $B-ex/out/IPlugControls.$f $E/t046m-controls-$f scripts/steps/iplugcontrols-p3b.txt m046 2>&1 | grep -E "xact\] FAIL|RESULT|FAIL:" | tail -3; echo "== controls p3b $f"; k
done
docker rm -f m046 >/dev/null; echo ALL-DONE

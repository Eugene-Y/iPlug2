#!/usr/bin/env bash
# Coordinator smoke for T-047 (fractional pen with pixel-snapped glyphs; quarter-turned text on the pixel grid):
# IPlugControls P3b CLAP + VST3 (text entry, menus, captions), T-043 corner drag, ASan Sand editor open/close,
# Gneiss steps VST3. L = the iPlug2 tree under test (hvoya-linux after the merge, or the task worktree before it).
set -o pipefail
L=${L:-/Volumes/Storage/code/IPlug2-linux}; cd $L/linux-research
E=evidence/merge-smoke; B=build/m047
[ -e $B-ex/out/IPlugControls.vst3 ] || scripts/dock.sh -- scripts/build-cmake.sh .. $B-ex IPlugEffect-clap IPlugControls-clap IPlugControls-vst3 2>&1 | grep -E ' error|RESULT|FAILED'
T=/Volumes/Storage/code/hvoya/Gneiss-linux
[ -e $B-Gneiss/out/Gneiss.vst3 ] || DOCK_MOUNTS="$T /Volumes/Storage/code/hvoya/Gneiss/.git:ro" DOCK_ENV="EXTRA_CMAKE_ARGS=-DIPLUG2_DIR=$L" scripts/dock.sh -- scripts/build-cmake.sh $T $B-Gneiss Gneiss-vst3 2>&1 | grep -E ' error|RESULT|FAILED'
[ -e $B-asan/out/Sand.vst3 ] || IPLUG2_DIR=$L scripts/sand-build.sh /Volumes/Storage/code/hvoya/Sand-linux $B-asan asan Sand-vst3 2>&1 | grep -E " error|RESULT|FAILED"
for so in $B-ex/out/IPlugControls.vst3 $B-Gneiss/out/Gneiss.vst3 $B-asan/out/Sand.vst3; do
  [ -n "$(find $so -name '*.so' 2>/dev/null)" ] || { echo "MISSING build: $so"; exit 1; }
done
scripts/gui-up.sh m047 >/dev/null
t() { perl -e 'alarm 300; exec @ARGV' "$@"; }
k() { docker exec m047 pkill -x reaper; sleep 1; }
t scripts/gx.sh m047 env ASAN=1 scripts/probe/t040/defer-close.sh $E/t047m-defer-close "VST3: Sand" $B-asan/out/Sand.vst3 255 94; k; echo "== defer-close ASan Sand (T-040)"
t scripts/gx.sh m047 scripts/probe/t043/blink.sh $E/t047m-blink-effect-clap "CLAP: IPlugEffect" $B-ex/out/IPlugEffect.clap corner | tail -1; k; echo "== corner IPlugEffect (T-043)"
for f in clap vst3; do
  GUI=m047 t scripts/run-gui-test.sh $B-ex/out/IPlugControls.$f $E/t047m-controls-$f scripts/steps/iplugcontrols-p3b.txt m047 2>&1 | grep -E "xact\] FAIL|RESULT|FAIL:" | tail -3; echo "== controls p3b $f"; k
done
GUI=m047 t scripts/run-gui-test.sh $B-Gneiss/out/Gneiss.vst3 $E/t047m-gneiss-vst3 scripts/steps/gneiss.txt m047 2>&1 | grep -E "xact\] FAIL|RESULT|FAIL:" | tail -3; echo "== gneiss vst3"
docker rm -f m047 >/dev/null; echo ALL-DONE

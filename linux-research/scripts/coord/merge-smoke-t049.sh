#!/usr/bin/env bash
# Coordinator smoke after merging T-049 (Bitwig gets the plug-in's VST3 parameter menu, plug-in items first) into
# hvoya-linux: REAPER keeps its own menu, so the T-048 checks apply as they are: T-042 menu freeze and Escape loops
# (Sand, IPlugControls VST3), T-040 defer-close with ASan Sand, IPlugControls P3b CLAP + VST3, Gneiss steps VST3.
# L = the iPlug2 tree under test (hvoya-linux after the merge, or the task worktree before it).
set -o pipefail
L=${L:-/Volumes/Storage/code/IPlug2-linux}; cd $L/linux-research
E=evidence/merge-smoke; B=build/m049
[ -e $B-ex/out/IPlugControls.vst3 ] || scripts/dock.sh -- scripts/build-cmake.sh .. $B-ex IPlugControls-clap IPlugControls-vst3 2>&1 | grep -E ' error|RESULT|FAILED'
T=/Volumes/Storage/code/hvoya/Gneiss-linux
[ -e $B-Gneiss/out/Gneiss.vst3 ] || DOCK_MOUNTS="$T /Volumes/Storage/code/hvoya/Gneiss/.git:ro" DOCK_ENV="EXTRA_CMAKE_ARGS=-DIPLUG2_DIR=$L" scripts/dock.sh -- scripts/build-cmake.sh $T $B-Gneiss Gneiss-vst3 2>&1 | grep -E ' error|RESULT|FAILED'
[ -e $B-sand/out/Sand.vst3 ] || IPLUG2_DIR=$L scripts/sand-build.sh /Volumes/Storage/code/hvoya/Sand-linux $B-sand release Sand-vst3 2>&1 | grep -E " error|RESULT|FAILED"
[ -e $B-asan/out/Sand.vst3 ] || IPLUG2_DIR=$L scripts/sand-build.sh /Volumes/Storage/code/hvoya/Sand-linux $B-asan asan Sand-vst3 2>&1 | grep -E " error|RESULT|FAILED"
for so in $B-ex/out/IPlugControls.vst3 $B-Gneiss/out/Gneiss.vst3 $B-sand/out/Sand.vst3 $B-asan/out/Sand.vst3; do
  [ -n "$(find $so -name '*.so' 2>/dev/null)" ] || { echo "MISSING build: $so"; exit 1; }
done
scripts/gui-up.sh m049 >/dev/null
t() { perl -e 'alarm 300; exec @ARGV' "$@"; }
k() { docker exec m049 pkill -x reaper; sleep 1; }
t scripts/gx.sh m049 scripts/probe/t042/menu-freeze.sh $E/t049m-freeze-sand-env-p1 "VST3: Sand" $B-sand/out/Sand.vst3 257 92 env 1 | grep -E "changed|menus"; k; echo "== freeze Sand env"
t scripts/gx.sh m049 scripts/probe/t042/menu-freeze.sh $E/t049m-freeze-ctl-env "VST3: IPlugControls" $B-ex/out/IPlugControls.vst3 322 232 env 0 | grep -E "changed|menus"; k; echo "== freeze IPlugControls env"
t scripts/gx.sh m049 scripts/probe/t042/menu-escape-loop.sh $E/t049m-escape-sand "VST3: Sand" $B-sand/out/Sand.vst3 257 92 15 env 0 | tail -1; k; echo "== escape loop Sand"
t scripts/gx.sh m049 env ASAN=1 scripts/probe/t040/defer-close.sh $E/t049m-defer-close "VST3: Sand" $B-asan/out/Sand.vst3 255 94; k; echo "== defer-close ASan Sand (T-040)"
t scripts/gx.sh m049 scripts/probe/t048/menu.sh $E/t049m-menu-sand "VST3: Sand" $B-sand/out/Sand.vst3 257 92; k; echo "== REAPER's own menu with Sand's items (grab)"
for f in clap vst3; do
  GUI=m049 t scripts/run-gui-test.sh $B-ex/out/IPlugControls.$f $E/t049m-controls-$f scripts/steps/iplugcontrols-p3b.txt m049 2>&1 | grep -E "xact\] FAIL|RESULT|FAIL:" | tail -3; echo "== controls p3b $f"; k
done
GUI=m049 t scripts/run-gui-test.sh $B-Gneiss/out/Gneiss.vst3 $E/t049m-gneiss-vst3 scripts/steps/gneiss.txt m049 2>&1 | grep -E "xact\] FAIL|RESULT|FAIL:" | tail -3; echo "== gneiss vst3"
docker rm -f m049 >/dev/null; echo ALL-DONE

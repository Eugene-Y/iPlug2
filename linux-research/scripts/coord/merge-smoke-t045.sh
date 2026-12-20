#!/usr/bin/env bash
# Coordinator smoke after merging T-045 (NanoVG text on whole device pixels; FreeType text on Linux) into
# hvoya-linux: NEEDED lists, editor shots at open size and after a corner drag (Gneiss VST3, Sand VST3),
# ASan Sand editor open/close (fontstash FreeType contexts), corner drag, IPlugControls P3b CLAP + VST3, Gneiss steps.
L=/Volumes/Storage/code/IPlug2-linux; cd $L/linux-research
E=evidence/merge-smoke; B=build/m045
[ -e $B-ex/out/IPlugControls.vst3 ] || scripts/dock.sh -- scripts/build-cmake.sh .. $B-ex IPlugEffect-clap IPlugControls-clap IPlugControls-vst3 2>&1 | grep -E ' error|RESULT|FAILED'
T=/Volumes/Storage/code/hvoya/Gneiss-linux
[ -e $B-Gneiss/out/Gneiss.vst3 ] || DOCK_MOUNTS="$T /Volumes/Storage/code/hvoya/Gneiss/.git:ro" DOCK_ENV="EXTRA_CMAKE_ARGS=-DIPLUG2_DIR=$L" scripts/dock.sh -- scripts/build-cmake.sh $T $B-Gneiss Gneiss-vst3 2>&1 | grep -E ' error|RESULT|FAILED'
[ -e $B-sand/out/Sand.vst3 ] || scripts/sand-build.sh /Volumes/Storage/code/hvoya/Sand-linux $B-sand release Sand-vst3 2>&1 | grep -E " error|RESULT|FAILED"
[ -e $B-asan/out/Sand.vst3 ] || scripts/sand-build.sh /Volumes/Storage/code/hvoya/Sand-linux $B-asan asan Sand-vst3 2>&1 | grep -E " error|RESULT|FAILED"
ls $B-ex/out $B-Gneiss/out $B-sand/out $B-asan/out
scripts/gui-up.sh m045 >/dev/null
k() { docker exec m045 pkill -x reaper; sleep 1; }
for so in $(cd $L/linux-research && find $B-ex/out/IPlugControls.vst3 $B-Gneiss/out/Gneiss.vst3 $B-sand/out/Sand.vst3 -name '*.so'); do
  echo "== NEEDED $(basename $so): $(docker exec -w $L/linux-research m045 sh -c "readelf -d $so | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p' | tr '\n' ' '")"
done
scripts/gx.sh m045 scripts/probe/t045/shots.sh $E/t045m-shots-gneiss "VST3: Gneiss" $B-Gneiss/out/Gneiss.vst3; k; echo "== shots Gneiss: $(cat $E/t045m-shots-gneiss/geometry.txt | tr '\n' ' ')"
scripts/gx.sh m045 scripts/probe/t045/shots.sh $E/t045m-shots-sand "VST3: Sand" $B-sand/out/Sand.vst3; k; echo "== shots Sand: $(cat $E/t045m-shots-sand/geometry.txt | tr '\n' ' ')"
scripts/gx.sh m045 env ASAN=1 scripts/probe/t040/defer-close.sh $E/t045m-defer-close "VST3: Sand" $B-asan/out/Sand.vst3 255 94; k; echo "== defer-close ASan Sand (T-040)"
scripts/gx.sh m045 scripts/probe/t043/blink.sh $E/t045m-blink-gneiss-vst3 "VST3: Gneiss" $B-Gneiss/out/Gneiss.vst3 corner | tail -1; k; echo "== corner Gneiss (T-043)"
for f in clap vst3; do
  GUI=m045 scripts/run-gui-test.sh $B-ex/out/IPlugControls.$f $E/t045m-controls-$f scripts/steps/iplugcontrols-p3b.txt m045 2>&1 | grep -E "xact\] FAIL|RESULT|FAIL:" | tail -3; echo "== controls p3b $f"; k
done
GUI=m045 scripts/run-gui-test.sh $B-Gneiss/out/Gneiss.vst3 $E/t045m-gneiss-vst3 scripts/steps/gneiss.txt m045 2>&1 | grep -E "xact\] FAIL|RESULT|FAIL:" | tail -3; echo "== gneiss vst3"
docker rm -f m045 >/dev/null; echo ALL-DONE

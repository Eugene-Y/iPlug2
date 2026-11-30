#!/usr/bin/env bash
# Coordinator smoke after merging T-043 (no X background on the editor window) into hvoya-linux:
# black grabs during a corner drag (IPlugEffect CLAP, Gneiss VST3), IPlugControls P3b CLAP + VST3, Gneiss steps VST3.
L=/Volumes/Storage/code/IPlug2-linux; cd $L/linux-research
E=evidence/merge-smoke; B=build/m043
[ -e $B-ex/out/IPlugControls.vst3 ] || scripts/dock.sh -- scripts/build-cmake.sh .. $B-ex IPlugEffect-clap IPlugControls-clap IPlugControls-vst3 2>&1 | grep -E ' error|RESULT|FAILED'
T=/Volumes/Storage/code/hvoya/Gneiss-linux
[ -e $B-Gneiss/out/Gneiss.vst3 ] || DOCK_MOUNTS="$T /Volumes/Storage/code/hvoya/Gneiss/.git:ro" DOCK_ENV="EXTRA_CMAKE_ARGS=-DIPLUG2_DIR=$L" scripts/dock.sh -- scripts/build-cmake.sh $T $B-Gneiss Gneiss-vst3 2>&1 | grep -E ' error|RESULT|FAILED'
ls $B-ex/out $B-Gneiss/out
scripts/gui-up.sh m043 >/dev/null
scripts/gx.sh m043 scripts/probe/t043/blink.sh $E/t043m-effect-clap-corner "CLAP: IPlugEffect" $B-ex/out/IPlugEffect.clap corner; docker exec m043 pkill -x reaper
echo "== corner IPlugEffect CLAP: $(cat $E/t043m-effect-clap-corner/summary.txt)"
scripts/gx.sh m043 scripts/probe/t043/blink.sh $E/t043m-gneiss-vst3-corner "VST3: Gneiss" $B-Gneiss/out/Gneiss.vst3 corner; docker exec m043 pkill -x reaper
echo "== corner Gneiss VST3: $(cat $E/t043m-gneiss-vst3-corner/summary.txt)"
for f in clap vst3; do
  GUI=m043 scripts/run-gui-test.sh $B-ex/out/IPlugControls.$f $E/t043m-controls-$f scripts/steps/iplugcontrols-p3b.txt m043 2>&1 | grep -E "xact\] FAIL|RESULT" | tail -2; echo "== controls p3b $f"; docker exec m043 pkill -x reaper
done
GUI=m043 scripts/run-gui-test.sh $B-Gneiss/out/Gneiss.vst3 $E/t043m-gneiss-vst3 scripts/steps/gneiss.txt m043 2>&1 | grep -E "xact\] FAIL|RESULT" | tail -2; echo "== gneiss vst3"
docker rm -f m043 >/dev/null; echo ALL-DONE

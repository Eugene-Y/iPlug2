#!/usr/bin/env bash
# Coordinator smoke after merging T-042 (editor keeps drawing inside a host's nested menu loop) into hvoya-linux,
# which already holds T-043: menu freeze and Escape loops (Sand, IPlugControls VST3), T-040's defer-close with ASan
# Sand, T-043's corner drag, IPlugControls P3b CLAP + VST3.
# Sand automates its parameter 1: the menu covers parameter 0's knob, so its pixels cannot change.
L=/Volumes/Storage/code/IPlug2-linux; cd $L/linux-research
E=evidence/merge-smoke; B=build/m042
[ -e $B-sand/out/Sand.vst3 ] || scripts/sand-build.sh /Volumes/Storage/code/hvoya/Sand-linux $B-sand release Sand-vst3 2>&1 | grep -E " error|RESULT|FAILED"
[ -e $B-asan/out/Sand.vst3 ] || scripts/sand-build.sh /Volumes/Storage/code/hvoya/Sand-linux $B-asan asan Sand-vst3 2>&1 | grep -E " error|RESULT|FAILED"
[ -e $B-ex/out/IPlugControls.vst3 ] || scripts/dock.sh -- scripts/build-cmake.sh .. $B-ex IPlugEffect-clap IPlugControls-clap IPlugControls-vst3 2>&1 | grep -E ' error|RESULT|FAILED'
ls $B-sand/out $B-asan/out $B-ex/out
scripts/gui-up.sh m042 >/dev/null
k() { docker exec m042 pkill -x reaper; sleep 1; }
scripts/gx.sh m042 scripts/probe/t042/menu-freeze.sh $E/t042m-freeze-sand-env-p1 "VST3: Sand" $B-sand/out/Sand.vst3 257 92 env 1 | grep -E "changed|menus"; k; echo "== freeze Sand env"
scripts/gx.sh m042 scripts/probe/t042/menu-freeze.sh $E/t042m-freeze-ctl-env "VST3: IPlugControls" $B-ex/out/IPlugControls.vst3 322 232 env 0 | grep -E "changed|menus"; k; echo "== freeze IPlugControls env"
scripts/gx.sh m042 scripts/probe/t042/menu-escape-loop.sh $E/t042m-escape-sand "VST3: Sand" $B-sand/out/Sand.vst3 257 92 15 env 0 | tail -1; k; echo "== escape loop Sand"
scripts/gx.sh m042 scripts/probe/t042/menu-escape-loop.sh $E/t042m-escape-ctl "VST3: IPlugControls" $B-ex/out/IPlugControls.vst3 322 232 15 env 0 | tail -1; k; echo "== escape loop IPlugControls"
scripts/gx.sh m042 env ASAN=1 scripts/probe/t040/defer-close.sh $E/t042m-defer-close "VST3: Sand" $B-asan/out/Sand.vst3 255 94; k; echo "== defer-close (T-040)"
scripts/gx.sh m042 scripts/probe/t043/blink.sh $E/t042m-blink-effect-clap "CLAP: IPlugEffect" $B-ex/out/IPlugEffect.clap corner | tail -1; k; echo "== corner (T-043)"
for f in clap vst3; do
  GUI=m042 scripts/run-gui-test.sh $B-ex/out/IPlugControls.$f $E/t042m-controls-$f scripts/steps/iplugcontrols-p3b.txt m042 2>&1 | grep -E "xact\] FAIL|RESULT|FAIL:" | tail -3; echo "== controls p3b $f"; k
done
docker rm -f m042 >/dev/null; echo ALL-DONE

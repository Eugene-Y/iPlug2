#!/usr/bin/env bash
# Coordinator smoke after merging T-040 and T-041 into hvoya-linux.
cd /Volumes/Storage/code/IPlug2-linux/linux-research
E=evidence/merge-smoke; B=build/m040
[ -e $B-sand/out/Sand.vst3 ] || scripts/sand-build.sh /Volumes/Storage/code/hvoya/Sand-linux $B-sand asan Sand-vst3 2>&1 | grep -E " error|RESULT|FAILED"
[ -x $B-apps/out/IPlugInstrument ] || scripts/dock.sh -- scripts/build-cmake.sh .. $B-apps IPlugEffect-app IPlugInstrument-app 2>&1 | grep -E " error|RESULT|FAILED"
ls $B-sand/out $B-apps/out
scripts/gui-up.sh m040 >/dev/null
scripts/gx.sh m040 env ASAN=1 scripts/probe/t040/defer-close.sh $E/t040m-defer-close "VST3: Sand" $B-sand/out/Sand.vst3 255 94
echo "== defer-close (T-040)"
scripts/gx.sh m040 bash -c "(jackd --no-realtime -d dummy -r 48000 -p 256 >/tmp/jackd.log 2>&1 &); sleep 1.5; timeout 400 scripts/app-jack-midi-test.sh $E/t041m-jack-midi $B-apps/out/IPlugInstrument; pkill -x jackd" 2>&1 | grep -E "FAIL|RESULT" | tail -5
echo "== jack-midi (T-041)"
scripts/gx.sh m040 scripts/probe/t041/no-libjack.sh $E/t041m-no-libjack $PWD/$B-apps/out/IPlugEffect $PWD/$B-apps/out/IPlugInstrument
echo "== no-libjack (T-041)"
docker rm -f m040 >/dev/null; rm -rf $B-sand $B-apps; echo ALL-DONE

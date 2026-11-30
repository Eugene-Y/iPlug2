#!/usr/bin/env bash
# T-044: change GNOME's desktop scale while REAPER runs with an editor open. Records what REAPER tells the plug-in
# (gdb on the iPlug entry points: CLAP set_scale / VST3 setContentScaleFactor reach IGEditorDelegate::SetScreenScale,
# every ConfigureNotify of the editor's window and of its parent), screenshots and window trees per phase, then the
# same after closing and reopening the FX window. Puts the scale back afterwards, also on failure.
# aarch64 only (gdb reads the arguments from aarch64 registers): the VM and the Docker image.
# Runs on the VM inside the GNOME session:
#   vm-run.sh probe/t044/scale-change.sh <out> "<FX>" <plugin|-> <from> <to> [<Mutter mode id>]
#   FX: e.g. "CLAP: IPlugEffect", "VST3: Gneiss", "ReaEQ" (REAPER's own, for comparison; plugin -)
#   from, to: desktop scales. With a mode id (e.g. 1920x1080@60.000) the scale is the monitor's, set through Mutter's
#   DisplayConfig as GNOME Settings > Displays > Scale does (the VM's own 1368x863 mode offers only 1); without one,
#   gsettings' scaling-factor (which gsd-xsettings ignores on a mode that offers only 1). In Docker, give the mode
#   "xsettings": the scale goes to xsettings-mgr (built and started here), a stand-in for gsd-xsettings.
# ⚠ VM (virgl): a Mutter scale change followed by editor reopens wedged the guest's virtio-gpu (Xorg in D state in
#   virtio_gpu_queue_ctrl_sgs, 2026-11-30), not recovered by xrandr or killing REAPER. Prefer the Docker mode.
# Writes calls.txt (timestamped gdb hits and PHASE lines merged), <phase>.png (screen), <phase>-fx.png (the FX
# window), <phase>-tree.txt (xwininfo -tree of the FX window), desktop.txt.
set -uo pipefail
OUT="$1"; FX="$2"; PLUG="$3"; FROM="$4"; TO="$5"; MODE="${6:-}"
HERE="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$OUT"; rm -f "$OUT"/*.png "$OUT"/*-tree.txt
IFACE=org.gnome.desktop.interface
MUTTER="python3 $HERE/vm/probe/mutter-scale.py"
XSM=; XSM_FILE=/tmp/t044-scale
if [ "$MODE" = xsettings ]; then
  gcc -O1 -o /tmp/xsettings-mgr "$HERE/probe/t044/xsettings-mgr.c" -lX11 || exit 2
  echo "$FROM" > $XSM_FILE; /tmp/xsettings-mgr $XSM_FILE > "$OUT/xsettings.log" 2>&1 & XSM=$!
  sleep 1
else
  OLD_SF=$(gsettings get $IFACE scaling-factor | awk '{print $NF}')
  OLD_MODE=$(timeout 20 $MUTTER --state | sed -n "s/^modes: \[('[^']*', '\([^']*\)'.*/\1/p")
  OLD_SCALE=$(timeout 20 $MUTTER --state | sed -n 's/^logical monitors[^[]*\[(0, 0, \([0-9.]*\)).*/\1/p')
fi
RPID=; GDB=
setscale() { # <scale>
  case "$MODE" in
    xsettings) echo "$1" > $XSM_FILE; sleep 0.5;;
    "") gsettings set $IFACE scaling-factor "$1";;
    *) timeout 40 $MUTTER "$1" "$MODE";;
  esac
}
restore() {
  [ -n "$XSM" ] && kill "$XSM"
  [ "$MODE" = xsettings ] || gsettings set $IFACE scaling-factor "$OLD_SF"
  if [ -n "$MODE" ] && [ "$MODE" != xsettings ]; then
    timeout 40 $MUTTER "${OLD_SCALE:-1}" "$OLD_MODE"; timeout 10 xrandr --output "$(xrandr | awk '/ connected/{print $1; exit}')" --auto; sleep 2
    timeout 20 $MUTTER --state | sed 's/^/restored /'
  fi
  [ -n "$GDB" ] && { sudo -n pkill -INT -f "gdb -q -batch -p $RPID" 2>/dev/null; pkill -INT -f "^sudo -n /usr/bin/gdb -q -batch -p $RPID" 2>/dev/null; wait $GDB 2>/dev/null; }
  pkill -x reaper 2>/dev/null; sleep 2
  [ "$MODE" = xsettings ] || echo "restored scaling-factor $(gsettings get $IFACE scaling-factor)"
}
trap restore EXIT
now() { date +%s.%N | cut -c1-14; }
phase() { echo "$(now) PHASE $*" >> "$OUT/phases.txt"; }
fxwin() { xdotool search --onlyvisible --name 'Track 1' 2>/dev/null | while read -r w; do
            xprop -id "$w" WM_CLASS 2>/dev/null | grep -q REAPER && echo "$w"; done | tail -1; }
snap() { # <phase name>
  local W; W=$(fxwin)
  import -window root "$OUT/$1.png"
  if [ -n "$W" ]; then
    xwininfo -id "$W" -tree > "$OUT/$1-tree.txt" 2>&1
    eval "$(xwininfo -id "$W" | awk '/Absolute upper-left X/{print "X="$4} /Absolute upper-left Y/{print "Y="$4} /Width:/{print "WW="$2} /Height:/{print "WH="$2}')"
    convert "$OUT/$1.png" -crop "${WW}x${WH}+${X}+${Y}" +repage "$OUT/$1-fx.png"
  else
    echo "no FX window" > "$OUT/$1-tree.txt"
  fi
  echo "$(now) SNAP $1 fx=${W:-none} ${WW:-?}x${WH:-?} $(xprop -root RESOURCE_MANAGER | grep -o 'Xft.dpi:.t[0-9]*' | tr -d '\\'), new $(python3 "$HERE/probe/t044/gdk-scale.py" 2>/dev/null || echo "GTK client n/a")" >> "$OUT/phases.txt"
}
show() { "$HERE/rpr.sh" "local t=reaper.GetTrack(0,0); reaper.TrackFX_Show(t,0,$1); out('show $1')" > /dev/null; }

: > "$OUT/phases.txt"; rm -f /tmp/t044-stub.log
setscale "$FROM"; sleep 3
case "$MODE" in xsettings) HOW="xsettings-mgr";; "") HOW="gsettings scaling-factor";; *) HOW="Mutter at mode $MODE";; esac
{ echo "scale $FROM -> $TO, through $HOW"; command -v xrandr >/dev/null && xrandr | head -2; xprop -root RESOURCE_MANAGER
  python3 "$HERE/probe/t044/gdk-scale.py" 2>/dev/null; [ -n "$MODE" ] && [ "$MODE" != xsettings ] && timeout 20 $MUTTER --state; } > "$OUT/desktop.txt"
if [ "$PLUG" = - ]; then "$HERE/reaper-up.sh"; else "$HERE/reaper-up.sh" "$PLUG"; fi
RPID=$(cat /tmp/reaper.pid)

CMDS="$OUT/calls.gdb"
brk() { # <symbol> <printf format> <printf args>
  printf 'break %s\ncommands\nsilent\npython gdb.write("%%.3f " %% __import__("time").time())\nprintf "%s\\n"%s\ncontinue\nend\n' "$1" "$2" "${3:+, $3}"
}
{
  echo "set pagination off"; echo "set breakpoint pending on"; echo "handle SIGPIPE nostop noprint"
  brk "'iplug::IPlugCLAP::guiSetScale(double)'" 'clap set_scale %g' '$d0'
  brk "'iplug::IPlugCLAP::guiSetSize(unsigned int, unsigned int)'" 'clap set_size %d x %d' '$w1, $w2'
  brk "'iplug::IPlugCLAP::guiShow()'" 'clap show'
  brk "'iplug::IPlugCLAP::guiDestroy()'" 'clap destroy'
  brk 'iplug::igraphics::IGEditorDelegate::UpdateEditorSizeForScreenScale' 'UpdateEditorSizeForScreenScale (CLAP gui.create / VST3 createView)'
  brk 'iplug::igraphics::IGEditorDelegate::SetScreenScale' 'host scale (IGEditorDelegate::SetScreenScale) %g' '$s0'
  brk 'iplug::igraphics::IGEditorDelegate::OnParentWindowResize' 'host resize (OnParentWindowResize) %d x %d' '$w1, $w2'
  brk 'iplug::IPlugAPIBase::EditorResizeFromUI' 'EditorResizeFromUI %d x %d, needsPlatformResize %d' '$w1, $w2, $w3'
  brk 'iplug::igraphics::linux_scale::QueryDesktopScale' 'QueryDesktopScale'
  brk 'iplug::igraphics::IGraphics::SetScreenScale' 'IGraphics::SetScreenScale %g' '$s0'
  brk 'iplug::igraphics::IGraphicsLinux::HandleConfigure' 'ConfigureNotify window 0x%lx %d x %d' '*(unsigned long*)($x1+40), *(int*)($x1+56), *(int*)($x1+60)'
  echo "continue"
} > "$CMDS"
if [ "$PLUG" != - ]; then
  timeout -s INT 300 gdb -q -batch -p "$RPID" -x "$CMDS" </dev/null > "$OUT/calls-raw.txt" 2>&1 &
  GDB=$!
  sleep 5
fi
phase "open at scale $FROM"
"$HERE/rpr.sh" "reaper.InsertTrackAtIndex(0,true); local t=reaper.GetTrack(0,0); local i=reaper.TrackFX_AddByName(t,\"$FX\",false,-1); out('add',i); reaper.TrackFX_Show(t,0,3)" > "$OUT/add.txt"
sleep 5; snap a-open
phase "desktop scale $TO"
setscale "$TO"
sleep 8; snap b-scaled
phase "close FX window"
show 2; sleep 2
phase "reopen FX window"
show 3; sleep 5; snap c-reopened
phase "desktop scale $FROM"
setscale "$FROM"
sleep 8; snap d-back
phase "close FX window"
show 2; sleep 2
phase "reopen FX window"
show 3; sleep 5; snap e-reopened
phase end
if [ -n "$GDB" ]; then
  sudo -n pkill -INT -f "gdb -q -batch -p $RPID" 2>/dev/null; pkill -INT -f "^sudo -n /usr/bin/gdb -q -batch -p $RPID" 2>/dev/null; wait $GDB 2>/dev/null; GDB=
fi
cp /tmp/reaper.log "$OUT/reaper.log" 2>/dev/null
cp /tmp/t044-stub.log "$OUT/" 2>/dev/null
grep -hE '^[0-9]{10}\.[0-9]+ ' "$OUT/calls-raw.txt" "$OUT/t044-stub.log" 2>/dev/null | cat - "$OUT/phases.txt" | sort -n > "$OUT/calls.txt"
cat "$OUT/calls.txt"

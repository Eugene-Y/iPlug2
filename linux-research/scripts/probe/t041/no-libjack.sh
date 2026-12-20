#!/usr/bin/env bash
# A desktop without libjack.so.0 (Ubuntu's default install): the standalone app must start, open its window and run its
# audio setup — once on the default driver, once with JACK and JACK MIDI ports saved in its settings (the JACK
# forwarders' fallbacks), then File > Quit. Runs INSIDE a throwaway GUI container: it removes the libjack package there.
# Usage: no-libjack.sh <out> <app binary> [more app binaries]
set -uo pipefail
OUT="$1"; shift
mkdir -p "$OUT"; R="$OUT/RESULT.txt"; : > "$R"
log() { echo "$*" | tee -a "$R"; }
export LC_ALL=C.UTF-8 HOME=/tmp/t041home
rm -rf "$HOME"; mkdir -p "$HOME"
dpkg --remove --force-depends libjack-jackd2-0 > "$OUT/dpkg.txt" 2>&1
log "libjack on the library path: $(ldconfig -p | grep -c 'libjack\.so')"
for APP in "$@"; do
  NAME=$(basename "$APP"); TAG="$(basename "$(dirname "$(dirname "$APP")")")-$NAME"
  log "== $TAG"
  log "NEEDED libjack: $(readelf -d "$APP" | grep -c 'NEEDED.*libjack')"
  for CASE in default jack; do
    INI="$HOME/.config/$NAME/settings.ini"
    rm -rf "$HOME/.config/$NAME"
    if [ "$CASE" = jack ]; then
      mkdir -p "$(dirname "$INI")"
      printf '[audio]\ndriver=1\nindev=system\noutdev=system\nsr=48000\nbuffer=256\n[midi]\nindev=seq:out\noutdev=midi-monitor:input\ninchan=0\noutchan=0\n' > "$INI"
    fi
    "$APP" > "$OUT/$TAG-$CASE-stderr.txt" 2>&1 &
    PID=$!
    sleep 6
    import -window root "$OUT/$TAG-$CASE.png"
    if ! kill -0 "$PID" 2>/dev/null; then
      wait "$PID"; log "$CASE: exited early, status $?: $(head -c 300 "$OUT/$TAG-$CASE-stderr.txt")"
      continue
    fi
    log "$CASE: running after 6 s; windows: $(xdotool search --onlyvisible --name "^$NAME\$" 2>/dev/null | wc -l); $(grep -a -m1 'Audio is off' "$OUT/$TAG-$CASE-stderr.txt")"
    BOX=$(xdotool search --onlyvisible --name '^Audio$' 2>/dev/null | head -1)
    [ -n "$BOX" ] && { xdotool windowactivate --sync "$BOX"; xdotool key Return; sleep 0.8; }
    MAIN=$(xdotool search --onlyvisible --name "^$NAME\$" 2>/dev/null | head -1)
    read -r X Y < <(xwininfo -id "$MAIN" | awk '/Absolute upper-left X/{x=$NF} /Absolute upper-left Y/{y=$NF} END{print x, y}')
    xdotool mousemove $((X + 16)) $((Y + 6)) mousedown 1; sleep 0.2; xdotool mouseup 1; sleep 0.8
    xdotool mousemove $((X + 41)) $((Y + 49)) mousedown 1; sleep 0.2; xdotool mouseup 1
    for _ in $(seq 50); do kill -0 "$PID" 2>/dev/null || break; sleep 0.1; done
    if kill -0 "$PID" 2>/dev/null; then log "$CASE: still running 5 s after File > Quit"; kill -9 "$PID"
    else wait "$PID"; log "$CASE: File > Quit, exit $?"; fi
  done
done
true

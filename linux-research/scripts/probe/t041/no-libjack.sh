#!/usr/bin/env bash
# A desktop without libjack.so.0 (Ubuntu's default install): the standalone app must start, open its window and run its
# audio setup. Runs INSIDE a throwaway GUI container: it removes the libjack package there.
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
  "$APP" > "$OUT/$TAG-stderr.txt" 2>&1 &
  PID=$!
  sleep 6
  import -window root "$OUT/$TAG.png"
  if kill -0 "$PID" 2>/dev/null; then
    log "running after 6 s; windows: $(xdotool search --onlyvisible --name "$NAME" 2>/dev/null | wc -l)"
    kill "$PID"; wait "$PID" 2>/dev/null
  else
    wait "$PID"; log "exited early, status $?: $(head -c 300 "$OUT/$TAG-stderr.txt")"
  fi
done
true

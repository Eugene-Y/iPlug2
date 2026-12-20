#!/usr/bin/env bash
# The standalone app with JACK selected on a PipeWire desktop and no jackd running: started plainly it finds no JACK
# server; started through pw-jack (PipeWire's libjack on LD_LIBRARY_PATH) the run-time loaded libjack is PipeWire's and
# the audio runs. Runs on the VM in the GNOME session (vm-run.sh). Usage: t041-pw-jack.sh <out> <app binary>
set -uo pipefail
OUT="$1"; APP="$2"; NAME=$(basename "$APP")
mkdir -p "$OUT"; R="$OUT/RESULT.txt"; : > "$R"
log() { echo "$*" | tee -a "$R"; }
export HOME=/tmp/t041home
pkill -x jackd; pkill -x "$NAME"; sleep 0.5
log "jackd running: $(pgrep -c -x jackd)"
quit() {
  local pid="$1" w X Y
  w=$(xdotool search --onlyvisible --name "^$NAME\$" 2>/dev/null | head -1)
  [ -n "$w" ] && [ -n "$pid" ] || { echo "no $NAME window or process"; [ -n "$pid" ] && kill -9 "$pid"; return; }
  read -r X Y < <(xwininfo -id "$w" | awk '/Absolute upper-left X/{x=$NF} /Absolute upper-left Y/{y=$NF} END{print x, y}')
  xdotool mousemove $((X + 16)) $((Y + 6)) mousedown 1; sleep 0.2; xdotool mouseup 1; sleep 0.8
  xdotool mousemove $((X + 41)) $((Y + 49)) mousedown 1; sleep 0.2; xdotool mouseup 1
  for _ in $(seq 50); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
  if kill -0 "$pid" 2>/dev/null; then echo "still running after File > Quit"; kill -9 "$pid"; else wait "$pid"; echo "File > Quit exit $?"; fi
}
for MODE in plain pw-jack; do
  rm -rf "$HOME"; mkdir -p "$HOME/.config/$NAME"
  printf '[audio]\ndriver=1\nsr=48000\nbuffer=256\n' > "$HOME/.config/$NAME/settings.ini"
  if [ "$MODE" = pw-jack ]; then pw-jack "$APP" > "$OUT/$MODE-stderr.txt" 2>&1 & else "$APP" > "$OUT/$MODE-stderr.txt" 2>&1 & fi
  PID=$!
  sleep 6
  import -window root "$OUT/$MODE.png"
  BOX=$(xdotool search --onlyvisible --name '^Audio$' 2>/dev/null | head -1)
  log "$MODE: audio box: ${BOX:+yes}${BOX:-no}; $(grep -a -m1 'Audio is off' "$OUT/$MODE-stderr.txt")"
  log "$MODE: PipeWire nodes named $NAME: $(pw-cli ls Node 2>/dev/null | grep -c "\"$NAME")"
  log "$MODE: libjack mapped: $(grep -m1 -o '/[^ ]*libjack\.so[^ ]*' /proc/$PID/maps 2>/dev/null || pgrep -P $PID -x "$NAME" | head -1 | xargs -I{} grep -m1 -o '/[^ ]*libjack\.so[^ ]*' /proc/{}/maps)"
  [ -n "$BOX" ] && { xdotool windowactivate --sync "$BOX"; xdotool key Return; sleep 0.8; }
  APID=$(pgrep -n -x "$NAME")
  log "$MODE: $(quit "$APID")"
done
true

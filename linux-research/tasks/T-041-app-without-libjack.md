# T-041 — The standalone app starts without libjack.so.0

- **Status:** in progress
- **Owner:** coordinator session (real-hardware test findings, 2026-11-29)
- **Branch/worktree:** `linux/T-041` from `hvoya-linux`, `/Volumes/Storage/code/IPlug2-T-041`
- **Depends on:** —
- **Scope:** Linux only: new `IPlug/Linux/IPlugLinuxJack.cpp`, the Linux branch of `Scripts/cmake/APP.cmake`, the
  release README text in `Scripts/linux/package.sh`. RtAudio/RtMidi (Dependencies) unchanged.

## Problem
Real-hardware test (ASUS laptop, Ubuntu 24.04.5 desktop, default install): neither product's standalone started, from
the app grid or a terminal: `error while loading shared libraries: libjack.so.0: cannot open shared object file`
(exit 127; `ldd`: libjack the only missing library). Ubuntu's default desktop has no libjack.so.0 on the library path
(PipeWire's JACK library is not on it unless `pipewire-jack`'s config is installed). The APP linked libjack directly
(`${JACK_LINK_LIBRARIES}`) because RtAudio's and RtMidi's JACK backends call 33 `jack_*` functions. The README and
notes/25 claimed every Ubuntu desktop has the library. Workaround on the laptop: `sudo apt install libjack-jackd2-0`.

## Fix
`IPlug/Linux/IPlugLinuxJack.cpp` defines those 33 functions (`extern "C"`, JACK's own prototypes from its headers) and
forwards each to `libjack.so.0`, `dlopen`ed on the first call (`RTLD_NOW | RTLD_LOCAL`, never unloaded; all symbols
resolved at once, on the main thread, where RtAudio's and RtMidi's constructors make the first call). Without the
library, `jack_client_open` fails with `JackFailure | JackServerFailed` and the rest return their error values, so
RtAudio's probe finds no JACK device and RtMidi no JACK client. `jack_client_open`'s variadic server name is forwarded
when `JackServerName` is set. The Linux APP no longer links `${JACK_LINK_LIBRARIES}` (headers are still needed to
build). The release README (package.sh) now lists JACK as optional.

## Evidence
- `evidence/t041/no-libjack/` (`scripts/probe/t041/no-libjack.sh`; throwaway container with the libjack package
  removed, `ldconfig` shows none): IPlugEffect APP built from `hvoya-linux` (NEEDED libjack: 1) exits 127 with the
  laptop's exact error; IPlugEffect and IPlugInstrument APPs from this branch (NEEDED libjack: 0, no undefined `jack_*`
  symbols) run, window open after 6 s, the usual "Audio is off (PulseAudio)" box of a container without audio
  (`t041-IPlugInstrument.png`).
- `evidence/t041/jack-midi/` (`scripts/app-jack-midi-test.sh`, jackd dummy, IPlugInstrument APP from this branch):
  RESULT PASS — audio and JACK MIDI in/out, driver switches, Cancel/OK, server down then up, source and server
  restarts, File > Quit exit 0, only main and gmain at exit().

## Open
- Products: their Linux standalones pick this up from `Scripts/cmake/APP.cmake`; re-check them in the next release
  archives on the laptop (Ubuntu default install, no libjack).
- PipeWire's libjack: exercised only through the existing VM test of T-022 (not re-run: VM down).

## Log
- 2026-11-29: lock taken, worktree created; loader + CMake + README; Docker checks (this file).

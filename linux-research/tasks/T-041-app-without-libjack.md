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
  removed, `ldconfig` shows none). Each app twice: the default driver, then JACK plus saved JACK MIDI ports in
  settings.ini (the forwarders' fallbacks: error function, null ring buffers, failing `jack_client_open`), each ended
  with File > Quit:
  - IPlugEffect APP built from `hvoya-linux` (NEEDED libjack: 1): exit 127 both times, the laptop's exact error;
  - IPlugEffect and IPlugInstrument APPs from this branch (NEEDED libjack: 0; the 33 forwarders hidden, none in
    `.dynsym`): running after 6 s with one window, "Audio is off (PulseAudio)" resp. "Audio is off (JACK): no device
    found" (a container has no audio), File > Quit exit 0 in all four runs.
- `evidence/t041/jack-midi/` (`scripts/app-jack-midi-test.sh`, jackd dummy, IPlugInstrument APP from this branch, re-run
  after the review fixes): RESULT PASS — audio and JACK MIDI in/out, driver switches, Cancel/OK, server down then up,
  source and server restarts, File > Quit exit 0, only main and gmain at exit().

## Open
- Products: their Linux standalones pick this up from `Scripts/cmake/APP.cmake`; re-check them in the next release
  archives on the laptop (Ubuntu default install, no libjack).
- PipeWire's libjack: exercised only through the existing VM test of T-022 (not re-run: VM down).

## Log
- 2026-11-29: lock taken, worktree created; loader + CMake + README; Docker checks; commit 47e135133.
- 2026-11-29: review round 1 (below): approve. Fixed: README wording for PipeWire's JACK on Debian/Ubuntu (pw-jack or
  the library path); no-libjack.sh gained the JACK-selected case + File > Quit (evidence rewritten); the fallback
  comment now says what is reached without libjack; one line on JackSessionID; `m` members, `pPtr`, one local
  reference per forwarder; forwarders hidden (`#pragma GCC visibility`), so -rdynamic cannot expose them.

## Review round 1
Independent reviewer, fresh context, 2026-11-29. Commit `47e135133` (`hvoya-linux..linux/T-041`).

**Re-run by the reviewer** (Docker, containers `t041r-*`, all removed afterwards; outputs under
`build/t041-review-evidence/`, not committed):
- Build `IPlugEffect-app` + `IPlugInstrument-app` into `build/t041-review`: both `RESULT … PASS`, no diagnostic from
  `IPlugLinuxJack.cpp` (`decltype(&jack_port_set_name)` / `&jack_port_get_latency` do not trip `-Wdeprecated`).
- Both binaries: `readelf -d` NEEDED has no libjack; `nm -u` has no `jack_*`; `nm` defines exactly the 33 loaded names
  (32 `T`, 1 `W` — `jack_port_get_latency_range` inherits the header's `JACK_WEAK_EXPORT`, harmless); `.dynsym` has
  **no** `jack_*` (PIE, no `-rdynamic`).
- The set of `jack_*` functions referenced by `RtAudio.cpp` + `RtMidi.cpp` equals the set defined and `dlsym`ed (33 =
  33 = 33, scripted diff). IPlug/IGraphics call none directly. Prototypes are checked by the compiler: a mismatching
  `extern "C"` redefinition of a header-declared function would be a "conflicting declaration of C function" error.
- `no-libjack.sh` (`t041r-nj`): libjack on path 0; both apps NEEDED 0, running after 6 s, 1 window; screenshot looked
  at — same "Audio is off (PulseAudio)" box as the committed one.
- Extra (not in the committed evidence): same container, `settings.ini` with `driver=1` (JACK) and saved JACK MIDI
  in/out ports, libjack absent → app runs, "Audio is off (JACK): no device found. Jack server not found…" box (looked
  at), `MidiInJack`/`MidiOutJack` "JACK server not running?" three times each (so the RtMidi JACK ctors with null
  ringbuffers, and their dtors, ran), File > Quit exit 0.
- `app-jack-midi-test.sh` against `jackd -d dummy` (`t041r-j`): `RESULT: PASS`, 36 ok lines, identical to the
  committed `checks.txt`.

**Committed evidence** opened and read: `no-libjack/RESULT.txt`, `dpkg.txt`, the three stderr files and all three PNGs
(before-build: black screen + exit 127 with the laptop's message; both new apps: window + PulseAudio box);
`jack-midi/checks.txt`, `RESULT.txt`, `02`, `11`, `14`. They match the claims.

**Correctness analysis** (`IPlugLinuxJack.cpp`):
- `dlsym(pLib, …)` searches the handle's own load scope (libjack and its dependencies), never the executable, so it
  cannot return a forwarder — the comment is right. The forwarders are not in `.dynsym`, so libjack's internal calls
  and any other library that brings its own libjack (e.g. ALSA's jack PCM plugin) bind to the real libjack, not to
  them; `dlopen("libjack.so.0")` then returns that same instance. `pw-jack`'s `LD_LIBRARY_PATH` is honoured by `dlopen`.
- First call: `RtApiJack`'s constructor (`jack_set_error_function`) or `MidiIn/OutJack::connect`
  (`jack_ringbuffer_create` / `jack_client_open`), on the main thread; the function-local static is thread-safe
  anyway. Process-thread calls happen only after `jack_activate`, so after init; per call they cost the static's
  guard load (no lock) — realtime-safe.
- Missing library: `jack_client_open` → null + status; RtAudio probe "not found", RtMidi "not running"; dtors call
  `jack_ringbuffer_free(nullptr)` → no-op (verified above). A partly old libjack: each missing symbol degrades to its
  fallback instead of failing the whole load. `jack_port_rename` is compiled out of RtMidi here (`JACK_HAS_PORT_RENAME`
  is defined only by RtMidi's own CMake/configure, which the APP build does not use), so `jack_port_set_name` is the
  one called; defining both is fine.
- CMake: only the `UNIX AND NOT APPLE AND NOT EMSCRIPTEN` branch changes; mac/win/web untouched; JACK headers still
  required (`pkg_check_modules(JACK REQUIRED jack)`), only the link is gone. No product names in `IPlug/` or `Scripts/`.

**Findings**
- **minor — the README's PipeWire advice is not accurate on Debian/Ubuntu** (`Scripts/linux/package.sh` 433-437).
  Installing `pipewire-jack` there does not put its `libjack.so.0` on the library path (it lives in
  `/usr/lib/<triplet>/pipewire-0.3/jack/`; the `ld.so.conf.d` snippet is only shipped under
  `/usr/share/doc/pipewire/examples/`) — this task's own Problem section says so. And on a PipeWire desktop,
  `libjack-jackd2-0` makes JACK selectable but finds no server unless jackd runs. Suggest: "JACK is offered when a JACK
  client library is on the library path: libjack-jackd2-0 with a running jackd, or on a PipeWire desktop pipewire-jack
  with its library path set up (or start the application with `pw-jack`) …". Fedora's wording is right (its package
  installs the `ld.so.conf.d` file).
- **minor — the committed evidence never runs the fallback forwarders.** In `no-libjack/` the apps start on
  PulseAudio/ALSA and no `jack_*` function is called (no RtApiJack/MidiInJack line in the stderr files), so the Fix
  section's "Without the library, `jack_client_open` fails … RtAudio's probe finds no JACK device and RtMidi no JACK
  client" is not shown by it. The reviewer's extra run above shows it; add that case to `no-libjack.sh` (a
  `settings.ini` with `driver=1` and saved JACK MIDI ports, then File > Quit and its exit code) so the evidence
  carries it.
- **minor — the comment above the fallbacks is partly wrong** (`IPlugLinuxJack.cpp`, the block before
  `jack_client_close`): "the calls below that take a client, a port or a buffer are not reached". Without libjack,
  `jack_ringbuffer_create`, `jack_ringbuffer_free(nullptr)` (RtMidi out/in dtors) and `jack_set_error_function` *are*
  reached, and `jack_ringbuffer_write(nullptr, …)` is reachable from `MidiOutJack::sendMessage`. Narrow it to "client
  or port", or drop it (the fallback values are self-explaining).
- **nit — variadic forwarding covers only `JackServerName`.** `JackSessionID` is also a `jack_client_open` option that
  consumes a vararg in jackd2; a caller passing it would make libjack read an argument that was not forwarded. No
  caller here passes it; either forward it too or note in one line that only `JackServerName` is supported.
- **nit — naming per AGENTS §2.** `JackFunctions`' members are plain `activate`, `clientOpen`, … (not `mActivate`);
  `jack_free(void* ptr)` (not `pPtr`). Members named `free` and `connect` also read like the libc functions. Each
  forwarder calls `Jack()` twice; `const auto& jack = Jack();` would read cleaner (cost is negligible either way).
- **nit — independence from link flags.** The "never our forwarders" property rests on the executable not exporting
  `jack_*`; a product linking with `-rdynamic`/`ENABLE_EXPORTS` would export them and turn them into interposers for
  libjack's own internal calls. Still correct (they forward to the same instance) unless libjack called its API from
  its own constructors during the `dlopen` (recursive static init). Wrapping the definitions in
  `#pragma GCC visibility push(hidden)` / `pop` would make it unconditional; optional.

**Verdict: approve** — no major finding. The two minor doc/comment fixes (README PipeWire wording, the fallback
comment) are cheap and worth doing before hand-over; the evidence gap is closed by this review's extra run but should
land in `no-libjack.sh`.

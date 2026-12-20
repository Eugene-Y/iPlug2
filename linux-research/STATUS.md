# Coordinator status — snapshot 2026-11-17 (every task merged up to T-030; cleanup; T-039 filed)

This is the coordinator's handover file: where things stand and what waits on whom. A cold session reads it after `AGENTS.md`; a new **coordinator** then reads `COORDINATOR.md` (how the role works).
- Task-level detail lives in `tasks/README.md` and the task files.
- Design and decisions live in `PLAN.md` §1–2 and `notes/`.

Update it at every merge or user decision.

## Branches and repos

| Repo / branch | Where | State |
|---|---|---|
| iPlug2 `hvoya` (product) | `/Volumes/Storage/code/IPlug2` (main checkout, Gneiss builds against it) | Commits since 3474f3d55/0b2d8dbef: T-024 merges a865ee9f7 (F3 Hilbert), 228f2efc2 (F4 TextToValueFunc), 083bc87c5 (F2 MIDI CC → host on the main thread: every plug-in with a mediator needs `_midiCCMediator.OnIdle()`), fa98170e8 (cherry-pick ef002e167, CLAP stepped-param text). Earlier, all with the user's OK: logger fix, `SetFont`, upstream merge 5d854712d, H1, C1, CLAUDE.md. T-006's CLAP rescan cherry-picked as f71ddd876 (user, 2026-10-17). T-021's fixes committed there by the 2nd instance at the user's decision: 59c33feec (hvoya `HostInfoModel` SIGFPE on x86, T21-2), 228f1ea8e (VST3 tempo/time signature only when valid, T21-3). T-026's T21-5 (beat number at every tempo/time signature) merged by the Sand chat at the user's decision: 4fbfc579d (2026-10-18). Then T-025 8ca9f3324 (pushed 2026-10-20) and T-034 07953bf26 (stencil clear), T-023 b5dc25d0d (CLAP rescan/flush), both 2026-10-20. Shared fixes ported 2026-10-20 at the user's command: 593293cfb (CLAP `paramsValueToText` off-by-one), b304a5a3c/41c689868/de16d8c8c (APP A1-A4, output-only rates), 5b263fc83 (IPlugEffect example builds again; CC mediator in `OnIdle`). **HEAD 5b263fc83, not pushed.** Known: IPlugEffect's mac APP target does not build (`IPlugAPP.cpp` includes Cocoa in a .cpp; predates the port; Gneiss APP builds). |
| iPlug2 `hvoya-linux` (Linux integration) | `/Volumes/Storage/code/IPlug2-linux` | `gene/hvoya-linux` = d0ebfe5fa (checked 2026-11-17). Contains hvoya up to 4fbfc579d, Linux P0–P5, and every merged task (merge log in `tasks/README.md`) |
| iPlug2 `linux/T-029` (proposal, unmerged) | `/Volumes/Storage/code/IPlug2-T-029` | 245292f14; on GitHub as **`gene/linux-tasks/T-029`** (pushed 2026-11-17 with the user's permission; tracked by the local branch) |
| Gneiss `master` | `/Volumes/Storage/code/hvoya/Gneiss` (user's working tree, uncommitted .RPP/xcscheme/main.rc_mac_dlg edits) | b1733b7 (2026-10-20, user's command: ecda56a initializer_list fix + b1733b7 GneissUI constants, from linux-experiment) on 4dc02eb (`_midiCCMediator.OnIdle()`, needs hvoya 083bc87c5; committed at the user's command 2026-10-17; pushed 2026-10-18) on 3cf2e2e; **c6f4442** merge of T-028 `fix/t028-input-text-tail` (C3, C5, 15 s tail; user's command 2026-10-18; unpushed) |
| Gneiss `linux-experiment` | `/Volumes/Storage/code/hvoya/Gneiss-linux` (on `origin` since 2026-10-18) | 8808a23 (834097a makedist-linux → `hvoya/distr/Gneiss`; merge of master b1733b7); earlier: 52cb5d6 (CMakeLists.txt), 7e3a1c9 (initializer_list UB fix, behaviour-neutral), 3b9767e (`scripts/makedist-linux.sh`, T-021; the user kept it, R12), master merged up to 4dc02eb (8a0f05b, 2026-10-17); master merged up to c6f4442 (**f799cb3**, unpushed). Uncommitted: MANUAL note on Linux Alt-drag (T10-1, waits for the author's commit command) |
| Sand `master` | `/Volumes/Storage/code/hvoya/Sand` (user's main checkout) | d2294da (2026-10-20, user's command: `std::isfinite`, from linux-experiment) on 0b71747 merge of T-026 `fix/t026-followups` (N1, N3, CLAUDE.md; user's command 2026-10-18) on 54be993 (T-024) on the user's 961be6c; pushed 2026-10-18 |
| Sand `linux-experiment` | `/Volumes/Storage/code/hvoya/Sand-linux` (on `origin` since 2026-10-18) | f745d91 (aa3e46d new makedist-linux → `hvoya/distr/Sand`; merge of master d2294da); earlier: T-012: 4dcd5cd CMake, 2456460 `std::isfinite`, 60c5b96 presets + workspace, e259e96 C++23, cec9c1d `.clangd` → `compile_flags.txt` (user's D1). Needs GCC 13 on 22.04 (`iplug2-linux:22.04-gcc13`); master merged up to 0b71747 (87ccdbf, 2026-10-18) |

## In flight
- **Every task up to T-044 is merged** except those below; the last merges were T-040 (aa0e476d0, VST3 host menu crash from the laptop test) and T-041 (a268b81b5, standalone without libjack), 2026-11-29, T-043 (ec6cc196b, black blink on resize) T-042 (34a041cd6, editor frozen under REAPER's VST3 menu) T-044 (135e5fb4b, runtime scale change is REAPER's) and T-045 (6af3f487e, sharper text: exact-scale glyphs on whole pixels everywhere, FreeType on Linux), 2026-11-30, T-046 (43a252091, scale readout while the corner is dragged, opt-in per plug-in), 2026-12-07, T-047 (ecc3c98d5, fractional pen with pixel-snapped glyphs; vertical labels on the pixel grid) T-048 (0e120c42a, the plug-in's VST3 parameter menu with the host's items when the host would not show ours) and T-049 (c6ae9dffd, Bitwig by host; plug-in items first, host's in a submenu; verified in Bitwig), 2026-12-20, all unpushed. History: merge log in `tasks/README.md`.
- **Laptop findings (2026-11-29, `notes/25` §6 pass in REAPER on x86_64):** fixed 6 (T-040), 9 (T-041), 1 (T-043), 5 (T-042: drawing; the menu closing on automation needs REAPER 7.86 on the laptop, Alt+F4 is not ours), 2 (checklist text), 4 (REAPER rounds PDC to the block; Sand's late latency report fixed on Sand branch `fix/latency-on-idle`, uncommitted) and 7 (Gneiss morph knob under automation, in the Gneiss `master` working tree, uncommitted). 8 is REAPER's (T-044, `notes/41`: restart REAPER, or start it with `GDK_SCALE` set; a Cockos report is the user's call). 10 (soft fonts) fixed by T-045 (shared NanoVG/fontstash code, not yet in `hvoya`; Windows FreeType is a later step). Laptop text pass 2026-12-20: sharper (T-045 confirmed); spacing steps while resizing and soft vertical labels → T-047. Bitwig pass 2026-12-20 (6.1.10, X11, Intel): steps 1–5, 7–12 (CLAP), 14 OK; VST3 menu dropped our items → T-048; step 9: Bitwig does not reopen plug-in windows; step 10: no latency readout in Bitwig, no `iPlug2:` line. Gneiss: leaving morph with a bake puts morph params' automation into Bitwig's override (BACKLOG, with the automation-vs-morph priority question). Archives with T-047/T-048 + Sand hover help: steps 6, 12 VST3 and text OK on the laptop; T-049 verified there. Laptop pass complete except memtest86+.
- **Open:** T-029 (proposal, waits for the user), T-033 (ready; its workflow change needs the user's OK), T-039 (ready, filed 2026-11-17), T-014 LV2, T-015 README (last). Parity table `notes/22` is current as of 2026-11-17: the open gaps are T-039 and T-033.
- **Landed 2026-12-20 (user's go, unpushed):** `hvoya-linux` merged into `hvoya` (f5a58900d), after syncing hvoya's
  hover help into it (92e9e633a). Gneiss `master` merged `linux-experiment` (f047564); Sand `master` merged
  `fix/latency-on-idle` (d5070a2, finding 4) and `linux-experiment` (ad4e04f). Checks: mac APP/VST3/CLAP/AU of both
  masters build against `hvoya`; Linux VST3/CLAP/APP of both build from clean `master` trees against `hvoya`. Linux
  VST3 needs VST3 SDK 3.8.1 (`addHostContextCallback`): the main IPlug2 checkout had 3.7.3 (now 3.8.1, 3.7.3 kept in
  `Dependencies/IPlug/VST3_SDK-v3.7.3-backup`); mac VST3 builds with 3.8.1; Windows not checked. A Linux CMake build
  refuses a tree holding the Xcode-written `plug_build_info.hpp` (by design): build Linux from a clean worktree.
  Still open: mac/win runtime checks of the shared changes (T-040, T-045/T-047 text, T-048/T-049 menus); Windows
  builds; whether `hvoya-linux` stays the port branch.
- **The user's own checks on real hardware:** `notes/25-real-hardware-testing.md`, `notes/25-tester-checklist.md` (Bitwig/x86_64 included).
- **Cleanup 2026-11-17:** worktrees and branches of every merged task removed; only `linux/T-029` remains. Their untracked merge-smoke evidence moved to this checkout's `evidence/merge-smoke/`; T-018's Linux Skia libraries and headers (without `third_party`, which `git-sync-deps` restores) moved to this checkout's ignored `Dependencies/Build/`.
- Nothing else is mid-merge. Latest release archives (T-021 flow on the merged tree, smoke PASS): `linux-research/build/m021-dist/` (ignored, local only).

## Waiting on the user
- **T-036 open (merged into Sand `master` 4669ede 2026-10-22):** version before the first default run (`config.h` 1.1.10, `PLUG_VERSION_HEX 0x00010110` reads as 1.1.16); Windows VST3 bundle or bare DLL; install by default; Windows output folder `C:\code\Distributables\Sand`; first real Windows run. Gneiss could take Sand's safety fixes (staged swap, iPlug2 dirty check, stale-file cleanup, `-LiteralPath`): say if wanted.
- **T-031:** port to `hvoya`? All shared-file changes are behind `OS_LINUX` / `UNIX AND NOT APPLE` (CROSS_PLATFORM_FINDINGS T31-1); nothing to decide unless you want it on `hvoya` before the Linux port lands there.
- **VM: log in again or restart when convenient** (2026-10-24): T-013's nested-shell runs deleted the X11 session's `/tmp/.X11-unix/X0` socket (script bug, fixed) and the at-spi bus socket; both return with the next login. `~/.clap`/`~/.vst3`: Release builds from T-038 eda432127.
- **Qtractor CLAP timer bug:** report ready in `notes/35-qtractor-clap-timer-report.md` (reviewed, with a minimal CLAP reproducer); the user may send it.
- **T-018 (Skia, merged 2026-10-23):** host prebuilt Linux Skia libraries (~52 MB per arch) or keep `Dependencies/IGraphics/build-skia-linux.sh` (~7 GB of Skia source per developer)?
- **T-038 follow-up idea (merged 2026-10-23):** run iPlug's timers on the host's GLib main loop when the host has GLib loaded (REAPER, Ardour, Qt hosts), so `OnIdle` stays on the UI thread with the editor closed; needs its own host matrix. Say if wanted.
- **T-017 (WebView, merged 2026-10-26):** new dependency WebKitGTK 4.1 (≥ 2.40) for web-view UIs only; `iplug2-linux:24.04` extended (old tag `-pre-t017`); the 22.04-gcc13 release images need the `docker/webview` layer before a web-view project can be packaged — add it now or when a product needs it?
- **T-011 left:** port `duplicate.py` to `hvoya`? Is VS Code on one out-of-tree duplicate + gdb for the others enough for its first acceptance box?
- **Decisions:** `RestorePreset` question (T-023 merged), T-029 (S-1 text entry, (a) and/or (b); typing check on mac).
- **More decisions (2026-10-19 evening):** reword the pre-port "morph rig" comment in `IPlugCLAP.cpp` on `hvoya`; T-033's CI workflow change. (IME: became task T-039, 2026-11-17; which approach is still the user's pick after its probe.)
- **Pushes:** default stays: the user pushes; Claude only with a fresh permission. Last by Claude: 2026-11-17, `hvoya-linux` and `linux-tasks/T-029` to `gene` (user's permission).
0. **Gneiss:** say "commit" for the MANUAL note in `linux-experiment` (T10-1); on mac, type "1.06 kHz" into REAPER's parameter window for Gneiss (the T-028 Release build is installed in `~/Library`).
1. **Pushes**: everything was pushed on 2026-10-18 with the user's one-off permission (iPlug2 `hvoya` 4fbfc579d and `hvoya-linux` 045b3ca11 to `gene`, Sand and Gneiss `master` + `linux-experiment` to `origin`). The default stays: the user pushes; Claude pushes only with a fresh permission in the current request. `gene` is https without credentials: push to `git@github.com:Eugene-Y/iPlug2.git` (Gneiss: `git@github.com:Eugene-Y/Gneiss.git`) with explicit refspecs, then fetch into `refs/remotes/...`.
2. **After T-024 (F2):** add `_midiCCMediator.OnIdle();` to `OnIdle` in DMT, Melter, Crust_new (uncommitted one-line changes are ready in `hvoya/DMT-t024`, `Melter-t024`, `Crust_new-t024`; DMT and Melter don't build with current hvoya anyway; Crust_new has the user's own uncommitted edits) and in Scape (not git). Without it their knobs stop following CC (audio still follows).
3. **Windows**: build Sand after F7 (`PolyphaseIIR2Designer.cpp` added to the vcxproj) and T-026 N3 (`Sand-aax.vcxproj`: sources cc81d9d, C++23 + prebuild c073716). None of it was built on Windows.
4. **Manual host checks from T-026** (checklists in its Log): FL Studio crash N4 (F1 class, fixed in T-024; confirm in FL), F2 in Bitwig/Live (AU in REAPER and auval already PASS). The release 1.1.16 crashed REAPER on mac once while opening its editor during project load (SIGABRT, Metal zero-size texture); the T-026 build did not — not investigated.
5. **Cross-platform findings still open** (`CROSS_PLATFORM_FINDINGS.md`): C4 (preset strip → VST3/CLAP host keeps old values), T28-a/b (iPlug "-0.000" and "nan" texts; fixed in Gneiss only), L1 (stale editor size on mac VST3/CLAP), T8-1..3 (IPopupMenuControl), T26-a/b/c (HostInfoModel nits, `AttachBuffers` oversize block, Sand AU reset race), X3 (IPlugEffect APP on mac), T5-1 (fixed in T-011 when it runs). X1 fixed (T-025). C2, C3, C5 and T21-5 are fixed. T10-1 (Linux Alt-drag) → MANUAL note.
6. Gneiss morph bugs (2026-10-16): fixed by the user (hvoya 0b2d8dbef, Gneiss 3cf2e2e), synced.

## Decisions already made by the user (don't re-ask)
- **2026-11-17:** system input methods (IBus/Fcitx) are a task, not a deviation → T-039. Planning the landing of `hvoya-linux` in `hvoya`: later.
- **2026-10-23:** T-010 item 1 (VST3 host notifications from the fallback thread): fix it → T-038. Qtractor CLAP timer bug: draft report in `notes/35`, the user may send it.
- **2026-10-22:** no Bromo/Delta in `check-product-names.sh` (the user asks for that later if needed). T-032: make the dialogs async unless there is a weighty reason they were sync; test it. T-011: ticket the Windows backslash bug (T-037); Gneiss IDE patch committed on `linux-experiment` (6246fb7). T-035: there is no tester group (the user tests alone with Claude); tester docs must just be clear and simple, the report script stays an optional step. T-013 Carla main VST3 off-thread run-loop crash: document as a host bug, no framework guard against individual hosts' bugs. T-036: merge into Sand `master`, put docs into the archives, Sand gets a placeholder manual; Sand's scripts should work like Gneiss's. The coordinator may commit and push what is needed. Still open: the rest of "Waiting on the user", the user's real-USB Linux test.
- **2026-10-18: T-028** (Gneiss C3/C5/tail) runs in a separate chat; it may commit on `fix/t028-input-text-tail` (not `master`). Declaring a tail changes mac/win host behaviour: the executor asks the user first. Approach for C3: process in `output` (as Sand F5), input copies preallocated in the constructor.
- **2026-10-18: no plug-in names in iPlug2's docs, README, comments, scripts** (AGENTS §2): dependency direction is plug-in → iPlug2. Name the use case, not the plug-in. Audit + scrub: T-027.
- **2026-10-18:** T-026: T21-5 into `hvoya` (4fbfc579d), AAX settings patch applied (Sand c073716), Sand CLAUDE.md text applied (9618dca), the branch AU may be installed into `~/Library` for auval/REAPER (done and removed again); all T-026 merges done at the user's command (Sand `master` 0b71747, hvoya-linux 04cafbd05).
- **2026-10-17:** T-004's shared APP fixes (013328ba4 A2/A3, 7cce657a1 A1/A4, bb004604a m7) approved. T-006's CLAP rescan after state load (T6-1) approved, also into `hvoya` (f71ddd876). T-024: all Sand fixes into Sand `master`, the hvoya parts (F2, F3, F4) into `hvoya`, the `OnIdle` line committed in Gneiss `master`; ef002e167 (CLAP stepped-param text) cherry-picked into `hvoya`. T-021: T21-2 and T21-3 fixed on `hvoya`; Gneiss 3b9767e kept (R12); X1 must be fixed (T-025). Sand may be built (its CLAUDE.md "do not build" is outdated). Sand's cross-platform fixes go to a separate chat (T-024, now T-026), not to the Linux instances. After each merged task: clean up its worktrees/branches/containers.
- **2026-10-16:** the repo `README.md` gets the Linux section **last** (P13 / T-015). Only NanoVG GL2 is tested on Linux (noted in code and docs); GL3 is T-020.
- **T-005 m2 (2026-10-16): keep as is.** The examples' Linux-only `CMakePresets.json` stays; the empty presets list in VS Code CMake Tools on mac/win is documented in `Documentation/linux-development.md` (workaround `cmake.useCMakePresets: never`).
- **IDE (2026-10-16, provisional):** VS Code is the primary Linux IDE; IPlugEffect and IPlugControls are the templates to develop in and duplicate from. Qt Creator is the documented alternative; CLion only with a paid licence (its free licence forbids sold products). notes/20, `Documentation/linux-development.md`.
- **Rough edges must be fixed, not just noted (2026-10-16):** every known gap gets a task file. For T-011 this includes changing the shared `Examples/duplicate.py` (out-of-tree path rewrite), which also changes mac/win output (for the better).
- The port branches from `hvoya`, never upstream. Upstream master **was merged into hvoya** (2026-10-11).
- RR 360d84011 (StringToValue numeric fallback for enum/bool) is **rejected**.
- **WebView (2026-10-16): out-of-process WebKitGTK helper embedded via XEmbed** (notes/22 option 1).
- **Priority (2026-10-16): Gneiss and Sand as fully working Linux plug-ins first**; order in `tasks/README.md` "Priority".
- **Feature parity with mac/win is required (2026-10-16):** Linux must not be poorer than mac or win, WebView included. Gaps and tasks: notes/22, T-016..T-021.
- First milestone = CLAP + VST3 + APP, NanoVG GL2, X11. **LV2 is the last phase (P12)**, after P11 (developer experience: IDE research — CLion is non-commercial-only; presets, `duplicate.py`, one-command flows, for IPlugEffect/IPlugControls/Gneiss/Sand).
- Gneiss/Sand experiments only on their own branches in separate worktrees (`linux-experiment` has been on `origin` since 2026-10-18; throwaway branches stay local). Main checkouts only on the user's explicit command (see `COORDINATOR.md`).
- **Minimal footprint** (AGENTS §2): the port must not change mac/win behaviour, projects or flags. Report cross-platform bugs; don't fix them in port branches.
- Multi-instance workflow (AGENTS §4–5).
  - The coordinator = the main chat: it merges, keeps the board, runs smoke tests.
  - **One subagent at a time.**
  - A **mandatory independent fresh-context reviewer** before hand-over.

## Environment gotchas learned the hard way
- Bash tool runs zsh: unquoted `$VAR` is **not** word-split, so use `bash -c '…'` for loops and `set --`. There is no `timeout` on macOS; use `perl -e 'alarm N; exec @ARGV' cmd`.
- **The macOS clang ASan runtime hangs before `main`** on this macOS (InitializeShadowMemory). Use ASan in the Linux Docker image instead.
- A fresh iPlug2 worktree needs `scripts/install-sdks.sh <worktree>` before any build. It modifies `Dependencies/IPlug/VST3_SDK/README.md`; never commit that.
- REAPER's VST3 host parameter context menu does not open on a same-millisecond synthetic click (`xdotool click`), only on a held right click. Gneiss VST3's right-click harness step therefore fails; this is not a regression.
- After limits or sleep, orphaned agent scripts can keep running for a day: the `verify.sh` loop, test binaries. Check `ps` and kill them.
- **Never `xdotool windowclose` a host's window on the VM** (2026-10-20): it *destroys* the window (XDestroyWindow). That
  crashed `mutter-x11-frames`; gnome-shell did not restart it, so server-decorated windows (Ardour, GTK2) stayed
  unmapped and Ardour exited on BadWindow. Close windows with their close button. Recovery without a new session:
  `setsid /usr/libexec/mutter-x11-frames &` (through `vm-x.sh`).
- **The VM's virgl GPU can hang.**
  - Seen during T-007 mode changes and on 2026-10-16 during T-008.
  - Symptoms: X stops answering (`xdpyinfo` times out), a kworker sits in D state, and `dmesg` shows `drm_atomic_helper_wait_for_fences … blocked`.
  - A guest reboot then hangs at shutdown, so the user must **Force Stop + Start in UTM**. If UTM itself is stuck: Force Quit UTM (and any leftover `QEMULauncher`/`qemu-system-aarch64`).
  - **Don't switch the VM to `virtio-gpu-pci` (no GL).** Tried 2026-10-16: GNOME then shows only a cursor on black (DRI3 error), so keep `virtio-gpu-gl-pci`.
  - **Avoid needless display-mode or scale changes on the VM.** They triggered the hang in T-007.
  - **It hangs under our GL test load.** It happened 3 times by 2026-10-16; the third time, 6 minutes after a fresh boot, during T-008's VM batch.
    - Keep VM runs short and light: a few opens and interactions.
    - Do churn and other GL-heavy loops only in Docker (llvmpipe).
    - Check `timeout 8 xdpyinfo` before and after each VM batch.
    - Open question, worth a task later: does our GL usage (context per editor, swap interval 0, open/close churn) trigger a virgl/ANGLE fence hang? Real drivers may not care, but it is worth a probe with a GL-only loop.
  - **Before removing a worktree, check `git status --porcelain --ignored` too, not just tracked/untracked.** The repo ignores `build-*` and `_*`, so a helper named `build-*.sh` is never committed and dies with the worktree (lost T-024's `build-sand.sh` this way, 2026-10-17).
- Agents must kill everything they start on the VM (APP, REAPER, xclip, jackd) when they finish.
- The VM (UTM, 192.168.64.2) is unreachable when the Mac slept or UTM is stopped; there is no `bridge100`. Ask the user. Key: `~/.ssh/claude_linux_vm`. Never use the password.
- Docker: colima. If it's down: `colima start` with the mounts in AGENTS §3.
- REAPER `linux_audio_mode`: 0 JACK, 2 Dummy Audio (the harness's), 3 PulseAudio; 1 presumably ALSA. Without a working device REAPER never calls `ProcessBlock`.
- **VM state after T-005:**
  - `~/.config/REAPER` is a full profile on PulseAudio (mode 3), no longer the minimal seeded one; the harness uses `/tmp/rhome` and is unaffected;
  - VS Code (+ CMake Tools, clangd, cpptools), clangd 18, Qt Creator 13 and the native build deps are installed;
  - `~/dev/iPlug2` holds a hvoya-linux clone with T-005's files;
  - `~/.clap` and `~/.vst3` hold Debug builds of IPlugEffect and IPlugControls.
- **Starting an IDE on the VM from `vm-display-env`** puts the sudo gdb wrapper on PATH. The debuggee (REAPER) then runs as root. Start IDEs with a plain PATH (`scripts/vm/README.md`).

- **mac tooling** (2026-10-17): Homebrew `rust` is installed (T-006); no clap-validator binary is kept on the Mac (build 0.4.1 in a scratchpad, T-006 Log). `auval` is there. mac hosts installed: REAPER, Bitwig Studio, Ableton Live 11 Lite. Command-line `xcodebuild` of Sand works since F8; build products from a detached temporary worktree into a scratch dir (`scripts/coord/mac-xcodebuild.sh`) so the main checkouts stay clean (builds regenerate `main.rc_mac_dlg` and `plug_build_info.hpp`).
- **Docker images** (2026-10-17): `iplug2-linux:{24.04,22.04,22.04-gcc13}` (+ `-amd64` variants, Rosetta), runtime-only `iplug2-rt:{ubuntu22.04,ubuntu24.04,debian12,fedora}` (+ `-amd64`). Sand needs GCC 13 on 22.04 (`std::format`).
- `DOCK_ENV` splits on spaces and `build-cmake.sh` word-splits `EXTRA_CMAKE_ARGS`: pass multi-word flags via `CFLAGS`/`CXXFLAGS` in a `bash -c` (see `scripts/sand-build.sh`).
- Smoke scripts of earlier merges: `scripts/coord/` (copy and adapt).
- **The fork `gene` has a branch `linux`**, so GitHub rejects any `linux/…` branch (directory/file conflict). Push a task branch as `linux-tasks/T-NNN` (refspec `refs/heads/linux/T-NNN:refs/heads/linux-tasks/T-NNN`).

## Next tasks
See `tasks/README.md`, section "Priority" (who does what, in which order).

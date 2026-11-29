# T-042 — VST3 host context menu: the editor freezes, and the menu closes on automation

- **Status:** in-progress (review pending)
- **Owner:** T-042 worker (coordinator's subagent), 2026-11-29
- **Branch/worktree:** `linux/T-042` from `hvoya-linux`, `/Volumes/Storage/code/IPlug2-T-042`
- **Depends on:** T-040 (merged; same code path)
- **Scope:** Linux only: `IPlug/Linux/IPlugLinuxHostLoop.{h,cpp}`, new `IPlug/Linux/IPlugLinuxHostGLibTimeout.h`,
  `IGraphics/Platforms/IGraphicsLinux.{h,cpp}`. No shared file touched, so no mac/win build is affected.

## Problem
Real-hardware test (laptop, Ubuntu 24.04 X11, REAPER 7.86 x86_64, Sand and Gneiss VST3), finding 5 of `notes/25` §6.
With REAPER's VST3 parameter context menu open (right-click → `IGraphics::PopupHostContextMenuForParam` →
`IComponentHandler3::createContextMenu` → `IContextMenu::popup()`):
1. the editor stops redrawing (audio follows automation; meters/knobs freeze) until the menu closes;
2. a menu opened on an automated parameter closes by itself when an automation update arrives;
3. Alt+F4 does nothing while the menu is open.
CLAP (iPlug's own popup) has neither problem. On mac and Windows the editor keeps drawing during a host menu (NSMenu
tracking runs common-mode timers; TrackPopupMenu dispatches WM_TIMER).

## Findings
### 1. Freeze — ours (a Linux parity gap), fixed
- `popup()` is SWELL's `TrackPopupMenu` loop: `SWELL_RunMessageLoop()` + `Sleep(10)`, and `SWELL_RunMessageLoop` =
  `SWELL_RunEvents` (`while (g_main_context_iteration(default, FALSE))` + GDK events) + SWELL timers. gdb on REAPER's
  main thread with the menu open: `usleep` in libSwell ← REAPER ← `PopupHostContextMenuForParam` ← `HandleButton` ←
  `ProcessXEvents` ← `VST3RunLoopHandler::onFDIsSet` ← REAPER's IRunLoop dispatcher, which is itself called from a
  SWELL timer (`evidence/t042/before-menu-loop/main-thread-bt.txt`); `g_main_context_iteration(default)` is hit
  ~40×/s from that loop (`gmain-hits.txt`, under gdb).
- REAPER does not re-enter its IRunLoop dispatcher from the nested loop: 0 `onTimer`/`onFDIsSet` calls in 3 s with
  the menu open, 39+39+39 in 3 s after Escape (gdb, `before-menu-loop/`; numbers in the Log). Our display timer, the
  X connection and `IPlugAPIBase::OnTimer` (OnIdle, the param queues, meters) all live on that IRunLoop.
- What REAPER does call during the menu: only `IPlugVST3::setParamNormalized` (258 calls in ~6 s under an envelope,
  `before-ctl-calls/main-thread-calls-during-menu.txt`; everything else of ours: 0 on the main thread). So controls
  get their new values (dirty) but nothing draws them, and OnIdle-fed meters get nothing at all.

### 2. Menu closes on automation — not reproduced; nothing of ours runs that could close it
- REAPER 7.82 (the only version here), Docker (openbox) and the VM (GNOME/X11, Mutter): with the menu open on the
  automated parameter, by an envelope during playback (`env`) or by `TrackFX_SetParamNormalized` from a defer loop
  every 0.25 s (`lua`), the menu stays open 4 s, before and after the fix, IPlugControls and Sand
  (`before-*-{lua,env}`, `after-*-{lua,env}`, `vm-{before,after}-sand-env`). The parameter does move (after Escape
  the knob shows the new value; with the fix it moves under the menu).
- Before the fix the only plug-in code that runs during the menu is REAPER's own `setParamNormalized` calls, which
  mark controls dirty and call the plug-in's `OnParamChangeUI`; none of it calls the host or touches X. A SWELL menu
  closes when its focus check (`WM_TIMER` 1 in `swell-menu-generic.cpp`: `GetFocusIncludeMenus() != menu` with no
  button held) fails or when REAPER calls `DestroyPopupMenus()`.
- With the fix, our timers and frames run inside the menu loop. The focus-moving parts of the display tick
  (`UpdateEditingState`, keyboard focus, tooltips) are skipped while inside the mouse-down, and no X input is
  dispatched, so we cannot close it either: the menu stays open in every run here.
- Most likely REAPER 7.86 behaviour (not available here; installing it needs a download, not done) or a desktop
  difference on the laptop. To be checked on the laptop with the new build (below).

### 3. Alt+F4 — not ours
On the VM (GNOME/X11): with the menu open, the X input focus is on SWELL's override-redirect `menu` window, which
Mutter does not manage; Alt+F4 (XTEST, so Mutter's key grab applies) then does nothing — the menu stays, the FX window
stays (`vm-alt-f4-sand`). REAPER's own mixer context menu behaves the same (`vm-alt-f4-reaper-own-menu`). Nothing to
fix in the plug-in. (T-040's crash was Alt+F4 closing the FX window during the menu on the laptop; whatever the exact
key path there, T-040 made that safe, and `defer-close-after-asan` re-checks it with this fix in.)

## Fix (commit ac021e75b)
- `IGraphicsLinux::HandleButton`: around `OnMouseDown`/`OnMouseDblClick` a `HostGLibTimeout` (new
  `IPlug/Linux/IPlugLinuxHostGLibTimeout.h`) puts a timeout on the host process's **default GLib main context**, at the
  editor's frame interval. GLib is found with `dlopen("libglib-2.0.so.0", RTLD_NOLOAD)` + `dlsym`: never linked,
  never loaded; without it `Start()` does nothing. A callback on another thread than the one that started it is
  ignored. The timeout re-arms itself after each callback (see Log: a repeating source starved SWELL's timers).
- The tick (`OnNestedHostLoopTick`) runs `HostLoop::RunOverdueTimers()` (new: each registered timer whose interval
  has passed since it last ran, on the calling thread; fd watches wait; host-driven backends only) and then draws
  dirty controls. Timers the host keeps servicing itself are never overdue, so a host that does run its IRunLoop in
  its menus is not double-driven.
- While inside the mouse-down (`Impl::mInMouseDown`): `OnDisplayTimer` only draws (no X events, no focus/editing
  state, tooltips, drop/drag idles); `ProcessXEvents` only reads the connection (`XEventsQueued`) so a host that polls
  our fd does not spin, and the drain around the mouse-down handles those events after it.
- The editor can be destroyed inside the mouse-down (T-040): the tick checks the open token before touching the
  editor, and the timeout object lives on `HandleButton`'s stack; the flag is cleared only if the editor still exists.

## Evidence (`evidence/t042/`, probes `scripts/probe/t042/`)
- `menu-freeze.sh` (held right-click, screenshots f01/f02/f03 1 s/2 s apart with the menu open, pixel diff of the
  editor, focus, defer callbacks per second): before, every variant 0 changed pixels (`before-ctl-{none,lua,env}`,
  `before-sand-{none,lua,env}`, `vm-before-sand-env`); after: IPlugControls 8764/14209 (none: OnIdle-fed displays) and
  20327/15559 (env), Sand 3101/1976 (env), VM 1761/2810. Strips: `before-sand-env/strip-f01-f02-f03.png` (comp knob
  frozen at 0.4) vs `after-sand-env/strip-f01-f02-f03.png` (0.9 → 0.1 → 0.5 under the menu);
  `before-ctl-env/strip-f01-f02.png` vs `after-ctl-env/strip-f01-f02.png` (knobs, sliders, number box). The menu stays
  open and Escape closes it in all of them.
- `after-ctl-calls/calls-during-menu.txt`: gdb counts on the main thread during the menu.
- `defer-rates.txt`, `rate-ctl-no-menu.txt`: REAPER keeps running its own timers during the menu (defer callbacks
  per second): Sand 29–31 before, 24–28 after; IPlugControls (1024×768 llvmpipe redraws) 12–17 during the menu, 15
  with its editor open and no menu — the menu loop is as responsive as REAPER is with that editor anyway.
- `load-repeating-vs-rescheduled.txt` (8 busy loops in the container): with a plain repeating GLib timeout the menu
  stopped closing on Escape 3/3 and defer callbacks stopped (SWELL timers starved); with the re-arming timeout 3/3
  close and defers keep running. `load-sand-{before,after}`: same check on Sand.
- `escape-loop-*` (`menu-escape-loop.sh`, open + Escape 15× under an envelope): see Log for the totals.
- `defer-close-after-asan` (T-040's `defer-close.sh`, Sand ASan, this branch): editor destroyed inside `popup()` while
  our timeout is attached: REAPER alive, editor reopens, no ASan report.
- `no-glib-host` (`no-glib-host.sh`: the minimal CLAP host, X11 + libdl, GLib not in `/proc/<pid>/maps` before or after;
  left, held right, double click and a drag in the editor): host alive, exit 0, editor drawn (n02).
- Regressions: `regress-host-loop-effect-{vst3,clap}` (`host-loop-test.sh`, IPlugEffect Debug) PASS;
  `regress-churn-vst3` (`editor-churn-test.sh`, IPlugControls, 40 cycles) PASS.
- `vm-alt-f4-*`: symptom 3.

## For the laptop (REAPER 7.86 x86_64, GNOME/X11), with new x86_64 archives
1. Sand (or Gneiss) VST3, play a project with an envelope on one parameter; right-click that parameter's control.
   Expect: the knob/value keeps following the envelope while the menu is open; meters keep moving.
2. Keep the menu open ≥ 10 s during playback. Does it still close by itself? If yes: open the same menu (right-click
   the parameter in REAPER's own FX parameter list — the "Param" button → a parameter, or the track's FX parameter
   control in the TCP) on the same automated parameter; and, if any non-iPlug VST3 is installed, on one of its
   automated parameters. If those close too, it is REAPER 7.86's behaviour.
3. Escape and a click outside close the menu; choosing an item (e.g. "Show track envelope") works.
4. Alt+F4 with the menu open: expected to do nothing (REAPER's own menus behave the same); no crash.

## Open
- Symptom 2 needs the laptop (REAPER 7.86): see above.
- Web-view editors (`IPlugWebView_linux.cpp`) still freeze during a host menu: the pump lives in IGraphicsLinux only.
- Other plug-in editors in the same process still freeze while one editor's menu is open (each instance's HostLoop
  is driven only from its own mouse-down), as do other vendors' VST3 editors that rely on REAPER's IRunLoop.

## Log
- 2026-11-29: lock taken, worktree created, SDKs installed. IPlugControls (Debug) and Sand (Release, Sand-linux
  95be3b0) built against the worktree.
- Repro: freeze reproduced in Docker and on the VM; gdb: menu loop = SWELL TrackPopupMenu iterating GLib's default
  context, our IRunLoop handlers 0 calls during the menu (vs 39/3 s each after Escape). Menu-closing not reproduced
  (REAPER 7.82; note: REAPER's VST3 parameter 0 for Sand is "Bypass", the comp knob is parameter 1 — the first Sand runs
  automated Bypass and were redone with 1). Alt+F4: Mutter + SWELL's unmanaged menu window, same with REAPER's own menu.
- Fix, commit ac021e75b. First version used a repeating GLib timeout: under CPU load (or with a heavy editor) a tick
  that takes longer than its interval keeps the source ready, and SWELL_RunEvents (`while (iteration)`) never returns
  to SWELL's timers: Escape stopped closing the menu (found when two runs coincided with a build). Re-arming after each
  callback fixed it (`load-repeating-vs-rescheduled.txt`). The `after-*` evidence was re-run with the final builds.
- Escape loops (IPlugControls, envelope, 15 rounds per run; `escape-loop-*`, `escape-loops-bulk.txt`; the before
  build is `hvoya-linux` built from a `git archive` copy, `build/t042-ctl-before`): before 135/135 rounds opened and
  closed; after 136/137 — in round 3 of the first after run (`after-ctl-escape-loop`) the right-click left no menu
  and the next Escape closed the FX window. Once more, also on the after build, a right-click right after a long menu
  + Escape opened no menu (the `after-ctl-calls` re-run: its gdb counts show the normal display tick, so the editor was
  not stuck in the mouse-down state). 8 targeted re-tries of that sequence (4 per build) and 270 further rounds opened
  every time. Unexplained, rare, and not shown to be caused by the change; the harness's 0.15 s synthetic hold is
  close to the limit at which SWELL's menu still opens (STATUS: a same-millisecond click never does). The user's step
  3 on the laptop covers it.
- Sand Escape loops (`escape-loop-sand-{before,after}`): 15/15 each.
- `scripts/coord/check-product-names.sh linux/T-042`: clean.

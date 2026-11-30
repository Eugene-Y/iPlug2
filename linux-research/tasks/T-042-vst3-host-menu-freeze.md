# T-042 — VST3 host context menu: the editor freezes, and the menu closes on automation

- **Status:** review-done (review round 2 approve, 2026-11-30)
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

## Fix (commits ac021e75b, ae88b1c04)
- `IGraphicsLinux::HandleButton`: around `OnMouseDown`/`OnMouseDblClick`, when the HostLoop is host-driven, a
  `HostGLibTimeout` (new `IPlug/Linux/IPlugLinuxHostGLibTimeout.h`) puts a timeout on the host process's **default
  GLib main context** at the editor's frame interval. GLib is found with `dlopen("libglib-2.0.so.0", RTLD_NOLOAD)` +
  `dlsym`: never linked, never loaded; without it `Start()` does nothing. A callback on another thread than the one
  that started it touches nothing and keeps the source. The timeout re-arms itself an interval after each callback
  ends (see Log: a repeating source starved SWELL's timers).
- Settling (review R1): ticks do nothing for the first 750 ms counted from the first callback, which comes with the
  nested loop's first iteration, i.e. when the menu has opened. SWELL ignores focus-in events of the menu's owner
  window for 500 ms after `TrackPopupMenu` starts (`swell_ignore_focus_oswindow_until`); the focus the click gave
  the FX window must be handled within that time, or SWELL takes it as the focus and its menu focus check closes the
  menu. Heavy frames in that window delayed that handling. Counting from the mouse-down instead does not work: a
  first menu can take long to build, and 500 ms from the mouse-down failed the first menu of 4 of 6 runs under load
  (Log).
- The tick (`OnNestedHostLoopTick`) runs `HostLoop::RunOverdueTimers()` (new: each registered timer whose interval
  has passed since it last ran, on the calling thread; fd watches wait; host-driven backends only) and then draws
  dirty controls. Timers the host keeps servicing at their interval are never overdue; a host that services its
  IRunLoop in its menus more slowly than that gets the difference from us (harmless: `mLastRunMs`, `mInCallback`).
- While inside the mouse-down (`Impl::mInMouseDown`): `OnDisplayTimer` only draws (no X events, no focus/editing
  state, tooltips, drop/drag idles); `ProcessXEvents` only moves what the socket holds into Xlib's queue
  (`XEventsQueued`), and the drain around the mouse-down handles those events after it.
- The editor can be destroyed inside the mouse-down (T-040): the tick checks the open token before touching the
  editor, and the timeout object lives on `HandleButton`'s stack; the flag is cleared only if the editor still exists.

## Evidence (`evidence/t042/`, probes `scripts/probe/t042/`)
- `menu-freeze.sh` (held right-click, screenshots f01/f02/f03 1 s/2 s/4 s after it with the menu open, pixel diff
  of the editor, focus, defer callbacks per second): before, every variant 0 changed pixels (`before-ctl-{none,lua,env}`,
  `before-sand-{none,lua,env}`, `vm-before-sand-env`); after (final build): IPlugControls 9632/7068 (none:
  OnIdle-fed displays) and 15170/24452 (env), Sand 2314/930 (lua) and 2606/920 (env), VM (GNOME) 799/427. Strips:
  `before-sand-env/strip-f01-f02-f03.png` (comp knob frozen at 0.4) vs `after-sand-env/strip-f01-f02-f03.png`
  (0.8 → 0.3 → 0.4 under the menu); `before-ctl-env/strip-f01-f02.png` vs `after-ctl-env/strip-f01-f02.png`. The
  menu stays open and Escape closes it in all of them.
- `after-ctl-calls/calls-during-menu.txt`: gdb counts on the main thread during the menu.
- `defer-rates.txt`, `rate-ctl-no-menu.txt`: REAPER keeps running its own timers during the menu (defer callbacks
  per second): Sand 29–31 before, 24–28 after; IPlugControls (1024×768 llvmpipe redraws) 12–17 during the menu, 15
  with its editor open and no menu — the menu loop is as responsive as REAPER is with that editor anyway.
- `load-repeating-vs-rescheduled.txt` (8 busy loops in the container): with a plain repeating GLib timeout the menu
  stopped closing on Escape 3/3 and defer callbacks stopped (SWELL timers starved); with the re-arming timeout 3/3
  close and defers keep running. `load-sand-{before,after}`: same check on Sand.
- `escape-loop-*`, `after-escape-*`, `vm-escape-sand-*` (`menu-escape-loop.sh`, open + Escape under an envelope):
  see Log for the totals.
- `load-r2/summary.txt` (`load-escape-compare.sh`, 5 busy loops, before/after alternated, 8 runs each, the review's
  R1 acceptance): menus open as reliably as before the change (before 49 opened / 4 failed, after 52 / 5; under this
  load REAPER misses some menus by itself). `load-settle-from-mousedown-500-vs-1000.txt`: the variants that led there.
- `defer-close-after-asan` (T-040's `defer-close.sh`, Sand ASan, final build): editor destroyed inside `popup()` while
  our timeout is attached: REAPER alive, editor reopens, no ASan report.
- `no-glib-host` (`no-glib-host.sh`: the minimal CLAP host, X11 + libdl, GLib not in `/proc/<pid>/maps` before or after;
  left, held right, double click and a drag in the editor): host alive, exit 0, editor drawn (n02).
- Regressions: `regress-host-loop-effect-{vst3,clap}` (`host-loop-test.sh`, IPlugEffect Debug) PASS;
  `regress-churn-vst3` (`editor-churn-test.sh`, IPlugControls, 40 cycles) PASS.
- `vm-alt-f4-*`: symptom 3.

## For the laptop (REAPER 7.86 x86_64, GNOME/X11), with new x86_64 archives
Both Sand and Gneiss VST3, each in turn:
1. Play a project with an envelope on one parameter; right-click that parameter's control. Expect: the knob/value
   follows the envelope while the menu is open (from about half a second after it opens); meters keep moving.
2. Keep the menu open ≥ 10 s during playback. Does it close by itself? If yes, note the product, the parameter, and
   when: right after opening (within ~1 s), or later when the automated value changes. Then open the same menu from
   REAPER instead of the editor (the track's FX parameter control in the TCP, or the FX window's "Param" button →
   the parameter) on the same automated parameter and, if a non-iPlug VST3 is installed, on one of its automated
   parameters. If those close too, it is REAPER 7.86's behaviour.
3. Escape and a click outside close the menu; choosing an item (e.g. "Show track envelope", MIDI CC → Learn) works.
   Then, while the project plays, right-click quickly several times on different controls of the larger editor
   (Gneiss): every right-click opens the menu.
4. Alt+F4 with the menu open: expected to do nothing (REAPER's own menus behave the same); no crash.

## Open
- Symptom 2 needs the laptop (REAPER 7.86): see above.
- Web-view editors (`IPlugWebView_linux.cpp`) still freeze during a host menu: the pump lives in IGraphicsLinux only.
- A host that polls our X fd level-triggered inside its own nested loop could spin while events wait in Xlib's queue
  (`XEventsQueued` reads only while that queue is empty); the same holds, already before this change, when the
  mouse-down came from the fd callback (`Run`'s `mInCallback` guard skips it). Not REAPER (it does not service the
  IRunLoop there); no such host known.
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

- 2026-11-30, review round 1 fixes (code commit ae88b1c04):
  - R1: ticks wait 750 ms after the nested loop's first iteration (mechanism and numbers in Fix and Evidence). The two
    unexplained missed opens of 2026-11-29 fit this mechanism. Tried
    first: the first tick 500 ms after the mouse-down (failed the first menu of a fresh REAPER in 4 of 6 runs under
    load: a first menu takes long to build, so 500 ms from the mouse-down ends inside SWELL's grace), and 1000 ms after
    the mouse-down (as reliable as before). Counting from the loop's first iteration is the robust form of the latter.
    The review's prototype numbers and my first loaded runs (8 busy loops) also showed the before build missing menus
    under heavy load; the acceptance therefore compares alternated runs at 5 busy loops (`load-r2`).
  - R2: the timeout starts only on a host-driven loop; on a foreign thread the callback returns TRUE without touching
    members. R3: comment says what the read-only path guarantees; the spin case is under Open. R4: comment fixed.
    R5: Fix reworded. R6: laptop steps cover both products and tell "closes right after opening" from "closes on
    automation". R7: `scripts/probe/t042/load-escape-compare.sh` (committed; the repeating variant's recipe in its
    header).
  - Re-run on the final builds: `after-*` evidence, escape loops (IPlugControls 3 × 15/15, Sand 15/15), T-040
    defer-close with ASan (clean), no-GLib host (alive, no GLib), VM/GNOME: menu-freeze (drawing, menu stays, Escape
    closes) and escape loops before 20/20, after 20/20; one more VM after run failed its very first round (the
    first right-click after starting playback left no menu, `vm-after-escape-sand`), not seen again in the 20.

- 2026-11-30: review round 2: **approve**, no major or minor finding left (d857d6ef9). Hand-over: code commits
  ac021e75b, ae88b1c04; docs/evidence 498305b18, d436b5b61; reviews b74d1fb2d, d857d6ef9. Evidence `evidence/t042/`,
  probes `scripts/probe/t042/`. Open points under Open; laptop steps above. Containers removed, locks released,
  worktree left in place.

## Review round 1
Independent reviewer, fresh context, commits ac021e75b + 498305b18. **Verdict: changes requested** — one major
finding (R1, a regression the change introduces under a heavy tick); the rest is minor/nit. Re-run outputs (RESULT
files, probe variants, the prototype diff) are in `evidence/t042/review-r1/`; screenshots stay in
`build/t042r-review/` (git-ignored). Container `t042r` (removed afterwards); the VM was not used.

What was checked:
- **Scope / §2:** only `IPlug/Linux/IPlugLinuxHost{Loop.{h,cpp},GLibTimeout.h}` and `IGraphics/Platforms/IGraphicsLinux.{h,cpp}`;
  no shared file, so no mac/win build is affected. `check-product-names.sh linux/T-042`: clean. Own Debug build of
  IPlugControls VST3+CLAP from the worktree (`build/t042r-ctl`): PASS, no warning from the changed files. `readelf -d`
  NEEDED of that `.vst3`/`.clap` and of `t042-sand-after` Sand.so: libX11, libm, libc, ld-linux only — no GLib, no GTK.
  Style: 2-space, mCamelCase, WHY-only comments (one stale, R4).
- **Code:** `RunOverdueTimers` terminates (a timer that ran has `mLastRunMs >= now`; a timer added in a callback runs
  once), the restart after each callback is safe against removal (`Run` deletes a removed entry, the list no longer
  holds it), no unsigned underflow (`mLastRunMs + mIntervalMs <= now`), re-entry blocked by `mInCallback`. The open
  token is checked before `this` is touched in the lambda and in `OnNestedHostLoopTick`; the timeout object is an
  ancestor stack frame of every callback, so it cannot die inside one; `CloseWindow` resets the whole `Impl`, so
  `mInMouseDown` cannot stay set across a close/reopen inside the menu; no X input is dispatched and no focus code
  runs while it is set. The other instance timers that now run inside a mouse-down (IPlugTimer/OnIdle, the dialogs'
  poll, an `IWebViewControl`'s poll and focus check) move no X focus as far as I can see (the web view's
  `CheckFocus` only sends XEMBED focus-out when the focus is on another top level, which SWELL's menu is).
- **Evidence opened:** `before-sand-env` vs `after-sand-env` strips (knob frozen at 0.4 vs 0.9 → 0.1 → 0.5 under the
  menu), `before-ctl-env` vs `after-ctl-env` strips, `vm-alt-f4-sand/a02` and `vm-alt-f4-reaper-own-menu/a02` (menu
  still open after Alt+F4, also REAPER's own), `no-glib-host/n02` (editor drawn), `defer-close-after-asan/d02`, `d04`.
  They show what the task says. RESULT files and the escape-loop totals match the Log.
- **Re-run:**
  - `menu-freeze.sh` env, before vs after: Sand 0/0 vs 3034/651 changed pixels; IPlugControls 0/0 vs 20459/11932;
    menu open 4 s and closed by Escape in all four (`review-r1/freeze-*`; strips in `build/t042r-review/freeze-*`
    opened: Sand's comp knob and IPlugControls' caption/slider move under the menu).
  - `menu-escape-loop.sh` env, after builds: IPlugControls 3 × 15/15, Sand 15/15 (`review-r1/escape-*`).
  - T-040 `defer-close.sh`, Sand ASan (`t042-sand-asan`): REAPER alive, fx count 1, editor reopened, no ASan report
    (`review-r1/defer-close-asan`, d01 opened). Variant with `TrackFX_Delete` instead of the close (instance destroyed
    inside `popup()` with our timeout attached, `review-r1/probes/defer-delete.sh`): REAPER alive, FX gone, no ASan
    report (`review-r1/defer-delete-asan`, d02 opened: "Remove FX").
  - Hold threshold (`probes/menu-escape-loop-hold.sh`, HOLD env): 0.02 s and 0.05 s fail in both builds, 0.065 s
    before failed once (round 6) and after 30/30, 0.08/0.1 s 15/15 both. SWELL's minimum hold is the same for both
    builds, so the 0.15 s harness hold does not explain the Log's missed opens by itself — R1 does.

Findings:
- **R1 (major) — under a heavy tick the parameter menu closes by itself right after opening.** With IPlugControls
  (1024×768 on llvmpipe) and 8 busy loops in the container, an envelope playing:
  - after: 5 escape-loop runs, each ended in a failed round within its first 4 rounds (4 menus opened, 5 failed);
    before, alternated with them under the same load: 2 × 10/10 (`review-r1/load-escape-ctl-{after,before}-*`).
    Single `menu-freeze.sh` under load: before menu open 4 s; after no menu at t+1 s (`load-ctl-*`).
  - Sand under the same load (light editor, small redraw): 40/40 in both builds (`load-escape-sand-*`).
  - Trace (`probes/menu-open-trace.sh`, menu count + X focus every ~20 ms): after, the menu maps, but the X focus
    stays on (or returns to) the FX window, and the menu closes 0.3–0.9 s later — SWELL's focus check
    (`trace2-load-after-*`, `trace-load-after`); before, 8/8 opened and the focus went to the menu
    (`trace-load-before`).
  - Prototype in a scratch copy (`build/t042r-proto-tree`, diff `review-r1/prototype-first-tick-delay.diff`):
    re-arming after max(interval, 2 × tick time) alone did not help (3 runs: 2 opened, 3 failed); adding a first
    tick no earlier than 300 ms after the mouse-down: 26 of 27 rounds opened (10/10, 10/10, 6 then a fail), traced
    4/4 open with the focus on the menu. So the first ticks landing in the menu's open/focus handshake are the cause,
    and that very likely also explains the Log's two missed opens without load.
  - This is the symptom family the task is about (a menu that closes by itself), on configurations users have:
    software GL, an old laptop, a busy project, a large editor. Please keep the menu's opening free of ticks (delay the
    first one, ~300 ms worked here; the duty cap may stay as a guard), re-run the loaded escape loop (IPlugControls,
    before vs after, alternated) as acceptance, and record it in Evidence. Check the remaining 1/27 if it recurs.
- **R2 (minor) — a cross-thread re-arm race with the fallback backend.** With the fallback backend `HandleButton`
  runs on the fallback thread, so `mThread` is that thread; if the host's main thread iterates GLib's default
  context meanwhile, `OnTimeout` runs there, skips the call, but re-arms and writes `mSourceId` while the fallback
  thread may be in `Stop()` / unwinding `HandleButton`: a source can survive pointing at a dead stack frame. Rare
  (a host without IRunLoop/timer-support that runs GLib), but cheap to close: start the timeout only when
  `mLoop->IsHostDriven()` (`RunOverdueTimers` is a no-op otherwise and the draw is thread-gated anyway), and on a
  foreign thread keep the source (`return TRUE`) without touching members.
- **R3 (minor) — the read-only `ProcessXEvents` path reads only once.** `XEventsQueued(…, QueuedAfterReading)`
  reads the socket only while Xlib's queue is empty; after the first queued event, later ones stay in the socket and
  the fd stays readable. A host that polls our fd level-triggered inside its nested loop would spin, when the
  mouse-down came from the display timer. Strictly better than before (input was dispatched re-entrantly) and not
  reached in REAPER; either drain into a local buffer replayed after the mouse-down, or make the comment say what it
  guarantees. Related, pre-existing: if the mouse-down came from the fd callback, `Run`'s `mInCallback` guard skips
  the fd in such a host, which spins the same way — a line under Open.
- **R4 (nit) — stale comment:** `RemoveTimer`'s "Dispatch() deletes it once the callback…" — it is `Run()` now.
- **R5 (nit) — "not double-driven" is too strong.** It holds when the host services a timer at least at its
  interval; REAPER ran our 16 ms timer at ~13 Hz (39 per 3 s), so a host that services IRunLoop inside its menu at
  that rate gets both. Harmless (`mLastRunMs`, `mInCallback`); reword in Fix.
- **R6 (minor) — symptom 2: the analysis covers the framework, not product code.** Convincing that iPlug2 code runs
  nothing during the menu on 7.82 but `setParamNormalized`; the runs used Sand and IPlugControls only. One product
  calls the host from UI paths (Begin/SendParameterValueFromUI/End helpers, morph gestures) and does morph work in
  `OnIdle`, which with this fix also runs inside the menu. Laptop step 2 should run both products, note which one
  (and which parameter) closes, and tell "closes right after opening" (R1-like) from "closes when the automated value
  changes".
- **R7 (nit) — reproducibility:** `load-repeating-vs-rescheduled.txt` comes from `build/t042-load-compare.sh`
  (git-ignored) and the repeating variant's code is not kept; commit the helper or give a one-line recipe.

Symptom 3 (Alt+F4) is convincing: REAPER's own mixer menu behaves identically under Mutter, and T-040's path is
re-checked (above). Laptop steps 1, 3 and 4 are right; add R1's check to step 3 (quick right-clicks on the larger
editor while the project plays).

## Review round 2
Same reviewer, commits ae88b1c04 + d436b5b61. **Verdict: approve.** R1 is fixed, and R2–R7 are addressed; no
major or minor finding left. Outputs are in `evidence/t042/review-r2/`. Container `t042r` was removed afterwards;
the VM was not used.

Code:
- **R1, settle.** The mechanism is confirmed in SWELL's source. `TrackPopupMenu` sets
  `swell_ignore_focus_oswindow_until = GetTickCount()+500` (`swell-menu-generic.cpp`). `swell-generic-gdk.cpp`
  ignores a focus-in on the owner window only until then; a later one sets `SWELL_focused_oswindow`, and the
  menu's focus check closes the menu. So heavy ticks that delay GDK's handling of the click's focus-in past 500 ms
  close it.
  - Counting 750 ms from the first callback, i.e. from the nested loop's first iteration, which comes after
    `TrackPopupMenu` set the grace, leaves a margin over the grace.
  - The callbacks before the settle do no work.
  - The lambda's `&nestedLoopSince` is declared before the timeout, so it outlives it.
- **R2.** The timeout starts only on a host-driven loop. A foreign-thread callback returns TRUE and writes nothing;
  it still reads `mThread`, which is immutable while the source exists — acceptable.
- **R3/R4/R5** comments and Fix wording are now accurate; the spin case is listed under Open.
- **R6** laptop steps: both products, and "right after opening" vs "on automation". **R7:**
  `load-escape-compare.sh` is committed, and its header holds the recipe for the repeating variant.
- My Debug rebuild of IPlugControls VST3+CLAP from the final tree (`build/t042r-ctl`) passes with no warnings from
  the changed files.

Re-run:
- **Loaded comparison** (`load-escape-compare.sh`, LOAD=8, before/after alternated, 4 runs each, `review-r2/load8`):
  - before: 31 menus opened, 2 runs ended in a missed menu (round 3, round 10);
  - after: 27 menus opened, 2 runs ended in a missed menu (round 1, round 7);
  - in round 1 the after build had missed a menu early in every run (5/5).
  - The after-1 miss had REAPER's evaluation "About" nag still on screen (`after-1/round1.png`), so it is a harness
    artifact.
  - "REAPER DEAD" in some of these RESULT files, including runs that completed 10/10 (before-4, after-4), comes from
    the harness's pid check under load, not from a crash.
  - Today the before build also misses menus under this load, unlike my round-1 20/20. That agrees with the author's
    `load-r2`: under heavy load REAPER drops some menus by itself, and the after build now does so at the same rate.
- **Focus trace** under 8 busy loops (`review-r1/probes/menu-open-trace.sh`, `review-r2/trace-load-after`): 8/8
  menus opened, and the X focus went to the menu in every round. In round 1, the same trace closed menus within
  0.3–0.9 s.
- **`menu-freeze.sh` env**, final IPlugControls without load: the menu stays open 4 s, 12834/24972 changed pixels
  under it (f02 opened: menu shown, controls moved), and Escape closes it.
- **T-040 `defer-close.sh`** with ASan Sand (`build/t042-sand-asan`): REAPER alive, editor reopens, no ASan report.
  That build's .so is dated 9 minutes before the code commit; per the author it was built from the final code.

Note, no change requested: the VM after-run that missed its very first right-click (`vm-after-escape-sand`) is a
single event, and with the settle we do no work in that window. Laptop step 3 covers it.

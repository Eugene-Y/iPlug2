# T-040 — VST3 host context menu: item targets outlive the editor

- **Status:** review-done (round 2 approve, 2026-11-29)
- **Owner:** coordinator session (real-hardware test findings, 2026-11-29)
- **Branch/worktree:** `linux/T-040` from `hvoya-linux`, `/Volumes/Storage/code/IPlug2-T-040`
- **Depends on:** —
- **Scope:** shared code `IGraphics/IGraphics.{h,cpp}`, VST3 only (`VST3_API || VST3C_API`); affects mac/win too. The
  user approved fixing it in shared code (2026-11-29: «чини в общем»).

## Problem
Real-hardware test (ASUS laptop, Ubuntu 24.04 GNOME/X11, REAPER 7.86 x86_64, Sand 1.1.10 VST3): REAPER crashed with
SIGSEGV after the user pressed Alt+F4 while REAPER's parameter context menu (`IComponentHandler3::createContextMenu`)
was open over Sand's editor. Core dump analysis (symbols from the release's debug-symbols archive):
- stack: `VST3RunLoopHandler::onFDIsSet` → `IGraphicsLinux::ProcessXEvents` → `HandleButton` →
  `IGraphics::PopupHostContextMenuForParam` (IGraphics.cpp, the `pVST3ContextMenu->release()` after `popup()`) →
  REAPER's menu destructor → call to address 0;
- REAPER's menu held 21 items (272-byte records: `IContextMenu::Item` + target). Items 0–10 are REAPER's own (their
  target is intact); items 11–20 are the plug-in's ("comp stages"-style title + the MIDI CC submenu), and their target
  was the `IControl` itself — freed by the time the menu was destroyed (its vtable slot read 0): use after free.
- `popup()` runs a nested event loop; the editor (and every control) was destroyed inside it, the menu was destroyed
  after it and released targets that no longer existed.

## Fix
`PopupHostContextMenuForParam` passes a separate ref-counted `HostContextMenuTarget` (FObject + IContextMenuTarget)
instead of the control. The target holds a `weak_ptr` to the editor (`IGraphics::mSelfForHostMenus`, a
`shared_ptr<IGraphics*>` that dies with the editor) and forwards `executeMenuItem` to the control only while the editor
exists and the control is still attached (`GetControlIdx`). Nothing after `popup()` touches the editor.
`IControl` keeps its `IContextMenuTarget` base (public API; now unused by iPlug itself).

## Evidence
- **The crash, before and after** (`evidence/t040/defer-close-{before,after}/`, probe
  `scripts/probe/t040/defer-close.sh`, found by the round-1 reviewer): REAPER runs `reaper.defer` callbacks inside the
  parameter menu's modal loop, so a deferred `TrackFX_Show(t,0,2)` armed just before the right-click closes the FX
  window — and destroys the editor — while `popup()` runs (d01 menu open, d02 window gone, status bar "Close FX
  config"; in the before run d02 is black because REAPER is already dead). Sand VST3 (Sand-linux 95be3b0, ASan) in
  Docker REAPER 7.82:
  - before (built against a copy of this tree whose `IGraphics/` is a real copy — not symlinks, or GCC follows them
    and includes both `IGraphics.h` — with `hvoya-linux`'s `IGraphics.{h,cpp}`; `build/t040r-iplug-before`, Sand built
    with `IPLUG2_DIR=` that copy into `build/t040r-sand-before-asan`): REAPER DEAD, ASan SEGV with the
    real-hardware stack — `PopupHostContextMenuForParam` → REAPER's menu destructor (`asan.log`);
  - after (this branch, `build/t040-sand-asan`): REAPER alive, FX still there, the editor reopens (d04), no ASan
    report.
  - Lifetime order (`evidence/t040/review-lifetime/gdb.out`, reviewer's gdb run on the 954b241e4 build; R3/R4 do
    not change lifetimes): `~IGraphics` from
    `IPlugVST3View::removed` first, then `~HostContextMenuTarget` from our `IPtr` at the end of
    `PopupHostContextMenuForParam`: the editor died inside `popup()`, and the target was the last thing freed.
- **Menus still work** (`evidence/t040/sand-items/`, same ASan build of this branch): e02 menu with REAPER's and Sand's
  items; e03/e04 MIDI CC → Learn chosen → the next menu reads "Learning" (`executeMenuItem` arrives through the new
  target); e05 "Show track envelope" checked and its lane shown (REAPER's items); then a WM_DELETE_WINDOW to the FX
  window with the menu open, reopen, delete the FX: REAPER alive, no ASan report.
- `evidence/t040/before-vst3/` (IPlugControls, before the fix): shows only that under openbox a WM_DELETE_WINDOW closes
  REAPER's menu before the FX window. It could not show the bug anyway: IPlugControls' controls add no menu items of
  their own, so no control is ever an item target.
- macOS: IPlugEffect macOS-VST3 and macOS-CLAP Debug build (`CODE_SIGNING_ALLOWED=NO`, all paths in the scratchpad),
  exit 0, no warnings from IGraphics.{h,cpp}; `.rc_mac` files unchanged.

## Open
- Optional: Alt+F4 with the menu open on GNOME (the laptop's original trigger) once new x86_64 archives are on it.
- Address reuse (review R2): `GetControlIdx` proves that a control lives at that address, not that it is the same
  one; a control removed and another allocated at the same address while the menu is open would get the choice. Far
  narrower than the use-after-free fixed here; accepted.
- mac/win hosts not tried (same code path): CROSS_PLATFORM_FINDINGS T40-1.

## Log
- 2026-11-29: lock taken, worktree created; probe + fix + Docker/mac checks; commit 954b241e4.
- 2026-11-29: review round 1 (below): approve; R1 evidence rewritten with the deferred-close probe (before: crash,
  after: clean), R2 under Open, R3 `>= 0`, R4 member comment shortened, R5 → CROSS_PLATFORM_FINDINGS T40-1; commit 7aae31a38.
- 2026-11-29: review round 2 (below): approve; its three optional nits folded into Evidence. Hand-over: commits
  954b241e4, 7aae31a38 and this one; evidence `evidence/t040/`; open points under Open.

## Review round 1
Independent reviewer, fresh context, commit 954b241. **Verdict: approve.** No major finding; R1 is an evidence/doc
update the author should still make before hand-over.

What was checked:
- **Linux build** re-run: `build/t040-review`, IPlugControls-vst3 and -clap Debug: `RESULT … PASS` for both; the only
  warnings are the VST3 SDK's own `-Wformat` in fstring.cpp/ustring.cpp, none from IGraphics.
- **Crash path reproduced in Docker, before and after.** REAPER runs `reaper.defer` callbacks inside the parameter
  menu's modal loop, so a deferred `TrackFX_Show(t,0,2)` destroys the editor *inside* `popup()` under openbox too.
  The reviewer built Sand (Sand-linux 95be3b0) with ASan against a copy of this tree whose `IGraphics.{h,cpp}` are
  `hvoya-linux`'s (`build/t040r-iplug-before`, `build/t040r-sand-before-asan`) and ran the identical steps:
  - before: ASan SEGV, REAPER dead, the real-hardware stack exactly (`onFDIsSet` → `ProcessXEvents` → `HandleButton`
    → `OnMouseDown` → `PopupHostContextMenuForParam` at the `pVST3ContextMenu->release()` after `popup()` → REAPER)
    — `build/t040-review-shots/before/asan.log`, `b01-menu-armed.png`;
  - after (`build/t040-sand-asan`): REAPER alive, no ASan report, FX count still 1, the editor reopens
    (`build/t040-review-shots/after/a01…a03`), FX delete afterwards fine. gdb on this run: `~IGraphics` (from
    `IPlugVST3View::removed`) fires first, then `~HostContextMenuTarget` from the `IPtr` destructor inside
    `PopupHostContextMenuForParam` whose `this` is the already destroyed IGraphics — i.e. the editor died inside
    `popup()`, REAPER had already released its references, and the target was the last thing freed, safely.
- **Ref counting**: `new` → 1, `owned()` adopts, the host's `addItem`/menu destruction add and drop their own
  references, the `IPtr` drops ours at scope end. Same contract as the SDK's own example in `ivstcontextmenu.h`
  (which even releases before `popup()`), so it holds for any host that follows the SDK. A host that calls
  `executeMenuItem` after `popup()` returns (asynchronous menus) is now safe too: the target lives, the weak check
  decides.
- **Nothing touches `this` after `popup()`**: only the host menu's `release()`, the target `IPtr`, the
  `std::function` destructor; `OnMouseDown` returns straight after; `IGraphicsLinux::HandleButton` does nothing after
  `OnMouseDown`, `ProcessXEvents` checks its own `open` token; the mac view's `mouseDown:` also does nothing after.
- **ODR/layout**: the member is under the same guard as IControl's `IContextMenuTarget`/`FObject` bases, which already
  make the layout depend on the API define; IGraphics sources are compiled per format target (CMake INTERFACE
  sources, Xcode per-target defines), so every TU in a binary agrees.
- **mac/win**: same behaviour while the editor and control exist (`executeMenuItem` → `OnContextSelection(tag)`, as
  IControl's own override did). Container children are attached to `mControls` (`IContainerBase::AddChildControl`),
  so the `GetControlIdx` check does not drop their items. macOS compile not re-run (the task's result is plausible
  for a change that compiles cleanly with GCC; no Apple-only code touched).
- **Evidence screenshots** opened: `before-vst3/m01–m03` and `sand-items/e01–e06` show what the Evidence section says.

Findings:
- **R1 (minor) — evidence and Open are out of date.** The task says the crash path is not reachable under openbox and
  needs GNOME; the deferred-close probe above reaches it deterministically in Docker. Also, `before-vst3` could not
  have shown the bug regardless of the WM: IPlugControls' controls add no items of their own (m01 lists only
  REAPER's), so no IControl was ever passed as a target. Please add the deferred-close probe as a script under
  `scripts/probe/t040/`, move the before/after artifacts into `evidence/t040/`, say what `before-vst3` does and does
  not show, and shrink Open to "Alt+F4 on GNOME, optional".
- **R2 (nit) — address reuse.** `GetControlIdx(mControl)` proves an IControl lives at that address, not that it is
  the same one: a control removed and another allocated at the same address while the menu is open (a layout
  rebuild from a timer) would receive the selection. Much narrower than the use-after-free fixed here; acceptable,
  but worth one line under Open.
- **R3 (nit)** — `> kNoValIdx` compares a *control* index against the *value*-index sentinel; `>= 0` (or `!= -1`,
  what `GetControlIdx` returns) reads truer.
- **R4 (nit) — said twice.** The class comment in IGraphics.cpp and the member comment in IGraphics.h both explain
  that host menus keep targets past the editor. Keep the reason once (the class); the member comment can say only
  what it is for, e.g. "Expires with this editor; host menu item targets hold it weakly."
- **R5 (nit, no change requested)** — IControl still derives from `IContextMenuTarget`/`FObject`; nothing in iPlug2
  passes a control as a target any more. Kept for API compatibility, which is right, but plug-in code that passes an
  IControl to a host menu itself would still have the old hazard: one line in CROSS_PLATFORM_FINDINGS.

## Review round 2
Same reviewer, commit 7aae31a38. **Verdict: approve.** All round-1 findings are addressed; no major or minor finding
left.

Re-checked:
- **R1**: `scripts/probe/t040/defer-close.sh` re-run by the reviewer in its own container (t040r, removed afterwards)
  on both Sand ASan builds, output in `build/t040-review2/{before,after}`. Before (`build/t040r-sand-before-asan`):
  `REAPER DEAD`, ASan SEGV at the `release()` after `popup()` (IGraphics.cpp:1520 of the pre-fix file). After
  (`build/t040-sand-asan`, objects newer than the R3/R4 source edits): `REAPER alive`, fx count 1, the editor
  reopens, `asan.log` empty. The committed `evidence/t040/defer-close-{before,after}` match (screenshots opened:
  d01 menu open with Sand's items in both; after d02 window gone with "Close FX config", d04 reopened). Evidence
  and Open now say what they show; `before-vst3` is described correctly.
- **R2**: one line under Open, accepted. **R3**: `>= 0`. **R4**: header comment says only what the member is for; the
  reason stays once, on the class. **R5**: CROSS_PLATFORM_FINDINGS T40-1 is accurate.
- Diff since round 1 is only those two source lines plus docs/evidence/probe; nothing else in shared code changed.

Nits (optional, no re-review needed):
- Evidence says "d01 menu open, d02 window gone, status bar Close FX config" for the probe in general; in
  `defer-close-before` d02 is a black screen because REAPER is already dead by then. Say so for the before run.
- `review-lifetime/gdb.out` was recorded on the 954b241 build; R3/R4 do not touch lifetimes, so it still holds, but a
  word saying which build it is avoids the question.
- The before build has no recipe in the repo: one line (copy of the tree with `hvoya-linux`'s `IGraphics.{h,cpp}`;
  the `IGraphics/` dir must be a real copy, not symlinks, or GCC follows the symlinked headers into the real
  directory and includes both `IGraphics.h` versions) lets the next person rebuild it.

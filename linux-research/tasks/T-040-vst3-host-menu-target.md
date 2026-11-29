# T-040 — VST3 host context menu: item targets outlive the editor

- **Status:** in progress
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
- `evidence/t040/before-vst3/`: IPlugControls VST3 (Debug, before the fix) in Docker REAPER 7.82 + openbox: a
  WM_DELETE_WINDOW to the FX window while the menu is open (`scripts/probe/t040/ctx-close.sh`, `wm-delete.c`) closes
  the menu first; REAPER closes the FX window only after `popup()` returned → the crash path is not reached under
  openbox. The laptop's GNOME/Mutter reached it; needs the VM (GNOME) or the laptop to reproduce.
- `evidence/t040/sand-items/` (Sand VST3 from `Sand-linux` 95be3b0, ASan build, against this branch, Docker REAPER):
  e02 menu with REAPER's and Sand's items; e03/e04 MIDI CC → Learn chosen → the next menu reads "Learning" (the new
  target delivers `executeMenuItem`); e05 "Show track envelope" checked and the lane shown (REAPER's items work);
  close request while the menu is open, reopen, delete the FX: REAPER alive, no ASan report.
- macOS: IPlugEffect macOS-VST3 and macOS-CLAP Debug build (`CODE_SIGNING_ALLOWED=NO`, all paths in the scratchpad),
  exit 0, no warnings from IGraphics.{h,cpp}; `.rc_mac` files unchanged.

## Open
- Reproduce before/after on GNOME (VM or the laptop): Alt+F4 while the menu is open.
- Same code path on mac/win (CROSS_PLATFORM_FINDINGS): not tried in a mac/win host.

## Log
- 2026-11-29: lock taken, worktree created; probe + fix + Docker/mac checks (this file).

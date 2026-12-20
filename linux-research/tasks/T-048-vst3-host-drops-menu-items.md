# T-048 — Bitwig drops the plug-in's items from the VST3 parameter menu

- **Status:** merged (coordinator, 2026-12-20; independent review, fixes applied)
- **Owner:** coordinator, 2026-12-20
- **Branch/worktree:** `linux/T-048` from `hvoya-linux`, `/Volumes/Storage/code/IPlug2-T-048` (removed after merge)
- **Depends on:** T-040 (host menu target lifetime)
- **Scope:** `IGraphics/IGraphics.{h,cpp}` (shared, VST3 on every platform), `scripts/probe/t048/menu.sh`.

## Problem (laptop, Bitwig 6.1.10 Linux, 2026-12-20)
A right click on a Gneiss/Sand knob in VST3 shows only Bitwig's items (Add Automation Lane, Set To Default, Map to
Controller or Key…, modulation routings): the MIDI CC submenu is missing. `PopupHostContextMenuForParam` adds the
control's items to the host's `IContextMenu` with `addItem`; Bitwig ignores them. CLAP draws its own menu: complete.

## Change (`b21649ba7`, review fixes `3d549ec07`)
- One walker (`WalkAsHostMenu`) numbers the control's menu as a VST3 host receives it (a tag per item, separators
  and submenu ends included); both paths use it, so a control's `OnContextSelection` gets the same numbers.
- If the host's item count did not grow after `addItem` (it kept none), the host menu is released without `popup()`
  and the plug-in shows its own menu (`DoCreatePopupMenu`, as CLAP), built in `mHostItemsMenu`: the host's items read
  with `getItem` (groups → submenus; each runs `target->executeMenuItem(tag)`, holding the target and the host menu),
  a separator, then the control's items. Item tags index `mHostItemsMenuActions`.
- `RunHostItemsMenuChoice` (from `SetControlValueAfterPopupMenu`) takes the list and the owner first, ends no
  parameter edit (a right click began none), and runs the chosen action last: a host item may close the editor.
- A host that keeps the items (REAPER) gets its own menu as before.

## Evidence (`evidence/t048/`, Docker REAPER 7.82 aarch64)
- Normal path: REAPER's own menu with Sand's items (`t048-sand`, merge smoke `t048m-menu-sand`).
- Fallback forced in a test build (`hostDroppedPluginItems = true`, not committed): REAPER's items + Sand's in the
  plug-in's menu (`t048f-sand`); "Show track envelope" creates the envelope (0 → 1, `r2-host-item`); MIDI CC → Learn
  reaches the control (reopened menu reads "Learning", `r2-learn`); T-040 `defer-close.sh` with ASan, editor closed
  while the fallback menu is open: no report, REAPER alive (`r2-defer-close`).
- Not verified in Bitwig itself (Docker has none): the laptop pass checks it.

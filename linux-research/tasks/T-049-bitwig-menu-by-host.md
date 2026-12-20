# T-049 — Bitwig hides the plug-in's VST3 menu items it accepted; plug-in items first

- **Status:** merged (coordinator, 2026-12-20), checked in Bitwig on the laptop
- **Owner:** coordinator, 2026-12-20
- **Branch/worktree:** `linux/T-049` from `hvoya-linux`, `/Volumes/Storage/code/IPlug2-T-049` (removed after merge)
- **Depends on:** T-048
- **Scope:** `IGraphics/IGraphics.{h,cpp}` (shared, VST3).

## Finding (laptop, Bitwig 6.1.10, 2026-12-20)
T-048 fell back to the plug-in's menu only when the host's item count did not grow. A diagnostic build (fallback
forced, counts in a disabled first item, not committed) showed Bitwig's count going 8 → 18 after 10 `addItem`s: it
takes and counts the items, then shows only its own. Its items did run from the plug-in's menu. In Sand's 170 px
editor the plug-in's items sat below the host's and the menu did not scroll to them.

## Change (`47b9be59e`)
- The plug-in's menu is also shown when `GetHost() == kHostBitwig` (the user's choice over "always in VST3": other
  hosts keep their own menu). The count rule stays for a host that keeps none.
- Order: the plug-in's items, then a separator and one "Host" submenu with the host's items — short enough for a
  small editor.

## Evidence
- `evidence/t049/` (Docker REAPER, rule forced): menu "param / MIDI CC ► / Host ►"; Host → Show track envelope
  creates the envelope (0 → 1); MIDI CC → Learn → "Learning". Sand's i/? buttons now square and touching.
- Laptop, Bitwig 6.1.10, Sand VST3 x86_64: the same menu; Learn and Host → Set To Default work.

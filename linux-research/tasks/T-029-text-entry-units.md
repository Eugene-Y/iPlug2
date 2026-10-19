# T-029 — Text entry: mac field takes edits; parameters that parse text take any character (S-1)

- **Status:** review next; **shared-code proposal, waits for the user's decision** (mac, win, ITextEntryControl)
- **Owner:** coordinator (chat f91df715), lock `.linux-port-locks/T-029`
- **Branch/worktree:** `linux/T-029` from `hvoya-linux` 7f64696a5, in `/Volumes/Storage/code/IPlug2-T-029`. If approved: merge into `hvoya-linux` and port to `hvoya` (as T-025).
- **Origin:** `CROSS_PLATFORM_FINDINGS.md` S-1, reported by the user 2026-10-19 (Sand on mac: only digits, and not on the first try; CLAP and VST3 alike).

## Root cause
`IGraphicsMac_view.mm`: `createTextEntry` installs `IGRAPHICS_FORMATTER` with a character set (digits `.+-` by param type), and `isPartialStringValid` checked the **whole** partial string. The field opens with the display text ("10.00 kHz"), so any edit (even Backspace) leaves letters and is rejected; only replacing the full selection with a digit passes. Windows (`ParamEditProc`, `WM_CHAR`) and `ITextEntryControl` (Linux, and plug-ins that attach it) filter each typed character instead: editing works there, but units cannot be typed anywhere, although since T-024/T-028 plug-ins parse them (`SetTextToValueFunc`).

## Change (proposal)
- `IParam::HasTextToValueFunc()`.
- mac: the formatter checks only the inserted range (original selection start → proposed cursor); the length limit only stops growth past it; no character set when the param parses text.
- win `WM_CHAR` and `ITextEntryControl::OnKeyDown`: no filter when the param parses text.

## Log
### 2026-10-19
- Linux, Sand (T-024 parser on `flt hz`), REAPER, `scripts/steps/sand-text-entry.txt` (`evidence/t029/`):

| | `flt hz`, typed "1.06 kHz" | `flt res` (no parser), typed "x0.7y" |
|---|---|---|
| before (hvoya-linux, CLAP) | 1.1 Hz (letters dropped) — FAIL | 0.700 |
| after, CLAP | **1.06 kHz** — PASS | 0.700 |
| after, VST3 | **1.06 kHz** — PASS | 0.700 |

- mac: IPlugEffect CLAP, VST3, AUv2 Debug built from this tree (scratchpad paths). APP fails as before: X3 (`IPlugAPP.cpp` imports Cocoa as C++), not this change. Xcode's regenerated `main.rc_mac_dlg` restored after a stash snapshot.
- **Not tested:** typing in the mac field (needs the user: Sand on mac, "10.00 kHz" field — Backspace, digits, "1.06 kHz"); Windows (no build here).

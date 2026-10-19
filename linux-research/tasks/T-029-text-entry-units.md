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

### Review round 1 (independent reviewer)
Scope: bbfc34664 + c96312436 against AGENTS §2, S-1, the Log. Re-ran: Sand CLAP text-entry steps in REAPER (`build/t029r-run`, container `t029r`, removed) — **PASS**, same values as the Log ("1.06 kHz", res 0.700; screenshots e02/e04 checked); IPlugEffect macOS-CLAP Debug via `mac-xcodebuild.sh` into the scratchpad — **BUILD SUCCEEDED**, no new warnings in `IGraphicsMac_view.mm` (the one at :114 is old), no regenerated files left in the tree. Evidence in `evidence/t029/` matches the Log table (base FAIL `flt hz 1.1 Hz`, fix CLAP/VST3 PASS; screenshots opened). VST3/AUv2/APP mac claims not re-run.

**Findings**
- **R1-M1 (major) — the length limit still blocks units on mac and Windows.** `DEFAULT_TEXT_ENTRY_LEN` is 7 (`IGraphicsConstants.h:38`), the plug-in never calls `SetTextEntryLength`, and both native fields enforce it (mac `maxLength`, win `EM_LIMITTEXT`, `IGraphicsWin.cpp:1430`). "1.06 kHz" is 8 characters: on mac the `z` is rejected (8 > 7 and longer than before), on Windows the edit control refuses it. `ITextEntryControl` ignores `length` entirely (`CreateTextEntry`, ITextEntryControl.cpp:518), so the Linux run cannot show this. The headline of the proposal and the user's mac test in "Not tested" will fail as written ("10.5 kHz", "250 ms" fit; "1.06 kHz", "10.00 kHz" do not). Options for the user: the plug-in sets `SetTextEntryLength` on its controls (no framework change); or the framework uses a larger limit when `HasTextToValueFunc()` (e.g. in `IGraphics::CreateTextEntry`); or no limit for such params. At minimum the Log/S-1 must say so. Note also that the 7-char limit was a second cause of S-1 on mac: the old whole-string check rejected Backspace in "10.00 kHz" (9 > 7) even without the character filter; the Root cause section mentions only the filter. The new rule (block only growth past the limit) fixes that part.
- **R1-M2 (major, needs a Windows check) — control characters now reach the multiline EDIT for parsing params.** The old filter returned 0 for every non-digit `WM_CHAR`, including `\r` (Return), Esc, Tab and Ctrl+letter codes. With a parser the filter is skipped, and the field is `ES_MULTILINE` (`IGraphicsWin.cpp:1412`). `WM_KEYDOWN VK_RETURN` only sets `kCommit`; the `WM_CHAR '\r'` that TranslateMessage posts is handled before the commit timer reads `WM_GETTEXT`, so the parser most likely gets "1.06 kHz\r\n" (or the CR/LF is refused only because of the limit). The plug-in's parser trims right, so the value may still be right, but other parsers may not. Esc to a multiline EDIT has a known quirk where it posts WM_CLOSE to the parent. Edits without a param (`mEditParam == nullptr`) already go this way, so this is not a new code path, but parsing params now use it too. Cheap guard: keep dropping `c < 0x20` (except backspace) when the param parses text. Otherwise verify on Windows.
- **R1-m1 (minor) — mac inserted range assumes the field editor puts the cursor after the inserted text.** True for typing, typing over a selection, paste, Backspace/Delete (empty range, no check), and cursor moves (the formatter is not called). Not true for drag-and-drop (the dropped text ends up selected: `proposed.location` = drop start) or undo that re-inserts text. There the loop checks the wrong span: either it misses the dropped text (letters get in → `atof` reads the leading number, like a Windows context-menu Paste today) or it rejects a valid drop. Harmless, but a range from the common prefix/suffix of `origString` vs `*partialStringPtr` would not depend on selection behaviour. Your call; acceptable as is.
- **R1-m2 (minor) — one commit holds two separable decisions:** (a) mac checks only inserted characters plus the length rule — a pure mac bug fix that makes mac match win/`ITextEntryControl`; (b) no filter when the param parses text — a behaviour change on all three. The user may accept (a) without (b). Split into two commits before asking.
- **R1-m3 (minor, pre-existing, from T-024) — NaN.** `StringToValue` returns `Constrain(mTextToValueFunction(str))`, and `Clip` passes NaN through (`std::max/min` with NaN first). Any character now reaches parsers on all platforms, so a parser built on `strtod` reading "nan" is easier to hit. The plug-in's `param_text.hpp` guards it already; the framework doc of `SetTextToValueFunc` could say "must return a finite value". Not caused by this change.
- **R1-n1 (nit)** — `proposedSelRangePtr == NULL` silently skips the filter. AppKit always passes it, so this is fine; a fallback to the whole-string check is not needed.
- **R1-n2 (nit, pre-existing)** — `ITextEntryControl` maps `kVK_SPACE` before the filter, so a space always gets into numeric fields on Linux. That is why the base run read "1.06 " → 1.1 Hz. Not in scope.

**Checked and OK**
- NSFormatter: the extended `isPartialStringValid:proposedSelectedRange:…` is the one the cell/field editor calls on each edit. Its default implementation calls the simple variant, so overriding the extended one alone is right. The old method is fully removed. Returning NO restores the original string and selection. Marked text and dead keys cannot regress: before, any non-digit in the field was rejected anyway. The header (`IGraphicsMac_view.h`) declares only the setters and ivars, which is still consistent.
- Unsigned loop: no underflow when `origSel.location >= proposed.location`.
- maxLength: blocks only growth past the limit, including when the prefilled text is already longer. Slightly more lenient than `EM_LIMITTEXT`, which also refuses a shrinking replacement that stays over the limit. Fine.
- maxValue: unchanged (never set).
- MRC: the set is alloc'd, then retained by the setter, then released — balanced. The no-filter path leaves the ivar nil, and `release` on nil is fine. The formatter is autoreleased and retained by the field.
- Plug-ins without a TextToValueFunc: win and `ITextEntryControl` are identical (the extra condition is true). On mac only the whole-string and length bugs are gone. Typed letters stay blocked; letters in the display text can remain and `atof` reads the leading number, as on Windows already.
- Enum/bool params with a parser: they normally get a popup menu, not a text entry. When they do get one, the parser decides.
- §2: minimal, `#ifdef`-free, `HasTextToValueFunc()` const and doc'd. The one comment in the formatter is a real WHY, the Windows comment is still accurate, no product names in code, style OK.
- Test meaning: `flt res` is 0..1 with default 0.5, and `atof("x0.7y")` = 0. So 0.700 proves the filter still drops letters for a param without a parser, and base FAIL vs fix PASS proves the parser path. Both are Linux-only (ITextEntryControl). They say nothing about the mac/win fields or about the length limit (R1-M1).

**Verdict: changes requested.** The code is correct for what it does. Before the user decides: resolve or document R1-M1, guard or verify R1-M2, and fix the "Not tested" mac instruction ("1.06 kHz" fails at 7 characters unless R1-M1 is addressed). R1-m2 is recommended.

### 2026-10-19 (2) — review round 1 fixes (a9103c59f)
- **R1-M1 (length):** `IGraphics::CreateTextEntry` gives a param that parses text at least `PARSED_TEXT_ENTRY_LEN` (32) characters; the numeric default (7) cut "1.06 kHz" off on mac and Windows. One shared place, every platform. The length limit was also part of S-1 on mac (Backspace in "10.00 kHz" refused for length); the formatter now only blocks growth past the limit.
- **R1-M2 (Windows control characters):** a param with a parser still drops characters below 0x20 except Backspace in `WM_CHAR` (Return and Esc are handled in `WM_KEYDOWN`; the multiline EDIT would otherwise take them into the text). No Windows build here: reasoned, not run.
- **R1-m1:** the mac formatter finds the inserted characters by the common prefix and suffix of old and new text, so any edit (typing, paste, Backspace/Delete, drag-and-drop, undo) is judged by what it inserts.
- **R1-m3:** `SetTextToValueFunc` doc: the function must return a finite value.
- **R1-m2 (split):** when porting to `hvoya`, two commits so the user can take (a) alone: (a) mac formatter (inserted characters only, length blocks only growth); (b) params that parse text: `HasTextToValueFunc`, no character filter (mac, win, `ITextEntryControl`), `PARSED_TEXT_ENTRY_LEN`, the Windows control-character guard, the doc line.
- **New: a mac runtime test of the formatter** (`evidence/t029/mac-formatter/`): `build-and-run.sh` cuts `IGRAPHICS_FORMATTER`'s `@interface`/`@implementation` verbatim out of the tree's `IGraphicsMac_view.{h,mm}` into a small Cocoa program that edits a real `NSTextField` through its field editor (`insertText:`, `deleteBackward:`, selections; the window is never shown). `after.txt` 9/9 ok. `before.txt` (hvoya-linux sources): Backspace in "10.00 kHz" and every edit inside it rejected, typing over the full selection works — exactly the user's report. `createTextEntry` itself (which character set, which length) is not in this test.
- Re-runs: Linux Sand `sand-text-entry.txt` CLAP + VST3 PASS (`evidence/t029/sand-text-entry-fix-r1-*`); mac IPlugEffect CLAP, VST3, AUv2 built.
- Still for the user: typing in the real mac field in a host (Sand: Backspace, digits, "1.06 kHz").

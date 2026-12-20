# T-029 — Text entry: mac field takes edits; parameters that parse text take any character (S-1)

- **Status:** **merged** into `hvoya` 13010c01e (2026-12-20), parts (a) and (b)
- **Owner:** coordinator (chat f91df715), lock `.linux-port-locks/T-029`
- **Branch/worktree:** `linux/T-029` from `hvoya-linux` 7f64696a5, in `/Volumes/Storage/code/IPlug2-T-029`. If approved: merge into `hvoya-linux` and port to `hvoya` (as T-025).
- **Origin:** `CROSS_PLATFORM_FINDINGS.md` S-1, reported by the user 2026-10-19 (Sand on mac: only digits, and not on the first try; CLAP and VST3 alike).

## Root cause
`IGraphicsMac_view.mm`: `createTextEntry` installs `IGRAPHICS_FORMATTER` with a character set (digits `.+-` by param type) and the control's length limit (default `DEFAULT_TEXT_ENTRY_LEN` = 7), and `isPartialStringValid` checked the **whole** partial string against both. The field opens with the display text ("10.00 kHz", 9 characters), so any edit (even Backspace) leaves letters and too many characters and is rejected; only replacing the full selection with a short number passes. Windows (`ParamEditProc`, `WM_CHAR`) and `ITextEntryControl` (Linux, and plug-ins that attach it) filter each typed character instead: editing works there, but units cannot be typed anywhere (and on mac and Windows they would not fit in 7 characters), although since T-024/T-028 plug-ins parse them (`SetTextToValueFunc`).

## Change (proposal; final state after review rounds 1–2)
- `IParam::HasTextToValueFunc()`; `SetTextToValueFunc` doc: the function must return a finite value.
- `IGraphics::CreateTextEntry` (every platform): a param that parses text gets at least `PARSED_TEXT_ENTRY_LEN` (32) characters.
- mac formatter: checks only the inserted characters (common prefix/suffix of old and new text), and the length limit only stops growth past it; no character set when the param parses text.
- Windows `WM_CHAR`: no character filter when the param parses text, except Return, newline, Tab and Esc (handled in `WM_KEYDOWN`; the multiline EDIT would otherwise take them into the text); Ctrl shortcuts keep working.
- `ITextEntryControl::OnKeyDown`: no filter when the param parses text.
- For the `hvoya` port, two commits: (a) the mac formatter fix alone; (b) everything for params that parse text.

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

### Review round 2 (independent reviewer)
Scope: bbfc34664 + a9103c59f (code), c02675d1b (Log, mac formatter test), against round 1, AGENTS §2 and S-1. Re-ran: the mac formatter test (`build-and-run.sh`, scratch dir) — **9/9 ok**, same as `after.txt`. Extended it in a scratch copy with 18 cases (`scratchpad/t029-r2/ext/formatter-test.mm`, output `after-ext.txt`): pasteboard paste of digits and of "3k" in the middle, forward delete, a selection replaced by a longer valid string, a letter equal to its neighbour (diff ambiguity) rejected, a digit equal to its neighbour accepted, a surrogate pair rejected in a numeric field, same-length / growing / shrinking replacements in a text already over the limit, a text exactly at the limit (replace one, append rejected, Backspace then type), a parsing param with "µ", IME marked text then commit, pasteboard paste over all, undo and redo of an insertion — **27/27 ok** on this tree; on hvoya-linux the new cases inside the units text all fail, as expected. Linux: Sand CLAP `sand-text-entry.txt` (`build/t029s-run`, container `t029s`, removed) — **PASS**, "flt hz 1.06 kHz", "flt res 0.700"; e01/e02 screenshots opened (field "10.00 kHz" selected, then "1.06 kHz"); no crashes in gdb logs. mac xcodebuild not re-run (the formatter's `@implementation` compiles in the test; `createTextEntry` is unchanged since round 1's build).

**Round-1 findings**
- R1-M1 — fixed. Every text entry goes through `IGraphics::CreateTextEntry` (IControl.h:2227, :2322, IVNumberBoxControl.h:154, TestTextControl.h:48, PromptUserInput IGraphics.cpp:702); `CreatePlatformTextEntry` is called only from there (IGraphicsLinux forwards to its stand-in `ITextEntryControl`). mac gets `length` via `setMaximumLength`, win via `EM_LIMITTEXT`, `ITextEntryControl` still ignores it (no limit at all, nothing to fix). `WM_GETTEXT` reads up to 256, so 32 fits.
- R1-M2 — guarded, but see R2-M1 and R2-m1. Control flow is right: the `break` in the parser branch leaves `switch (msg)` like the Backspace `break`, so the character reaches `CallWindowProcW`; `return 0` swallows it.
- R1-m1 — fixed. Prefix/suffix bounds are safe (`prefix ≤ min(len, origLen)`, `suffix ≤ min(len, origLen) − prefix`, so no unsigned underflow and `len − suffix ≥ prefix`). The span is always inside the replaced region, and for a pure insertion it is a rotation of the inserted text, so set membership is judged correctly. Surrogate pairs: any surrogate unit fails the digit set, so a pair is rejected even if the diff splits it. No set for parsing params, so IME/marked text is untouched. O(n) per edit on strings of ~10–32 characters.
- R1-m2 — deferred to the port to `hvoya` (two commits); acceptable.
- R1-m3 — doc line added.

**New findings**
- **R2-M1 (major, Windows, one line) — the control-character guard drops non-ASCII characters.** `char c = wParam;` (IGraphicsWin.cpp:664) keeps only the low byte of the UTF-16 code unit, and MSVC `char` is signed. `c < 0x20` is then true for every character whose low byte is 0x00–0x1F or 0x80–0xFF: µ (U+00B5), ° (U+00B0), Ω (U+03A9), many Cyrillic and CJK letters. So for a parsing param "250 µs" or "90°" cannot be typed on Windows, against the proposal's "any character". Fix: test the unsigned value, e.g. `if (wParam < 0x20) return 0;`. The same truncation in the old numeric switch is pre-existing and only lets a few odd code units through (e.g. U+0130 counts as '0'): nit, not in scope.
- **R2-m1 (minor, needs a Windows check) — the guard also swallows the EDIT's clipboard shortcuts.** The EDIT control handles Ctrl+C/V/X/Z (and Ctrl+A in comctl32 v6) in its `WM_CHAR` handler, as codes 0x03/0x16/0x18/0x1A/0x01 (this is how Wine's edit.c does it; Windows behaves the same as far as I know). Dropping everything below 0x20 keeps them dead for parsing params, as they already are for numeric params (the old filter drops any non-digit), so no regression against base — but keyboard paste of "1.06 kHz" is a natural use. Dropping only `'\r'`, `'\n'`, `'\t'` and 0x1B would keep them, and would match the comment, which names only Return and Esc.
- **R2-m2 (minor, task docs) — the sections the user decides from are stale.** "Change (proposal)" still says the formatter checks "original selection start → proposed cursor" (now a prefix/suffix diff) and does not list `PARSED_TEXT_ENTRY_LEN` or the Windows control-character guard; "Root cause" and the S-1 row in `CROSS_PLATFORM_FINDINGS.md` still name only the character filter, not the 7-character limit as the second mac cause. Only the Log (2) has this.
- **R2-n1 (nit)** — `PARSED_TEXT_ENTRY_LEN` (32) equals `MAX_PARAM_DISPLAY_LEN` (32), the longest display text. Defining it as that constant would say why 32 and keep them in step. Optional.
- **R2-n2 (nit)** — the extended formatter cases above are worth copying into `evidence/t029/mac-formatter/formatter-test.mm`; the shipped test covers neither real pasteboard paste nor the over-limit replacements that the new length rule is about.

**Checked and OK**
- §2: shared-code changes are small and `#ifdef`-free; the comments in the formatter, `IGraphicsConstants.h`, the Windows guard and the `IParam` docs are real WHYs and match the code (except the Windows comment's scope, R2-m1); no product names in code; style (2 spaces, `pParam`, const locals) OK; `std::max` is already used in IGraphics.cpp, so no Windows `max` macro trap.
- mac formatter: `maxLength && len > maxLength && len > origLen` blocks only growth past the limit; the over-limit and exactly-at-limit cases behave as intended in the extended test.
- `ITextEntryControl`: with a parser the switch is skipped; Return/Esc/Tab/arrows and Ctrl shortcuts are handled before it, so no control characters get in.

**Verdict: approve after R2-M1** (one line; no further review needed for it). R2-m1 needs a Windows check or the narrower guard; R2-m2 should be fixed before the user decides. The mac test in a real host remains for the user.

### 2026-10-19 (3) — after review round 2 (approve after R2-M1)
- **R2-M1 fixed:** the Windows guard tested `c < 0x20` on a signed `char` holding the low byte of `wParam`, so µ, °, Ω and many Cyrillic/CJK characters were dropped. It now tests `wParam` against Return, newline, Tab and Esc only.
- **R2-m1 fixed** by the same change: Ctrl+A/C/V/X/Z (`WM_CHAR` 0x01/0x03/0x16/0x18/0x1A) reach the EDIT again for params that parse text. Not run on Windows (no build here).
- **R2-m2:** "Root cause" and "Change" above rewritten to the final state; S-1 in `CROSS_PLATFORM_FINDINGS.md` names the 7-character limit as the second mac cause.
- The reviewer's 18 extra formatter cases (paste in the middle, forward delete, longer replacement, surrogate pair, exact limit, µ, IME marked text, undo/redo) are in `evidence/t029/mac-formatter/extended/` (27/27 on this branch, `after-ext.txt`).
- Nit kept: `PARSED_TEXT_ENTRY_LEN` stays its own constant (its meaning differs from `MAX_PARAM_DISPLAY_LEN`, though both are 32).
- **Status: review-done; waits for the user** (decision on (a) and (b), and a typing check in a mac host).

### 2026-12-20 — landed
- Rebased onto `hvoya` (`linux/T-029-on-hvoya`), merged as 13010c01e. The user typed in Sand on mac (REAPER, CLAP and VST3): Backspace and edits inside "10.00 kHz", "1.06 kHz" and "500" work; `flt res` refuses letters. Short units ("2k") are the parser's job: `makeSegmentedParser` takes any start of a unit that names one unit only (hvoya utils, same day).
- Windows still not run.

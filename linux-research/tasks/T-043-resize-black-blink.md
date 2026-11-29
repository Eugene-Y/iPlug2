# T-043 — The editor blinks black while it is resized

- **Status:** in-progress (review)
- **Owner:** T-043 worker (subagent), 2026-11-29
- **Branch/worktree:** `linux/T-043` from `hvoya-linux`, `/Volumes/Storage/code/IPlug2-T-043`
- **Depends on:** —
- **Scope:** Linux only: `IGraphics/Platforms/IGraphicsLinux.cpp`, the attributes of the editor's X window
  (`OpenWindow`). T-042 works in the same file in parallel; `git merge-tree linux/T-042 linux/T-043` merges cleanly.

## Problem
Real-hardware test (laptop finding 1, 2026-11-29: Ubuntu 24.04, X11 GNOME/Mutter, Intel HD 4600 Mesa, REAPER 7.86
x86_64; both products, CLAP and VST3): while the editor is resized by dragging (iPlug's corner resizer and/or the
host window), the editor area blinks black during the gesture; after the gesture it is drawn correctly. Under
XWayland it blinks less often.

## Cause (proven)
The editor's X window had a background pixel (black, `CWBackPixel`) and the default `ForgetGravity`. Every
`XResizeWindow` (the corner resizer: `IGraphics::Resize` → `PlatformResize`; a host resize: `HandleConfigure` →
`OnParentWindowResize` → the same) made the X server discard the contents and fill the whole window with that
background; the editor's next frame comes only at the next display-timer tick (`OnDisplayTimer`, 1/FPS), so the
editor showed solid black in between, for every motion event of the drag.

Proof, by variant, same harness (IPlugEffect CLAP, 60 + 60 corner-drag steps, the editor area grabbed as fast as
possible, `scripts/probe/t043/blink.sh`; Docker = Xvfb + openbox + llvmpipe; VM = GNOME/Mutter X11 composited,
virgl):

| variant | Docker grabs >90 % black | VM grabs >90 % black |
|---|---|---|
| before (black background pixel, ForgetGravity) | 4104 of 11541 | 58 of 828 |
| A: no background (`background_pixmap = None`) | 0 of 50306 | 0 of 759 |
| B: background kept, `bit_gravity = NorthWestGravity` | 0 of 72327 (unpadded area) | 0 of 757 |
| C: A + B | 0 of 32810 | 0 of 738 |
| D: A + draw at the end of `ProcessXEvents` when the size changed | — | 0 of 670 |

B only moves the problem: the old contents survive, but the strip a growing window adds is still filled black
(`exp/B-nw-corner-pad/darkest.png`, up to 2.6 % of the padded area). With the area padded by 240×170 px to cover
what the editor grows into, every fixed variant still has a thin dark strip at the growing edge for a frame (VM max
2.1–2.4 % of the area in A, B, C and D alike; Docker 0.5–0.7 %, the corner resizer's own triangle). D, drawing right
after the resize instead of at the next tick, did not reduce it (VM >1 % grabs: A 26, D 32), so it is not the
editor's frame latency; it is what the host/compositor shows in the newly exposed strip. Hence the smallest fix, A.

## Fix
`13192acb5`: the editor window is created with `background_pixmap = None` (`CWBackPixmap`) instead of a black
background pixel, so the server never paints it; a resized or exposed window keeps showing its last frame (or the
parent's pixels) until the next frame. One attribute, Linux file only.

First open is unchanged: `OpenWindow` already clears to black and swaps right after mapping (for Mesa's drawable
size), so the first visible state is the same black as before (`after/effect-clap-open/sheet.png` vs
`before/…`). On reopen the area now shows REAPER's grey container for a moment instead of black, then the UI. No
garbage in any captured state.

## Evidence (`evidence/t043/`, tables by `scripts/probe/t043/table.sh <dir>…`)
Probes: `scripts/probe/t043/blackframes.c` (XShm grabber: per grab the black share, the darkest grab, optionally every
distinct state), `blink.sh` (REAPER: corner drag / host window resize / idle), `open.sh` (open, close, reopen ×2),
`table.sh`.

Before (hvoya-linux 72d1baa8d) → after (13192acb5), grabs more than 90 % black:

| run | before | after |
|---|---|---|
| Docker IPlugEffect CLAP corner | 4104 / 11541 | 0 / 69891 |
| Docker IPlugEffect VST3 corner | 6131 / 39036 | 0 / 70679 |
| Docker Gneiss CLAP corner | 3180 / 8397 | 0 / 13570 |
| Docker Gneiss VST3 corner | 3147 / 11624 | 0 / 17107 |
| Docker IPlugResponsiveUI CLAP, host window resize (host resize on; its UI is ~55 % black at rest) | 1915 / 5722 | 0 / 17438 |
| VM IPlugEffect CLAP corner | 58 / 828 | 0 / 680 |
| VM Gneiss CLAP corner | 85 / 615 | 0 / 656 |
| VM Gneiss VST3 corner | 148 / 666 | 0 / 617 |
| VM Gneiss CLAP host window resize (host resize off: the editor keeps its size) | 0 / 425 | 0 / 423 |
| idle baselines (Docker IPlugEffect, Gneiss) | 0 | 0 |

Directories: `before/`, `after/` (Docker), `vm/` (VM: `before-*`, `A-*`…`D-*`, `effect-after-*`, `gneiss-{before,after}-*`), `exp/`
(Docker variants A–C). Each run: `summary.txt`, `geometry.txt`, `frames.txt.gz` (time, black share per grab),
`darkest.png`, `before.png`/`after.png` (whole screen).

Regression checks on the fix (Docker):
- `after/controls-clap-p3b/`: `run-gui-test.sh` IPlugControls CLAP with `steps/iplugcontrols-p3b.txt`: RESULT PASS
  (steps, reopen ×5, second instance, drawing on the main thread only); `sheet-key.png` looked at.
- `after/controls-app-p3b/`: the standalone with `steps/iplugcontrols-app-p3b.txt`: every step done, app alive,
  screenshots looked at.
- `after/effect-clap-scale1.5/`: `resize-scale-probe.sh` at REAPER UI scale 1.5, corner drag: 10 resize pairs, no
  loop, the container and the editor end at the same size (789×534), drawn correctly.
- `after/effect-clap-open/` vs `before/effect-clap-open/`: open + close/reopen ×2, every distinct state (`sheet.png`).

## For the user (laptop re-test)
New x86_64 archives built from `hvoya-linux` after the merge. In REAPER on GNOME/X11: open Gneiss and Sand (CLAP and
VST3), drag the corner resizer out and back slowly and fast: the editor should no longer go black during the drag
(a thin dark strip at the growing edge for a frame may remain: that is the host's area being exposed). Also drag
REAPER's FX window edge, and repeat once on the Wayland session.

## Open
- None in the framework. The remaining one-frame strip at a growing edge comes from the host/compositor (unchanged
  by drawing earlier, variant D).

## Log
- 2026-11-29: claimed; worktree + SDKs; Docker reproduction (IPlugEffect CLAP corner drag: 36 % of grabs fully
  black); variants A–D measured in Docker and on the VM (VM lock taken and released twice); fix A committed
  13192acb5; Gneiss (`/Volumes/Storage/code/hvoya/Gneiss-linux`, read only, built into this worktree's `build/`)
  before/after in Docker and on the VM; regression checks above. Next: independent review.

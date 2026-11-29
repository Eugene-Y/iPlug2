# T-043 — The editor blinks black while it is resized

- **Status:** review-done (round 2 approve, 2026-11-30)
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
background pixel, so the server never paints it. Until the next frame (at most 1/FPS), a resized window keeps its
last frame where it had one and the parent's pixels in the grown part; an uncovered part shows whatever the server
left there (on a non-composited server, the covering window's pixels), as any GL window without a background does.
Uncover and minimize/restore were not captured.

`a9e87c6c9` (review R1-1): the Skia CPU path copies only the drawn controls' bounds to the window (GL swaps the
whole frame). With no server fill, a window part outside the drawn bounds shows what the server left there until a
later frame's bounds cover it, and never in a UI whose frames never do. After an Expose (map, resize, uncover) the CPU
path now copies the whole surface once. Probe: a CPU build of IPlugEffect with its panel background and corner
resizer removed (not committed), so its controls leave a strip at the bottom. Without the copy, REAPER's grey shows
in that strip for one state at the reopen (`cpu/noflag-nocorner-open/distinct/025842.png`), black again about 30 ms
later; with it (`cpu/flag-nocorner-open/`) never. The final states are identical: in this UI a later frame covers
the strip, so the copy guards UIs whose frames do not.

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
- `after/controls-app-p3b/`: the standalone with `steps/iplugcontrols-app-p3b.txt` (re-run on a clean screen after
  R1-4, final code): every step done, app alive, screenshots looked at.
- `after/effect-clap-scale1.5/`: `resize-scale-probe.sh` at REAPER UI scale 1.5, corner drag: 10 resize pairs, no
  loop, the container and the editor end at the same size (789×534), drawn correctly.
- `after/effect-clap-open/` vs `before/effect-clap-open/`: open + close/reopen ×2, every distinct state (`sheet.png`).
- `after/effect-clap-corner-r2/`: the final code (both commits), IPlugEffect CLAP corner: 0 grabs black.
- Skia CPU (`build/t043-cpu`, `-DIGRAPHICS_BACKEND=SKIA -DIGRAPHICS_RENDERER=CPU`; Skia libraries cloned from the
  integration checkout's ignored `Dependencies/Build`): `cpu/orig-*`, `cpu/noflag-*`, `cpu/flag-*` (the probe UI
  without a panel background: before, `13192acb5` only, with `a9e87c6c9`), `cpu/final-effect-corner-pad/` (stock
  IPlugEffect, final code: 0 of 23930 grabs black), `cpu/controls-clap-p3b/` (IPlugControls CPU, p3b steps: RESULT
  PASS). `after/r2-sheet-cpu-p3b-and-app.png`: CPU p3b (start, OS popup, two instances) and the standalone re-run.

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
  black in that run; the share depends on the grab rate, the reviewer's run of the same binary had 4 %: the robust
  result is thousands of black grabs per run before, none after); variants A–D measured in Docker and on the VM
  (VM lock taken and released twice); fix A committed 13192acb5; Gneiss (`/Volumes/Storage/code/hvoya/Gneiss-linux`,
  read only, built into this worktree's `build/`) before/after in Docker and on the VM; regression checks above. Next:
  independent review.
- 2026-11-30: review round 1 approve (below). R1-1 fixed in `a9e87c6c9` (whole surface copied after an Expose on the
  Skia CPU path; proven with the CPU probe UI, see Fix); R1-2 Fix text reworded; R1-3 noted in the line above;
  R1-4 standalone re-run on a clean screen. Final code re-checked: GL corner probe, CPU corner probe, CPU p3b PASS,
  standalone p3b. Merges cleanly with `linux/T-042`. Next: review round 2.
- 2026-11-30: review round 2 approve (below). R2-1: the R1-1 paragraph in Fix reworded to what the probe shows (a
  transient strip at the reopen, not a permanent one); R2-2: Log line rewrapped. Status review-done.

## Review round 1
Fresh-context reviewer, 2026-11-30. **Verdict: approve** (no major finding; R1-1 is worth a decision before the
merge, R1-2…R1-4 are wording/notes).

What was checked:
- **Diff** (`13192acb5`): one attribute in `IGraphicsLinux::OpenWindow`, Linux-only file, no mac/win/shared code,
  no product names; the comment is a WHY and accurate. `CWBackPixmap` + `None` is the server default, so it cannot
  BadMatch with a GL visual whose depth differs from the parent's (only `ParentRelative` needs the parent's depth);
  the border-pixel line stays needed. No `XClearWindow`/`XClearArea` in the file depends on a background. The tooltip
  keeps its own background pixel (correct: it is drawn only on Expose). Builds clean from the branch
  (`build/t043r-after`, `dock.sh … IPlugEffect-clap`: PASS, no warning in `IGraphicsLinux.cpp`).
- **Root cause.** Sound for X11: with `ForgetGravity` a resize discards the contents and generates Expose, and a
  window with a background pixel is filled with it by the server at once; the client's next frame comes only at the
  next display-timer tick, so every motion event of a drag showed a full black frame. With `None` the server paints
  nothing: old pixels (our last frame, the parent's in the grown strip) stay until the next frame. Variant B
  (NorthWest gravity) leaving a black strip and D (drawing earlier) not removing the residual strip are consistent
  with this.
- **Evidence.** `table.sh` over `before/ after/ vm/ exp/` reproduces every number in both tables. Looked at:
  `before/effect-clap-corner/darkest.png` (solid black), `after/gneiss-clap-corner/darkest.png` (a normal frame),
  `after/effect-clap-corner-pad/darkest.png` (editor grown mid-drag, drawn correctly: the drag really resizes),
  `vm/gneiss-before-vst3-corner/darkest.png` (black) vs `vm/gneiss-after-vst3-corner/darkest.png` (editor mid-resize,
  drawn), `vm/A-corner-pad` and `exp/B-nw-corner-pad` (the thin dark strips described), `{before,after}/effect-clap-open/
  sheet.png` (first open black in both; reopen grey container instead of black, then the UI; no garbage),
  `after/controls-clap-p3b/sheet-key.png`, `after/controls-app-p3b/a00-start.png`. The probe grabs the right area
  (editor at its opening size from its top-left, inside the editor at every point of an out-and-back drag; pad
  variants for the grown strip); `blackframes.c` counts what it says.
- **Re-run (Docker, container `t043r`, outputs in `evidence/t043/review/`, not committed):**

  | run | grabs >90 % black |
  |---|---|
  | IPlugEffect CLAP corner, before-bin | 2882 / 69079 |
  | IPlugEffect CLAP corner, my rebuild of the branch | 0 / 67739 |
  | same, `GRAB_PAD=240x170` | 0 / 33935 (max 0.5 %) |
  | Gneiss VST3 corner, after | 0 / 15922 |
  | IPlugResponsiveUI CLAP host resize, before / after | 2662 / 13029 → 0 / 14336 |

  IPlugControls CLAP `run-gui-test.sh … iplugcontrols-p3b.txt`: **RESULT PASS**; `review/controls-clap-p3b/sheet-key.png`
  (knob drag, text entry, OS popup, end, reopen, two instances) looked at, all drawn correctly.
- `git merge-tree --write-tree linux/T-042 linux/T-043` and `hvoya-linux linux/T-043`: both clean.
- VM not used (Docker reproduces the before/after contrast; the worker's VM images were checked).

Findings:
- **R1-1 (minor) — the Skia CPU build loses its fill of areas no control draws.** `DrawDirtyControls` puts only
  `rects.Bounds()` with `XPutImage` (`IGraphicsLinux.cpp:998`), not the whole window as a GL swap does. Window pixels
  outside the union of all controls were painted black by the server (on map, on every resize, on every Expose);
  with no background they are now never painted: they show the parent's pixels, and on a non-composited server
  after an uncover the stale pixels of whatever covered them, for good. Only a UI without a full-window background
  control, built with `IGRAPHICS_CPU`, is affected, and T-043 has no CPU-build evidence. Options: on the CPU path put
  the whole frame when everything is dirty (map/resize/Expose); or keep this as a known limit in the task file. The
  CPU path's first open also has no clear like the GL one, so before its first frame it shows the parent instead of
  black (harmless).
- **R1-2 (nit) — Fix text overstates "an exposed window keeps showing its last frame".** On a non-composited server an
  uncovered area shows the covering window's stale pixels (not our frame) until the next tick (≤ 1/FPS); "no garbage
  in any captured state" covers resize/open/reopen only, no uncover or minimize/restore was captured. That one-frame
  stale area is the usual behaviour of GL windows without a background; reword, no code change.
- **R1-3 (nit) — grab counts depend on the grab rate.** The same before binary gave 4104 / 11541 (36 %) in the
  worker's run and 2882 / 69079 (4 %) in mine; the Log's "36 % of grabs" is a per-run figure. The robust result is
  "thousands vs 0" per run. The VM grabs ~60–70/s (≈ the frame rate), so its counts are a coarse sample — still
  58–148 vs 0.
- **R1-4 (nit) — `after/controls-app-p3b/` screens** show REAPER windows from an earlier run still on the Xvfb
  screen behind the standalone; the app itself is drawn correctly, but a clean screen makes the evidence easier to
  read next time.

## Review round 2
Same reviewer, 2026-11-30, on `a9e87c6c9` + `5df81d71c`. **Verdict: approve.** No major finding; R2-1 is a
text correction in the Fix paragraph (no code change).

What was checked:
- **Diff `a9e87c6c9`.** Logic correct: `mWholeFrameDue` starts true (the first frame copies the whole surface, which
  also covers the CPU first open), and is set on the editor's last Expose (`count == 0`). It stays set while drawing is
  skipped (hidden / fully obscured / not dirty), so the copy happens at the first real frame. It is cleared only once
  that copy is done. A ForgetGravity resize always exposes the whole window, so the corner resizer and host resizes
  are covered too. Outside the controls the raster surface is zero-filled, so those parts show black as they did
  with the old background pixel. It is CPU-only (`#ifdef IGRAPHICS_CPU`, both sites), Linux-only, and the comment is
  a WHY. Builds clean: `build/t043r-cpu` (Skia CPU, IPlugEffect + IPlugControls CLAP) and `build/t043r-after`
  (NanoVG GL2 IPlugEffect CLAP), no diagnostic in `IGraphicsLinux.cpp`.
- **Re-runs** (container `t043r`, outputs in `evidence/t043/review/r2/`, not committed), grabs >90 % black:

  | run | result |
  |---|---|
  | GL IPlugEffect CLAP corner, final code | 0 / 64393 |
  | CPU IPlugEffect CLAP corner, final code (stock UI) | 0 / 54521 |
  | same, `GRAB_PAD=240x170` | 0 / 21677 (max 0.2 %) |
  | CPU `t043-cpu-var/orig` (background pixel, panel-less UI) corner | 699 / 45703 (the CPU path blinked too) |

  IPlugControls **Skia CPU** CLAP p3b (my build): **RESULT PASS**. `r2/cpu-controls-clap-p3b/sheet-key.png` looked at
  (knob drag, text entry, OS popup, context menu, reopen, two instances): all drawn correctly.
- **Cover/uncover, non-composited** (`r2/uncover.sh`, an xlogo window over the lower half of the editor, then
  removed; `r2/uncover-sheet.png`): `noflag-nocorner`, `flag-nocorner` and the final CPU build all repaint
  completely. No red or white xlogo pixels are left after the uncover.
- **Evidence:** `after/r2-sheet-cpu-p3b-and-app.png` (standalone now on a clean screen, R1-4 done), the
  `cpu/*-nocorner-open` sheets, and the reworded Fix (R1-2) and Log (R1-3) are fine.
- `git merge-tree --write-tree` with `linux/T-042` (`b74d1fb2d`) and with `hvoya-linux` (`081f60f27`): both clean.

Findings:
- **R2-1 (minor, text): the R1-1 proof cites a frame that does not show the strip, and "for good" is not what this
  probe shows.**
  - `cpu/noflag-nocorner-open/distinct/049540.png` ("the final state") is pixel-identical to
    `cpu/flag-nocorner-open/distinct/049461.png` (ImageMagick `compare -metric AE` = 0). Neither has a grey strip.
  - In the no-flag run, REAPER's grey strip appears only in `025842.png`, one distinct state at the reopen, and is
    black again by `025873.png` about 30 ms later. `049512.png` is a grab taken in the middle of a copy.
  - My uncover test above shows the no-flag build repainting fully too. In this UI a later frame's dirty union
    evidently covers the window, so the defect without the fix is a transient strip at reopen, not a permanent
    one. My round-1 "for good" was a worst case from reading the code, not something observed.
  - The fix stays right: after an Expose every window pixel is undefined, and the whole-surface copy is the minimal
    correct answer. Keep it.
  - Reword the `a9e87c6c9` paragraph to match the evidence: one transient strip at reopen in the probe UI
    (`025842.png`); final states identical with and without the fix; the copy guards UIs whose later frames do not
    cover the window. Drop `049540.png` as proof.
- **R2-2 (nit):** the reflowed first Log bullet now has one line well past the file's wrap width.

# T-046 — Scale readout on the corner resizer

- **Status:** merged (coordinator, 2026-12-07)
- **Owner:** coordinator, 2026-11-30
- **Branch/worktree:** `linux/T-046` from `hvoya-linux`, `/Volumes/Storage/code/IPlug2-T-046` (removed after merge)
- **Depends on:** —
- **Scope:** `IGraphics/Controls/ICornerResizerControl.h` (shared, all platforms), `scripts/probe/t046/readout.sh`.

## Why
The user's request (2026-11-30), to judge text sharpness at a known scale on the laptop: while the corner is dragged,
show the UI scale in percent to 0.1. The scale itself is not snapped; only the display.

## Change (`7bd0f2487`)
- `SetScaleReadoutText(IText)` turns the readout on (off by default, so stock plug-ins draw the same corner);
  `SetScaleReadoutBackgroundColor(IColor)` (default black, alpha 200). The font must be one the plug-in loaded,
  which is why it is an opt-in per plug-in, not a default.
- Shown only while `GetResizingInProcess()` and in `EUIResizerMode::Scale`: a rounded box left of the corner,
  bottom-aligned, sized for "000.0%" so it does not jitter; text and box divided by the draw scale, so they keep
  their size on screen.
- The draw rect grows to the corner ∪ box only during the drag (`OnMouseDown` → `OnRescale`); the hit rect stays
  the corner. `EndDragResize` re-runs `OnRescale` on every control, which shrinks it back.
- Plug-in side (not in this repo): `#include <ICornerResizerControl.h>`, build the control, call
  `SetScaleReadoutText`, pass it to `AttachCornerResizer(control, mode, …)`.

## Evidence
`evidence/t046/` (task) and `evidence/merge-smoke/t046m-*`: Gneiss VST3 940→1000 px shows "106.4%", Sand VST3
740→800 px "108.2%"; after release no readout and the corner is as before.

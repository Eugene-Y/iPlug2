# T-047 — Letter spacing steps while resizing; blurry vertical labels

- **Status:** merged (coordinator, 2026-12-20; independent review approve, nits applied)
- **Owner:** coordinator, 2026-12-20
- **Branch/worktree:** `linux/T-047` from `hvoya-linux`, `/Volumes/Storage/code/IPlug2-T-047` (removed after merge)
- **Depends on:** T-045
- **Scope:** `Dependencies/IGraphics/NanoVG/src/{fontstash.h,nanovg.c}` (shared, all platforms, mac Metal too),
  `scripts/probe/t047/shots.sh`.

## Problem (laptop, 2026-12-20, after T-045)
1. While the corner is dragged, letter spacing in long lines grows and then snaps back: fontstash rounded every
   advance (and kerning) to a whole pixel, so a line's width jumped by one pixel per glyph at once and lagged the true
   width in between (RobotoMono 14 px, 51 glyphs, scale 0.8–1.6: up to 25 px off, 51 px in one step).
2. Text drawn at a quarter-turn (Sand's vertical ENV labels, `IText::mAngle = -90`) stayed off the pixel grid below
   100 %: T-045's whole-pixel path took only unrotated transforms; rotated ones rounded the scale to 0.01 and were
   resampled.

## Change (`82c98f862`, review nits `78d56cbae`)
- fontstash: advances are floats; the pen accumulates advance, kerning and spacing unrounded; each glyph's quad
  snaps to the nearest whole pixel (`floorf(pen + 0.5)`), the baseline floors in every orientation. Static text stays
  on whole pixels; spacing now follows the font (uneven by up to a pixel, as with any whole-pixel glyph placement).
- nanovg: `nvg__getAxisAlignedScale` accepts a uniform scale times a signed axis permutation (rotations by 90°, 180°,
  270°, mirrors), with a 1e-5 relative tolerance for sin/cos residue. Such text keeps the exact font scale and is laid
  out in device pixels along its own axes (origin mapped back by the transpose, quads forward by the axes).

## Evidence
- Layout probe (fontstash FreeType, no renderer): line width error vs true 25.2 px max → 0; largest one-step jump
  51 px → 2 px.
- `evidence/t047/`: Sand VST3 ENV tab at 84 % (624×143), old vs new: vertical labels on whole pixels; Gneiss VST3
  at 100 % and 114 %: same sharpness, line width now true.
- Smoke `scripts/coord/merge-smoke-t047.sh` (see the merge log).

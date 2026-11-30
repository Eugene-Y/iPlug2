# T-045 — Text looks soft next to the desktop's fonts

- **Status:** in-progress
- **Owner:** T-045 worker (subagent), 2026-11-30
- **Branch/worktree:** `linux/T-045` from `hvoya-linux`, `/Volumes/Storage/code/IPlug2-T-045`
- **Depends on:** —
- **Scope:** (1) `Dependencies/IGraphics/NanoVG/src/nanovg.c`, shared by every platform, mac Metal included (the user
  accepted that): text at the exact scale, on whole device pixels. (2) FreeType for NanoVG on Linux only:
  `fontstash.h`'s FreeType backend fixed (it is compiled only with `FONS_USE_FREETYPE`), `Scripts/cmake/IGraphics.cmake`
  (Linux branch), `Scripts/linux/package.sh` NEEDED gate and README text, docs. Windows build files untouched
  (FreeType on Windows is a later, separate step).

## Problem
Real-hardware test (laptop finding 10, 2026-11-29: Ubuntu 24.04 X11, REAPER 7.86; also Windows): text in Gneiss and
Sand looks soft next to the desktop's fonts. Both draw through NanoVG (GL2), whose fontstash rasterizes with
stb_truetype: grayscale AA, no hinting.

## Causes
- **Scaled editors (the main blur).** `nvg__getFontScale` rounded the transform's scale to 0.01; fontstash rasterized
  at that size and `nvgText` mapped its whole-pixel quads back through the transform with `scale / quantized`, so
  at any draw scale that is not a multiple of 0.01 (iPlug's corner resizer in `EUIResizerMode::Scale`; Gneiss keeps
  the last scale as its default, e.g. 1.064 after a small drag) every glyph was resampled off the pixel grid by the
  GL sampler. Even at a multiple of 0.01, a fractional text origin (`x * scale`) put the quads off the grid when the
  transform carried a translation. At draw scale 1 fontstash's quads were already whole pixels.
- **stb_truetype has no hinting**, so stems at 1x land between pixels. fontstash's own FreeType backend (light
  autohint, vertical only) is crisper, but it set the size with `FT_Set_Pixel_Sizes` on a truncated integer ppem
  while advances used the exact scale: RobotoMono 14 px → ppem 10.62 used as 10 (glyphs 5.8 % small, gaps wide).

## Fix (commits)
1. `93d26f4ae` **NanoVG (shared):** `nvg__getFontScale` returns the transform's scale unrounded (still capped at 4),
   for drawing and measuring alike (`nvgTextBounds`, `nvgTextMetrics`, `nvgTextBreakLines`,
   `nvgTextGlyphPositions` all use it). In `nvgText`, when the transform is scale + translate with equal x/y scale
   equal to the font scale (`nvg__textOnPixelGrid`), the text origin is transformed to device pixels and fontstash's
   quads (whole pixels: it truncates positions and rounds advances) are used as device pixels, divided only by the
   device pixel ratio. Rotated or skewed text keeps the old mapping through the transform. The return value is the
   same pen end in user space (`x + (nextx - origin) / scale`; IGraphics ignores it).
2. `1f420efff` **fontstash FreeType backend (shared file, `FONS_USE_FREETYPE` only):**
   - size by `FT_Request_Size` with `FT_SIZE_REQUEST_TYPE_SCALES` = the exact 16.16 scale fontstash uses for
     advances and vertical metrics (FreeType 2.13 honours a fractional scale with these load flags:
     `scripts/probe/t045/ft_size.c`);
   - **one `FT_Library` refcounted across contexts.** The static library was overwritten by each new context (one
     per editor), and deleting the first context freed the faces of the second: with two editors open, closing one
     would leave the other with freed faces. Faces are now `FT_Done_Face`d with their fonts
     (`fons__tt_freeFont`, a no-op in the stb backend);
   - kerning in font units (`FT_KERNING_UNSCALED`), as fontstash scales it like stb's: it was 26.6 pixels at
     whatever size was set last, multiplied by the font-unit scale, i.e. ~0. Only fonts with a `kern` table are
     affected; Roboto/RobotoMono have none (stb 1.09 and FreeType both ignore GPOS), so no layout change here;
   - `FT_LOAD_NO_BITMAP` (embedded bitmaps exist only at whole ppems and may be 1-bit; the atlas takes 8-bit
     coverage; stb ignores them too); rows copied by `pitch`, bounded by the size fontstash allocated (after a
     failed load the slot still holds the previous glyph); a glyph that fails to load gets zero metrics instead of
     uninitialized ones.
3. `9247b4b9c` **Linux build:** `iPlug2::IGraphics::NanoVG` and `::GL3` define `FONS_USE_FREETYPE` and link
   `Freetype::Freetype` on Linux (not Emscripten). `package.sh` allows `libfreetype.so.6` in plug-ins' NEEDED and the
   README requirements name it; `Documentation/linux-development.md`, `notes/25`, `collect-linux-report.sh` follow.
   libfreetype.so.6 is in every runtime image we smoke (Ubuntu 22.04/24.04, Debian 12, Fedora).

## Evidence (`evidence/t045/`)
Probes in `scripts/probe/t045/`: `textprobe.c` renders a plug-in-like sheet through the real `nanovg.c` + `fontstash.h`
with a CPU back-end doing what nanovg_gl does for text (triangles at vertex × device pixel ratio, alpha atlas sampled
bilinearly at pixel centres), and writes the image, every text vertex and `nvgTextBounds` per label;
`run-textprobe.sh` builds it four ways (old/new × stb/FreeType, old = `f95cd2634`) and renders 10 scale/DPR/rotation
cases for RobotoMono (Gneiss, Sand) and Roboto (examples); `shots.sh` (REAPER editor at its opening size and after a
corner drag, optional pre-set Gneiss scale), `metric.sh`/`shotmetric.c`/`reaper-metrics.sh` (sharpness of text
regions in screenshots), `shotcrops.sh`/`crops.sh` (zoomed crops), `ft_size.c`.

**Sharpness metric:** of the pixels text touches, the share that is *partial* (coverage between ~0 and ~1; lower is
crisper) and *solid* (≥ 90 % covered; higher is crisper).

### Change 1 alone keeps 1x and integer DPR unchanged
- Probe (`probe/identical.txt`): stb old vs new, draw scale 1 at DPR 1, 1.5 and 2, draw scale 2, and draw scale 1
  rotated (0.3 rad): **text vertices and images bit-identical** for both fonts (8 of 8 cases).
- In host (`reaper/identical-1x.txt`): IPlugEffect CLAP built from `93d26f4ae` alone (stb) vs `f95cd2634`, REAPER,
  editor at 1x: **0 pixels differ** outside the header's build-hash line (the 378 differing pixels all lie in a
  49×11 box at 105,65: "f95cd26" vs "93d26f4"); a second run of the before build: 0 of the whole editor.
- Differs by design at the other draw scales (1.137, 1.25, 0.87). At 1.25 and 0.87 (multiples of 0.01, so the old
  font scale was already exact) only the text's position moves (snapped to device pixels); the glyph images and
  pixel counts are the same.

### Probe numbers (`probe/metrics.txt`, text pixels / partial / solid)
| case | old stb | new stb (change 1) | old FreeType | new FreeType (1+2) |
|---|---|---|---|---|
| RobotoMono, scale 1, DPR 1 | 8787 / 94.4 % / 11.4 % | identical | 8084 / 94.1 / 13.3 | 8299 / 93.2 / 14.5 |
| RobotoMono, scale 1.137, DPR 1 | 15277 / 99.9 / **1.9** | 10706 / 91.2 / **16.9** | 14542 / 99.9 / 1.8 | 10308 / 88.5 / **21.1** |
| RobotoMono, scale 1.137, DPR 2 | 41720 / 89.2 / 21.7 | 32678 / 62.5 / 45.3 | 40577 / 88.6 / 22.4 | 31968 / 59.7 / 48.5 |
| Roboto, scale 1, DPR 1 | 8706 / 93.4 / 13.4 | identical | 7978 / 92.4 / 16.1 | 8334 / 92.0 / 16.4 |
| Roboto, scale 1.137, DPR 1 | 14794 / 99.8 / **2.4** | 10507 / 90.0 / **18.6** | 14321 / 99.8 / 2.6 | 10203 / 87.4 / **23.5** |

Scaled text before: nearly every touched pixel partial, 2 % solid (the blur); after: as crisp as 1x or crisper.
Crops: `probe/RobotoMono-1.137-zoom6-old-stb_new-stb_old-ft_new-ft.png` (6×: old stb, new stb, old FreeType, new
FreeType), `probe/{RobotoMono,Roboto}-Regular-{1x,1.137}.png` (4×, four variants side by side).

### In host (Docker REAPER 7.82, llvmpipe; `reaper/`)
Before = `f95cd2634` (stb), after = `9247b4b9c` (both changes, FreeType). IPlugEffect, IPlugControls and Sand: editor
at its opening size (`open.png`), then a 60×40 px corner drag (`scaled.png`: IPlugEffect 450×305 → 509×345, scale
1.131; IPlugControls 1024×768 → 1077×808, 1.052; Sand 740×170 → 800×183, 1.081). Gneiss: the same (940×620 → 1000×659,
1.064) and a run opening at its saved default scale 1.137 (`gneiss-clap-*-1.137`, 1068×704). All screenshots looked
at. `metrics.txt` (selected regions; partial / solid):

| UI, region | before 1x | after 1x | before scaled | after scaled |
|---|---|---|---|---|
| IPlugEffect title | 39.2 / 63.3 | 35.9 / 66.6 | 64.9 / 40.4 | 34.8 / 67.0 |
| IPlugEffect header (light on green) | 87.3 / 17.3 | 79.9 / 25.3 | 95.1 / **7.6** | 73.8 / **30.2** |
| IPlugEffect knob labels | 94.3 / 13.3 | 88.2 / 23.2 | 95.6 / 5.9 | 82.5 / 25.5 |
| Gneiss hint line (grid) | 95.6 / 6.5 | 92.9 / 11.0 | 98.9 / **2.3** (1.064) | 95.4 / **8.8** |
| Gneiss hint line at 1.137 | — | — | 98.4 / **2.2** | 89.4 / **13.1** |
| Sand values | 91.8 / 13.5 | 87.2 / 17.9 | 97.3 / **3.1** | 81.7 / **27.0** |
| IPlugControls bottom panel | 54.8 / 45.5 | 53.2 / 47.0 | 57.7 / 43.5 | 51.0 / 49.4 |

(Regions with knobs or highlight boxes in them, e.g. Gneiss "top", Sand "menu", IPlugControls "captions" (dark grey
on mid grey), are in `metrics.txt` too but say less.) Zoomed crops: `reaper/gneiss-clap-crops-x3.png` (1x and 1.137,
before/after), `reaper/sand-clap-crops-x2.png`, `reaper/controls-clap-crops-x3.png` (icon-font glyphs included).

### Text widths / layout
- **FreeType alone does not widen text:** advances are the same font-unit advances × the same scale as stb, so
  only glyph bitmaps' edges change `nvgTextBounds`. Probe (`probe/widths.txt`, new FreeType vs new stb, 16 labels ×
  8 cases × 2 fonts): 0.00 everywhere except −0.67 px (Roboto, DPR 1.5) and −0.80 px (Roboto, scale 1.25), i.e.
  never wider. Per-label bounds: `probe/bounds/`.
- **Change 1 moves widths at non-round scales, both ways,** because fontstash rounds each advance to whole device
  pixels (pre-existing) and the size it rounds at is now the exact one: e.g. a 41-character RobotoMono 14 px line at
  scale 1.137, DPR 2 is 269.7 px wide before (advance 14.52 → 15 device px), 252.4 after (14.49 → 14); exact would be
  261.2. Largest growth in the probe: +0.69 px. At 1x no change.
- In host: no clipped or overlapping label seen in any after screenshot (Gneiss at 1x/1.064/1.137, Sand, IPlugEffect,
  IPlugControls).

### Atlas churn during a live corner drag
The font atlas is keyed by size at 0.1 px (fontstash); without the 0.01 quantization, a size step comes at every
0.1 px instead of every 0.01 of scale. Model of a drag from scale 1 to 2 with sizes 11–24 px: at ≥ 0.005 scale per
frame (any normal drag) every frame needs new glyph sizes either way (200 of 201 frames vs 100); only a very slow drag
(0.001 per frame) re-rasterizes more often (693 vs 100 frames of 1001). Cost: a cold sheet of ~430 glyphs, including
the CPU emulation's own drawing, ~5–6 ms in Docker for stb and FreeType alike (`run-textprobe` binaries, 20 scales).
In host, `scripts/probe/t043/blink.sh` corner mode on Gneiss CLAP (after; 60 moves out and 60 back, i.e. ~120 sizes,
14969 grabs): no frame more than 50 % black, text drawn in the grabbed mid-drag frame
(`smoke/gneiss-clap-corner-drag/darkest.png`) and after it (`after.png`).

### Builds and smokes
- Docker (24.04 arm64): IPlugEffect CLAP, IPlugControls CLAP/VST3/APP, Gneiss and Sand CLAP/VST3 build against the
  branch (no warning from `nanovg.c`/`fontstash.h`). NEEDED of the plug-ins: `libfreetype.so.6 libX11.so.6 libm.so.6
  libc.so.6 ld-linux-aarch64.so.1`.
- `run-gui-test.sh` IPlugControls `iplugcontrols-p3b.txt`, CLAP and VST3 (steps, reopen ×5, second instance, drawing
  on the main thread): **RESULT PASS** both (`smoke/controls-{clap,vst3}-p3b/`, `sheet-key.png` looked at); Gneiss CLAP
  `gneiss.txt`: **RESULT PASS** (`smoke/gneiss-clap/`, `r03-two-instances.png` looked at).
- Two FreeType contexts, the first deleted, then new glyphs in the second (`probe/two_contexts.c`, ASan): old backend
  **heap-use-after-free** in `fons__tt_getPixelHeightScale`; new: clean, no leak report (`probe/two-contexts-asan.txt`).
- Packaging: Gneiss-linux `makedist-linux.sh --only paid --arch aarch64` with `IPLUG2_DIR` = this branch (22.04 gcc13
  image): passes the gate; plug-ins' NEEDED `libfreetype.so.6 libX11.so.6 libm.so.6 libc.so.6 ld-linux-aarch64.so.1`,
  glibc floor 2.35 (`package/Gneiss_v1.3.1_linux_aarch64_paid.inspect.txt`); the archive's README lists FreeType.
  `package-smoke.sh` on clean `iplug2-rt:ubuntu22.04`: **RESULT PASS** (ldd: nothing unresolved; validators; REAPER
  CLAP/VST3 open, reopen ×5, two instances; standalone) (`package/smoke-ubuntu22.04/`).
- macOS (`CODE_SIGNING_ALLOWED=NO`, all paths in the scratchpad): IPlugEffect `macOS-CLAP` from a detached worktree of
  the branch, and Gneiss `macOS-CLAP` (Metal NanoVG) from a detached worktree of Gneiss `master` placed so that its
  `../../../IPlug2` resolves (symlink) to a detached worktree of this branch (the compile lines use
  `-I../../../IPlug2/Dependencies/IGraphics/NanoVG/src` there): both **BUILD SUCCEEDED**, no nanovg warning.

## Cross-platform findings
- **fontstash FreeType backend (Windows `IGRAPHICS_FREETYPE`, web):** the static `FT_Library` shared by all contexts
  is torn down by the first context deleted (use-after-free of the other editors' faces), kerning is ~0, glyphs are
  rasterized at a truncated ppem. Fixed here in the shared file (commit 2); relevant when Windows turns FreeType on.
- **nanovg.c (all platforms):** the 0.01 scale quantization blurred all text at non-round draw scales on mac and
  Windows too; fixed by commit 1 (shared, user-approved scope).
- Not fixed, pre-existing: `fonsCreateInternal`'s error path calls `fons__tt_done` even when `fons__tt_init` did not
  run or failed (only on allocation failure); with the refcount that would release a reference it never took.
  fontstash kerns with the primary font's table even for a glyph taken from a fallback font;
  `fonsDeleteInternal` calls `fons__tt_done(stash)` after `free(stash)` (the pointer is unused by both backends).

## Open
- Monospaced text width at non-round scales swings with fontstash's whole-pixel advances (up to ~±3 % for a given size,
  before and after; the breakpoints moved with change 1). A layout that fits at 1x can be a few pixels wider at some
  scales; not new, but worth knowing if a label is sized to the pixel.
- Hosts that load their own libfreetype.so.6: the plug-in binds to whichever copy is loaded first (same soname, stable
  API). Not seen as a problem; not tested beyond REAPER.
- Windows FreeType: a later step (the backend fixes are ready for it).

## Log
- 2026-11-30: claimed; worktree + SDKs; VM not used (wedged, Docker only). Probes, commits 1–3, evidence above.
  Temporary trees (remove at hand-over): `/Volumes/Storage/code/IPlug2-T-045-before` (detached `f95cd2634`, before
  builds), `/Volumes/Storage/code/IPlug2-T-045-mac` (detached, mac builds and the change-1-only build), a Gneiss
  detached worktree in the scratchpad (`…/scratchpad/t045/macroot/hvoya/Gneiss`) for the mac product build.
  Next: independent review.

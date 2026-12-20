# T-045 — Text looks soft next to the desktop's fonts

- **Status:** review-done (round 2 approve, R2-1 fixed, 2026-11-30)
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
1. `93d26f4ae` + `978944790` (review R1-1) + `074519fa7` (R2-1) **NanoVG (shared; cherry-pick all three):** for a
   transform without rotation or skew, `nvg__getFontScale` returns the transform's scale unrounded (still capped at
   4); a rotated or skewed transform keeps the 0.01 rounding (its float average scale is a step below 1 at e.g. 45°,
   and fontstash truncates the glyph size key, so 14 px became 13.9 px without it). Drawing and measuring use the
   same function (`nvgTextBounds`, `nvgTextMetrics`, `nvgTextBreakLines`, `nvgTextGlyphPositions`). In `nvgText`,
   when the transform is scale + translate with equal x/y scale equal to the font scale (`nvg__textOnPixelGrid`), the text origin is transformed to device pixels and fontstash's
   quads (whole pixels: it truncates positions and rounds advances) are used as device pixels, divided only by the
   device pixel ratio. Rotated or skewed text keeps the old mapping through the transform. The return value is the
   same pen end in user space (`x + (nextx - origin) / scale`; IGraphics ignores it).
2. `1f420efff` **fontstash FreeType backend (shared file, `FONS_USE_FREETYPE` only):**
   - size by `FT_Request_Size` with `FT_SIZE_REQUEST_TYPE_SCALES` = the exact 16.16 scale fontstash uses for
     advances and vertical metrics (FreeType 2.13 honours a fractional scale with these load flags, even for fonts
     whose `head` asks for whole ppems: `scripts/probe/t045/ft_size.c` for `FT_Set_Char_Size`, the reviewer's
     `evidence/t045/review/ft-scales/` for the committed `FT_SIZE_REQUEST_TYPE_SCALES` path);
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
3. `9247b4b9c` + `5aac63791` (R1-6: one `iplug_nanovg_text_backend` helper) **Linux build:**
   `iPlug2::IGraphics::NanoVG` and `::GL3` define `FONS_USE_FREETYPE` and link
   `Freetype::Freetype` on Linux (not Emscripten). `package.sh` allows `libfreetype.so.6` in plug-ins' NEEDED and the
   README requirements name it; `Documentation/linux-development.md`, `notes/25`, `collect-linux-report.sh` follow.
   libfreetype.so.6 is in every runtime image we smoke (Ubuntu 22.04/24.04, Debian 12, Fedora).

## Evidence (`evidence/t045/`)
Probes in `scripts/probe/t045/`: `textprobe.c` renders a plug-in-like sheet through the real `nanovg.c` + `fontstash.h`
with a CPU back-end doing what nanovg_gl does for text (triangles at vertex × device pixel ratio, alpha atlas sampled
bilinearly at pixel centres), and writes the image, every text vertex and `nvgTextBounds` per label;
`run-textprobe.sh` builds it four ways (old/new × stb/FreeType, old = `f95cd2634`) and renders 12 scale/DPR/rotation
cases for RobotoMono (Gneiss, Sand) and Roboto (examples); `shots.sh` (REAPER editor at its opening size and after a
corner drag, optional pre-set Gneiss scale), `metric.sh`/`shotmetric.c`/`reaper-metrics.sh` (sharpness of text
regions in screenshots), `shotcrops.sh`/`crops.sh` (zoomed crops), `ft_size.c`.

**Sharpness metric:** of the pixels text touches, the share that is *partial* (coverage between ~0 and ~1; lower is
crisper) and *solid* (≥ 90 % covered; higher is crisper).

### Change 1 alone keeps 1x and integer DPR unchanged
Scope: draw scale 1 or 2 and DPR 1, 1.5 or 2 with a translation that is a whole number of device pixels (IGraphics:
no layer, or a layer at whole-pixel bounds), and all rotated or skewed text. Text whose transform carries a
fractional device translation is now snapped to device pixels by design (`fix-r1/probe-extra-identical.txt`:
translation −7.5/−3.5 at DPR 1, −7/−3 at DPR 1.5, −7.25 at DPR 2 differ; −8/−4 at DPR 1.5 differs by 1/255 on 145
pixels, the float rounding of a translated origin).
- Probe (`probe/identical.txt`, after `978944790`): stb old vs new, draw scale 1 at DPR 1, 1.5 and 2, draw scale 2,
  and rotated text (0.3 rad, 45°, 1 rad at scale 1; 0.3 rad at 1.137): **text vertices and images bit-identical** for
  both fonts (16 of 16 cases, 8 per font). The reviewer's extra cases (`fix-r1/probe-extra-identical.txt`): whole-pixel
  translations at DPR 1 and 2 and rotations of 45°, 1 rad and 90° bit-identical.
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
- Not fixed (review R1-3, R2-2): fontstash places quads with `(int)(x + xoff)`, which rounds toward zero, so a
  glyph left of or above the device origin (mostly clipped text in a layer or window) sits 1 px off its neighbours;
  `floorf` would fix it. Before this task only negative *user* coordinates reached it; the pixel-grid path now also
  reaches it through a layer's translation.
- Not fixed, pre-existing: `fonsCreateInternal`'s error path calls `fons__tt_done` even when `fons__tt_init` did not
  run or failed (only on allocation failure); with the refcount that would release a reference it never took.
  fontstash kerns with the primary font's table even for a glyph taken from a fallback font;
  `fonsDeleteInternal` calls `fons__tt_done(stash)` after `free(stash)` (the pointer is unused by both backends).

## Open
- Measuring vs drawing origin (review R1-2, accepted): `nvgTextBounds`, `nvgTextGlyphPositions` and
  `nvgTextBreakLines` still lay text out from `x * scale` without the transform's translation, while the pixel-grid
  draw starts from the translated device origin. Fontstash's whole-pixel truncation can then put the drawn glyphs up
  to 1 device px from the measured bounds when the translation is not whole device pixels. At 1x with whole-pixel
  translations both agree exactly. The gap is new with the snapping (before, both started from `x * scale` and
  agreed exactly in user space) and is at most 1 device px. Accepted because IGraphics uses the bounds for alignment
  and sizing, where 1 px does not show, and sharing an origin helper with the measuring functions could move their
  results at 1x by float rounding.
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
- 2026-11-30: review round 1: changes requested (R1-1 major). Fixed: R1-1 in `978944790` (rotated/skewed text keeps
  the 0.01 rounding; the 12 probe cases and the reviewer's 45°/1 rad/90° cases bit-identical again, axis-aligned
  metrics and widths unchanged: `probe/`, `fix-r1/`); R1-6 in `5aac63791`; R1-2 recorded as accepted (Open), R1-3 as a
  pre-existing cross-platform finding, R1-4/R1-5/R1-7 in the text and the new comment. Re-run on the final code:
  IPlugEffect/IPlugControls CLAP + VST3 build, NEEDED unchanged; IPlugControls CLAP p3b **RESULT PASS**
  (`fix-r1/controls-clap-p3b/`); macOS IPlugEffect `macOS-CLAP` **BUILD SUCCEEDED** (the grep kept only
  the result line and missed the warning R2-1 found)
  (`fix-r1/mac-iplugeffect-clap.txt`). In-host screenshots and metrics are of the axis-aligned path, which
  `978944790` does not change. Next: review round 2.

## Review round 1
- **Reviewer:** independent reviewer (subagent, fresh context), 2026-11-30.
- **Verdict: changes requested** — one major finding (R1-1). The rest is minor or nit. The FreeType backend, the
  Linux build wiring and the evidence hold up.

### What was checked and re-run (outputs in `evidence/t045/review/`)
- **Diff:** commits `93d26f4ae`, `1f420efff`, `9247b4b9c`, read against acceptance items 1–4 and AGENTS §2. The shared
  nanovg/fontstash changes sit in their own two commits, separate from the Linux build commit, so they can be
  cherry-picked. The non-research diff touches only `nanovg.c`, `fontstash.h`, `IGraphics.cmake` (inside
  `UNIX AND NOT APPLE AND NOT EMSCRIPTEN` only), `package.sh` and `linux-development.md`; no Windows or Xcode files.
  `check-product-names.sh linux/T-045` is clean (`product-names.txt`).
- **nvgText's new path, by reasoning and by measurement:**
  - On-grid condition. For a pure scale, `nvg__getAverageScale` of `diag(s, s)` returns `s` bit-exactly: checked
    for 400 000 values, because `sqrtf(s*s) == s` in binary IEEE.
  - Negative or flipped scales (`t0 != t3`), any rotation, and scales above 4 (cap: `t0 != 4`) fall back to the
    transformed path.
  - The origin's device transform matches how GL maps vertices (logical × `devicePxRatio`). The return value equals
    the old one on the old path.
  - Layers: IGraphics translates by `-bounds` and pixel-aligns the layer bounds (`IGraphics::StartLayer`), so text
    snaps to the FBO's own grid. That is correct.
- **`run-textprobe.sh`** (old rev `f95cd2634`) in my own container. `identical.txt`, `metrics.txt` and
  `widths.txt` equal the worker's `probe/` files byte for byte (`textprobe-rerun/`). The 8 of 8 bit-identical cases
  are confirmed. Every number in the "Probe numbers" table matches `probe/metrics.txt`, and every number in the
  in-host table matches `reaper/metrics.txt`.
- **Extra probe cases** (`probe-extra/run.sh`: textprobe with a translation after `nvgScale`, plus rotations).
  Results, stb, old vs new:
  - Integer translation at DPR 1 and 2: bit-identical.
  - Fractional translation at draw scale 1 (−7.5, DPR 1; −7.25, DPR 2), and odd translation × DPR 1.5: differ. This
    is by design: the text now snaps to device pixels.
  - DPR 1.5 with translation −8: 145 px differ by 1/255 (float rounding only).
  - **Rotations at draw scale 1 of 45° (0.7853982 rad) and 1 rad: differ** (12 400 and 11 278 px; widths ±1–2 px,
    `rot45-widths.txt`). 90° and the probe's 0.3 rad are identical. See R1-1.
- **`reaper/identical-1x.txt` re-checked with ImageMagick:** IPlugEffect change-1-only vs before at 1x. All 378
  differing pixels lie in a 49×11 box at +105+65 (the build hash); the before re-run differs by 0 px.
- **FreeType size semantics** (`ft-scales/`). I added a probe of the committed path: `FT_Request_Size` with
  `FT_SIZE_REQUEST_TYPE_SCALES` and the backend's load flags, FreeType 2.13.2.
  - The stored scale equals the exact one (ppem 10.615 kept as 10.615) for Roboto and RobotoMono. Both fonts set
    `head.flags` bit 3, which asks for integer ppems.
  - 'm' widths step at fractional ppems, so the glyphs follow the fractional size. Light autohint snaps heights only,
    as expected.
- **ASan two-contexts probe**, old vs new backend (`two-contexts-asan.txt`): the old backend has a heap-use-after-free
  in `fons__tt_getPixelHeightScale`; the new one runs clean, exit 0.
- **FreeType backend, by reading:**
  - Refcount: init and done are paired, and every context is created and deleted on the host main thread (§2).
  - `FT_Done_Face` runs before the font data is freed and before `FT_Done_FreeType`. It also runs on
    `fons__allocFont`'s error path with a zeroed handle, which is harmless.
  - `FT_LOAD_NO_BITMAP` changes nothing for outline icon fonts. Bitmap-only colour emoji (CBDT/sbix) failed before
    too.
  - The bitmap copy is bounded by `outWidth`/`outHeight`, which equal the slot's bitmap after a successful build and
    are 0 after a failed one. Pitch is positive for `FT_Render_Glyph` output.
  - `FT_KERNING_UNSCALED` returns font units, matching stb 1.09's `kern`-only lookup (no GPOS in either).
- **Builds:**
  - IPlugControls CLAP from the branch in Docker: PASS, no warning from `nanovg.c` or `fontstash.h`
    (`build-controls-clap.txt`). NEEDED is `libfreetype.so.6 libX11.so.6 libm.so.6 libc.so.6 ld-linux-aarch64.so.1`.
  - macOS: IPlugEffect `macOS-CLAP` (Release, `CODE_SIGNING_ALLOWED=NO`) from a detached scratch worktree of the
    branch: **BUILD SUCCEEDED**. The only warning is the existing `nanovg_mtl.m:630`, which this branch does not
    touch (`mac-iplugeffect-clap-build.txt`). Nothing was written to `~/Library`, and the worktree has been removed.
  - The Gneiss mac product build and `package.sh` were not re-run; I relied on the worker's logs for those.
- **GUI smoke:** `GUI=t045r run-gui-test.sh` with IPlugControls CLAP and `iplugcontrols-p3b.txt`: **RESULT: PASS**
  (`controls-clap-p3b/`). All drawing is on tid 1. I looked at `c07-textentry-committed.png` and
  `r03-two-instances.png`: two editors open, text crisp, nothing clipped.
- **Screenshots looked at:**
  - `probe/RobotoMono-1.137-zoom6-…png`: the old rows are visibly smeared, the new rows sit on the grid.
  - `reaper/gneiss-clap-crops-x3.png`, `sand-clap-crops-x2.png` and `controls-clap-crops-x3.png`: before-scaled is
    soft, after-scaled is crisp, and the 1x rows look alike. Icon glyphs are intact.
  - `reaper/gneiss-clap-after-1.137/open.png`: nothing clipped or overlapping.
  - `smoke/controls-clap-p3b/sheet-key.png`.

  They show what the task file claims.

### Findings
- **R1-1 (major) — `Dependencies/IGraphics/NanoVG/src/nanovg.c:2373`. Rotated text changes on every platform,
  including at 1x.** `nvg__getFontScale` dropped the 0.01 rounding for the transformed (rotated or skewed) path as
  well.
  - The float average scale of many rotations is 0.99999994, not 1.
  - fontstash truncates the size key (`(short)(size*10)`), so 14 px text becomes 13.9 px.
  - Affected: IGraphics-style rotations (double `cos`/`sin` cast to float) at 60 of 361 whole degrees, including
    ±45°, ±135° and ±10° (`review/rotation-scale.txt`). The probe shows the effect: 45° and 1 rad differ from before, and widths
    move by −1 to +2 px.
  - This breaks two acceptance items: "keep the old path for rotated/skewed" and "1x unchanged" (mac/Windows
    included). The worker's probe missed it because 0.3 rad happens to give exactly 1.0.
  - **Fix:** keep the exact scale only where the transform is axis-aligned, and the old rounding elsewhere (that
    text is resampled anyway). Sketch:
    ```c
    static float nvg__getFontScale(NVGstate* state)
    {
    	const float* t = state->xform;
    	float scale = nvg__minf(nvg__getAverageScale(state->xform), 4.0f);
    	return t[1] == 0.0f && t[2] == 0.0f ? scale : nvg__quantize(scale, 0.01f);
    }
    ```
    Keep `nvg__quantize` and the measuring functions on the same helper. Re-run `review/probe-extra/run.sh`: the 45°
    and 1 rad cases must become bit-identical. Rewrite the comment as the WHY for both branches. Optionally add a
    45° case to `run-textprobe.sh`.
- **R1-2 (minor) — `nanovg.c:2457–2481` vs `nvgTextBounds` / `nvgTextGlyphPositions` / `nvgTextBreakLines`
  (`nanovg.c:2566`, `2616`, …). Measuring and drawing now use different origins.**
  - Measuring is still done at origin `x*scale`, without the transform's translation. On the grid, drawing truncates
    glyph positions at the device origin `(t·x + tx)·dpr`.
  - When `tx·dpr` is fractional, or at non-integer scales, the drawn glyph extents can differ from the measured
    bounds or caret positions by 1 device px. Before, drawing and measuring used the same origin.
  - The effect is small, but acceptance item 1 asks for measuring consistent with drawing. Either:
    - factor the origin into one helper, e.g. `nvg__textOrigin(ctx, state, x, y, &ox, &oy)`, used by `nvgText` and
      the measuring functions, which map results back by `x + (v - ox) * invscale`; or
    - state the ≤1 device-px difference in the task file as accepted.
- **R1-3 (nit) — `fontstash.h:1242` (`rx = (float)(int)(*x + xoff)`, and `ry` likewise). Coordinates near the
  frame's top-left edge can now be negative.**
  - The on-grid path passes device coordinates that include the layer/window translation. fontstash's `(int)` is a
    floor only for coordinates ≥ 0.
  - A glyph whose quad starts above or left of the framebuffer's origin (text overlapping the top of a layer or the
    window) is truncated toward zero. That puts it 1 px off its neighbours, but only on mostly clipped glyphs.
  - Suggestion: `floorf`, which keeps positive coordinates bit-identical. Or note it under Cross-platform findings.
- **R1-4 (nit) — task file, Fix 2 ("FreeType 2.13 honours a fractional scale … `ft_size.c`").** `ft_size.c` tests
  `FT_Set_Char_Size` (a nominal request), not the committed `FT_SIZE_REQUEST_TYPE_SCALES` path. The claim is true
  (`review/ft-scales/ft_scales.txt` shows it), but cite that probe or switch `ft_size.c` to `FT_Request_Size`.
- **R1-5 (nit) — task file, "Change 1 alone keeps 1x and integer DPR unchanged".** State the scope precisely: it
  holds for integer translations. A fractional translation at 1x, or an odd translation × DPR 1.5, now snaps the text
  to device pixels and so differs by design (`probe-extra/identical.txt`).
- **R1-6 (nit) — `Scripts/cmake/IGraphics.cmake:188–193` and `247–252`.** The same block and comment appear twice
  ("say it once"). Suggest one small function, e.g. `iplug_nanovg_use_system_freetype(<target>)`, called for both
  targets, or at least keep the comment on the first block only.
- **R1-7 (nit) — `nanovg.c:2371`.** "Unquantized: a scale rounded to 0.01 …" describes the removed code rather than
  the invariant. This is superseded if R1-1 rewrites the comment.
- **Not findings:**
  - The `fons__tt_done` error path and fallback-font kerning are already recorded under Cross-platform findings.
  - The worker's container `t045` was still running during the review; I left it alone. Remove it at hand-over.

## Review round 2
- **Reviewer:** the same independent reviewer, 2026-11-30. Commits reviewed: `978944790`, `5aac63791`, `93d96b1bf`.
- **Verdict: approve.** No major finding is left; R1-1 is fixed and verified.
- **Condition:** fix R2-1 before hand-over. It is a one-line fix; checking it needs only a build with the warning
  grep, not another review round. R2-2 and R2-3 are text fixes.

### What was checked and re-run (outputs in `evidence/t045/review2/`)
- **R1-1 fix (`nanovg.c:2380–2387`), by reading.** `nvg__getFontScale` rounds to 0.01 only when `t[1]` or `t[2]` is
  non-zero, then caps at 4. That is the old `min(quantize(avg), 4)` for rotated or skewed transforms.
  - The pixel-grid path is unchanged: its condition requires `t[1] == t[2] == 0`, so it always sees the exact scale.
  - Drawing and measuring still share the one function.
  - The new comment states the reason, not the history (R1-7 is closed).
- **`run-textprobe.sh` on the branch head** (`textprobe-rerun/`): the 12 cases × 2 fonts. `identical.txt`,
  `metrics.txt` and `widths.txt` equal the worker's updated `probe/` files byte for byte.
  - stb old vs new is bit-identical for scale 1 at DPR 1, 1.5 and 2, scale 2, and all four rotated cases: 0.3 rad,
    45°, 1 rad, and 0.3 rad at 1.137. That is 16 of 16 per-font cases.
  - The axis-aligned metric lines equal round 1's run, so the fix does not touch the sharpened path.
- **My `probe-extra/run.sh` against the branch head** (`probe-extra/identical.txt`, equal to the worker's
  `fix-r1/probe-extra-identical.txt`):
  - 45°, 1 rad and 90°: bit-identical, 0 px.
  - Whole-pixel translations at DPR 1 and 2: bit-identical.
  - Fractional translations: differ, as designed and as R1-5's scope paragraph now states.
- **Builds:**
  - Linux (Docker): IPlugControls CLAP and IPlugEffect CLAP PASS; NEEDED unchanged (`build-linux.txt`).
  - macOS: IPlugEffect `macOS-CLAP` from a detached scratch worktree of the branch head: **BUILD SUCCEEDED**
    (`mac-iplugeffect-clap-build.txt`). The worktree has been removed and nothing was written to `~/Library`.
  - **Both compilers now warn at `nanovg.c:2382`** (R2-1).
- **CMake helper (`5aac63791`):** `iplug_nanovg_text_backend` is defined at file scope before both calls. It follows
  the `iplug_*` naming of the other cmake functions, and the Linux guard stays inside it, so Windows and macOS are
  unaffected. R1-6 is closed.
- **`check-product-names.sh linux/T-045`:** clean.
- **R1-2 acceptance:** reasonable. The residual is at most 1 device px, only with a translation that is not whole
  device pixels, and IGraphics uses the bounds for alignment and sizing. Sharing an origin helper could perturb
  today's bit-exact 1x measuring through float rounding, which is a fair reason to stop here. One sentence in the
  justification is wrong, though (R2-2).
- **R1-3, R1-4, R1-5:** recorded as the round-1 review asked.

### Findings
- **R2-1 (minor) — `Dependencies/IGraphics/NanoVG/src/nanovg.c:2382`.** `nvg__getAverageScale(t)` passes
  `const float* t` to a `float*` parameter.
  - clang warns `-Wincompatible-pointer-types-discards-qualifiers` (mac Metal build) and GCC warns
    `-Wdiscarded-qualifiers` (Linux build). The warning lands in shared code on every platform.
  - It contradicts the Log's "no nanovg warning": `fix-r1/mac-iplugeffect-clap.txt` keeps only the result line.
  - **Fix:** call `nvg__getAverageScale(state->xform)`, or make `nvg__getAverageScale` take `const float*`. Then
    rebuild one Linux CLAP and the mac `macOS-CLAP`, grepping for `nanovg.c.*warning`.
- **R2-2 (nit) — task file, Open, R1-2 paragraph.** "Before this task the measured and drawn positions differed in
  the same way (and at non-round scales by the resampling)" is not right.
  - Before, both laid text out from the same `x * scale`. The translation was added afterwards as a float, through
    the transform, so the measured and drawn positions matched exactly in user space.
  - The difference is new with the pixel-grid path, and it is the price of the snapping.
  - Reword along the lines of "new with the snap, ≤ 1 device px, accepted because …". The R1-3 entry ("Was already
    so at 1x before this task") likewise only held for negative *user* coordinates. Translated layers now reach it,
    so say "newly reachable through the translation".
- **R2-3 (nit) — task file, "Change 1 alone …" probe bullet:** "12 of 12 cases" should be "16 of 16" (8 cases per
  font × 2 fonts). Also, Fix item 1's long line could be re-wrapped to the file's width.
- 2026-11-30 (after review round 2): R2-1 fixed in `074519fa7` (`nvg__getAverageScale(state->xform)`): IPlugControls
  CLAP rebuilt in Docker and IPlugEffect `macOS-CLAP` on macOS, both with no `nanovg.c`/`fontstash.h` warning (grep of
  the full logs); R2-2/R2-3 text fixed. Status review-done. Hand-over: container `t045` removed, temporary worktrees
  (`IPlug2-T-045-before`, `IPlug2-T-045-mac`, the scratchpad Gneiss worktree) removed, lock released; worktree
  `/Volumes/Storage/code/IPlug2-T-045` left in place. Commits to cherry-pick to `hvoya`: `93d26f4ae`, `978944790`,
  `074519fa7` (nanovg.c) and `1f420efff` (fontstash.h); the Linux wiring is `9247b4b9c` + `5aac63791`.

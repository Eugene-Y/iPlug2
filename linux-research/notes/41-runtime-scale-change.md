# Desktop scale changed while REAPER runs (T-044, laptop finding 8)

Branch `linux/T-044`. Evidence `evidence/t044/`, probes `scripts/probe/t044/`. **[V]** = the VM (GNOME 46 / Mutter on
Xorg, virgl, REAPER 7.82 aarch64), **[D]** = Docker (Xvfb + openbox, REAPER 7.82 aarch64, `xsettings-mgr` standing in
for gsd-xsettings).

## Answer: REAPER's, not ours

REAPER never tells a plug-in about a desktop scale change. Its GTK layer (GDK) rescales REAPER's own windows,
the plug-in's container included, behind SWELL's back; SWELL's UI scale, the one REAPER passes to plug-ins, stays at
the value it had at startup. So a plug-in's editor keeps its size inside a container twice as large, and the rest of
the container is pixels nobody paints. Reopening the FX window does not help: REAPER passes the old scale again and
sizes the new container in GDK's scaled units. Only a REAPER restart picks the new scale up. A framework-free X11
CLAP stub gets exactly the same treatment, so this is the host, not iPlug.

## Mechanism

SWELL (REAPER's Win32 layer on GTK 3) reads the desktop scale once, at startup (`swell_scaling_init`,
`WDL/swell/swell-generic-gdk.cpp`, `swell.cpp`; REAPER 7.82's libSwell behaves exactly as this source reads, see
the evidence):
- `ui_scale_auto` (the default): `g_swell_ui_scale` = GDK's monitor scale factor at that moment.
- If that is not 1, SWELL pins GDK's window scale to 1 (`gdk_x11_display_set_window_scale(display, 1)`) and scales
  everything itself. REAPER passes this scale to plug-ins (CLAP `gui.set_scale`, VST3 `setContentScaleFactor`;
  notes/17 finding 1).
- If it is 1, SWELL does **not** pin GDK. GDK keeps following the XSettings `Gdk/WindowScalingFactor`, which
  gsd-xsettings changes when the user changes Settings > Displays > Scale.

Hence two cases:

| REAPER started at | then the desktop goes to | what happens |
|---|---|---|
| 1 (100 %) | 2 (200 %) | GDK doubles every REAPER window, the plug-in's container too (450×305 → 900×610 physical px). SWELL's scale stays 1: no `set_scale`, no `setContentScaleFactor`; the editor only sees its parent's ConfigureNotify. Reopen: `set_scale 1` again, `get_size` 450×305, container 900×610. Garbage in the uncovered part of the container. **This is the laptop report.** |
| 2 (200 %) | 1 (100 %) | GDK is pinned, nothing changes: REAPER and the editors stay at 2 (too large for the desktop) until REAPER restarts. Consistent, no garbage. |

Back at the startup scale (1 → 2 → 1) the container shrinks to the editor's size again and the editor is right
([D]; on [V] REAPER's FX window kept a grey strip below the editor, 450×370 instead of 450×333, REAPER's own frame).

## Evidence

`scripts/probe/t044/scale-change.sh` opens the FX window, changes the desktop scale, closes and reopens the window,
goes back, and reopens again. gdb (pending breakpoints in the plug-in) logs, with timestamps, the iPlug entry points
the host calls (CLAP `gui.set_scale`/`set_size`/show/destroy, `UpdateEditorSizeForScreenScale` from `gui.create` and
VST3 `createView`, `IGEditorDelegate::SetScreenScale` (both formats' scale calls end there),
`OnParentWindowResize`, `EditorResizeFromUI`) and every `ConfigureNotify` the editor receives (its own window and its
parent), merged with the phases; per phase a screenshot, a crop of the FX window and its `xwininfo -tree`.

| Run | Host calls after the change | Container / editor (physical px) after the change, after reopen |
|---|---|---|
| [V] `vm-effect-clap-1to2`, IPlugEffect CLAP, Mutter scale 1 → 2 (as Settings > Displays) | none; parent ConfigureNotify 450×305 → 900×572; reopen: `set_scale 1` | 900×572 / 450×305; 900×610 / 450×305 |
| [D] `docker-effect-clap-1to2` | none; parent 900×610; reopen `set_scale 1`; back at 1: parent 450×305 | 900×610 / 450×305; 900×610 / 450×305 |
| [D] `docker-effect-vst3-1to2` | none; reopen `setContentScaleFactor 1` (as `SetScreenScale 1`) | same as CLAP |
| [D] `docker-gneiss-{clap,vst3}-1to2`, `docker-sand-{clap,vst3}-1to2` | same pattern (`set_scale 1` / `SetScreenScale 1` on every reopen, nothing on the change) | after the change the container kept its size but GDK moved it to +226+376 inside the doubled FX window (Gneiss 940×620, Sand 740×170); after reopen Gneiss 1880×1240 / 940×620, Sand 1480×340 / 740×170 |
| [D] `docker-effect-clap-2to1` | none; reopen `set_scale 2` | REAPER and editor stay at 2 (900×668 FX window), clean |
| [D] `docker-stub-clap-1to2`, `T044 X11 stub` (`x11-stub-clap.c`: plain Xlib window, no iPlug) | none; reopen `gui.set_scale 1`, `get_size` 300×200 | after the change 300×200 container moved to +226+376; after reopen 600×400 / 300×200: the same as ours |
| [D] `docker-reaeq-1to2`, ReaEQ (REAPER's own, SWELL-drawn) | — | scales with REAPER's UI (GDK-scaled) |
| [V] `vm-reaeq-gsettings-noop` | gsettings `scaling-factor 2` on the VM's 1368×863 mode: gsd-xsettings ignores it (Xft.dpi stays 96, GDK 1), nothing changes. On a mode that offers scale 2 Mutter is the way | — |

Screens (committed: each run's `sheet.jpg`, the FX window per phase; the full-screen PNGs stay local, `.gitignore`):
`b-scaled-fx` (the editor at its old size in the doubled FX window, top-left or where REAPER moved its container; stale
pixels — in [V] and [D] an old copy of the editor at its former screen position, REAPER's main window partly
unrepainted too in [D]), `c-reopened-fx` (the same after reopen, with REAPER's grey around the editor).

## What is ours

Nothing to fix:
- We do not draw outside our window. The garbage is in REAPER's container window (`xwininfo`: the container is
  REAPER's child window, ours is its 450×305 child at 0,0), which GDK does not clear when it grows.
- We react correctly to every scale REAPER does pass (set_scale while open works, notes/17 acceptance 1), and the
  reopen size is what REAPER asked for.
- Following the desktop on our own (XSettings / `Xft.dpi` changes) would fight the host: REAPER explicitly passes
  scale 1 and would size its container from our `get_size`/`request_resize` in GDK's doubled units (1800×1220 for a
  900×610 request), so the editor would never match. Our rule (the host's scale wins, notes/17) is right here.

## What the user sees, and the workaround

After changing Settings > Displays > Scale from 100 % to 200 % with REAPER running, REAPER's own UI becomes twice as
large (GDK-scaled), every plug-in editor (ours and any other embedded X11 editor) stays at its old size in the top-left
corner of a twice-as-large FX window, with stale pixels around it. Closing and reopening the FX window does not fix
it. **Restart REAPER** after changing the desktop scale. Changing from 200 % to 100 % leaves REAPER and the editors at
200 % until the restart. (A REAPER scale set by hand, `[.swell] ui_scale=2` in `reaper.ini`, also pins GDK, so
REAPER then stays at 2 whatever the desktop does; `ui_scale=1` does not pin it.)

Possible report to Cockos: with `ui_scale_auto` and a startup scale of 1, SWELL does not pin GDK's window scale, so
GDK rescales REAPER's windows at run time while `ui_scale` and the scale passed to plug-ins stay at 1; pinning it to
1 unconditionally (or re-reading the scale and passing it on with `set_scale`/`setContentScaleFactor`) would keep
plug-in containers consistent.

## VM note

On the virgl VM the scale change itself worked, but a later editor reopen wedged the guest's GPU: Xorg blocked in
the kernel (`virtio_gpu_queue_ctrl_sgs`, `virtio_gpu_resource_create_ioctl`, hung-task warnings), the desktop frozen;
neither `xrandr` nor killing REAPER recovers it (as in notes/17 issue 6, after Mutter modesets). The phases before it
were captured. The Docker runs (`xsettings-mgr`) reproduce the VM's numbers exactly and are the safer harness.

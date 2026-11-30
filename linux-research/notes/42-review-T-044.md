# Review of T-044 (desktop scale changed while REAPER runs)

Fresh-context reviewer, 2026-11-30. Scope: commit d6afecea6 (`hvoya-linux..linux/T-044`), notes/41, the task file,
`scripts/probe/t044/`, `evidence/t044/`. The VM was not used (wedged GPU); all re-runs in Docker, own container `t044r`
(Xvfb 2400x1600, `xsettings` mode), since removed.

## Verdict: approve

The conclusion holds: the bug is REAPER's (SWELL leaves GDK's window scale unpinned when REAPER starts at scale 1), we
draw nothing outside our window, and there is nothing Linux-only on our side that should change. No Major or Medium
finding. The Low findings below are documentation precision; they are worth folding into notes/41 but do not block.

## What I re-ran (evidence `evidence/t044/review-*`, committed: text files + `sheet.jpg`; full PNGs local)

| Run | Result |
|---|---|
| `review-effect-clap-1to2`, IPlugEffect CLAP 1 → 2 | Identical to the worker's `docker-effect-clap-1to2`: no host call at the change, only parent ConfigureNotify 450×305 → 450×276 → 900×610; reopen `set_scale 1`; container 900×610, our window 450×305 at 0,0 in it; back at 1 the container shrinks to 450×305. Screens: b and c show the editor top-left, the rest of the container unpainted (white in Xvfb at b, grey after reopen). |
| `review-stub-clap-1to2`, framework-free X11 stub 1 → 2 | Identical to the worker's run: no call at the change (the container keeps 300×200 and moves to +226+376, partly outside the 600×456 FX window); reopen `set_scale 1`, `get_size` 300×200, container 600×400. |
| `review-responsive-clap-1to2`, IPlugResponsiveUI CLAP (host resize **on**, 1024×768; built in `build/t044-review`) | Not covered by the worker. At the change: no call, container moved like the stub's. Reopen: `set_scale 1`, `set_size 1024×768`, then the GDK-doubled container sends ConfigureNotify 2048×1536 and our `HandleConfigure` follows it (`OnParentWindowResize 2048×1536`): the editor fills its container at scale 1 (a larger canvas, small UI), **no garbage**. Back at 1 it shrinks to 1024×768 cleanly. |
| `review-effect-clap-1to2-gdkscale1`, IPlugEffect CLAP 1 → 2 with REAPER started under `GDK_SCALE=1` | GDK's window scale fixed, as SWELL's `gdk_x11_display_set_window_scale(display, 1)` would: nothing changes at all (FX window 450×333, container 450×305 in every phase), no garbage. This is direct proof of the mechanism, which notes/41 only inferred from the SWELL source and the 2 → 1 case. |

Screens opened myself: my b/c crops of IPlugEffect and the stub, the full b-scaled screen, the responsive sheet, the
`GDK_SCALE=1` b crop, and the worker's VM b/c crops and Docker Gneiss / IPlugEffect / ReaEQ sheets.

## Checks

- **Ours or REAPER's.** `xwininfo -tree` in every run: REAPER's container (a child of the FX window) grows or moves;
  our window stays its own size at 0,0 inside it. The uncovered part is the container's, which has no background
  (Xvfb shows white or the previous screen contents; the VM shows REAPER's arrange view through it). The stub gets
  exactly the same treatment.
- **Our side.** `HandleConfigure` (IGraphicsLinux.cpp:1338) ignores a parent resize when host resize is off (by design,
  the editor keeps the size the host asked for) and follows it when on — the responsive run shows the latter already
  gives the best possible result here. `SetScreenScale` / `UpdateEditorSizeForScreenScale` take the host's scale
  whenever there is one (`mHostScreenScale`), so a desktop query cannot override REAPER's explicit 1. Following
  Xft.dpi on our own would contradict the `set_scale 1` REAPER keeps sending; notes/17 issue 1 ("the host's scale
  wins") stands. Nothing Linux-only to change.
- **SWELL source claims.** Verified: `swell_scaling_init` (swell-generic-gdk.cpp:3797–3836) sets `g_swell_ui_scale`
  from `gdk_monitor_get_scale_factor` only when auto is on and `ui_scale` is 1, and calls
  `gdk_x11_display_set_window_scale(display, 1)` only when the result is not 1; `ui_scale` / `ui_scale_auto` are read
  from `[.swell]` (swell.cpp:1134–1162), which REAPER keeps in `reaper.ini` (as `reaper-up.sh`'s `REAPER_UI_SCALE`
  relies on).
- **xsettings-mgr as a GNOME stand-in.** Faithful for integer scales: it publishes the keys gsd-xsettings does
  (`Gdk/WindowScalingFactor`, `Gdk/UnscaledDPI` = 96·1024, `Xft/DPI` = 96·1024·scale, `Xft.dpi` 96·scale in
  RESOURCE_MANAGER; the VM's desktop.txt/phases show the same Xft.dpi 96 → 192), the XSETTINGS wire format is right,
  and REAPER reacts the same way as under Mutter (no call, `set_scale 1` on reopen, 900×610 container after reopen).
  Not modelled: fractional scales (Ubuntu's X11 randr fractional scaling) — out of scope for the 200 % report.
- **§2 rules.** Only `linux-research/` changed; no framework code, no product names outside the work area.

## Findings

1. **Low — notes/41 overgeneralizes what happens to the container at the change, and misreads the VM's stale copy.**
   "GDK doubles every REAPER window, the plug-in's container too (450×305 → 900×610)" (Answer, Mechanism table) holds
   only for IPlugEffect. For the stub, Gneiss, Sand and IPlugResponsiveUI the container keeps its size and moves to
   +226+376 — twice its old root position (113,188) — partly outside the FX window for the stub; it only doubles on
   reopen. The second editor image in `vm-effect-clap-1to2` b-scaled (at ≈ +224+314 in the crop ≈ 2 × (112,157)) and
   in the Docker IPlugEffect sheet is the editor drawn while its container sat at that transient doubled position,
   not "an old copy at its former screen position". The conclusion is unaffected (both are REAPER moving its own
   window), but the "what happens" text should say: container moved (most plug-ins) or grown (IPlugEffect) at the
   change; grown on reopen. Why REAPER grows IPlugEffect's container but only moves the others' is unexplained;
   it is REAPER-internal and need not be chased.
2. **Low — host-resizable plug-ins are not covered.** All three tested plug-ins have host resize off, and notes/41 says
   the parent resize is "ignored". Add the `review-responsive-clap-1to2` row: with host resize on, the editor follows
   the doubled container after reopen (no garbage, UI laid out at scale 1 in twice the area). This is also the
   strongest counter to "should we do something": the only lever we have (following the parent) is already used where
   the plug-in allows it.
3. **Low — the mechanism's direct proof and an alternative workaround are missing.** Add `review-effect-clap-1to2-gdkscale1`:
   starting REAPER with `GDK_SCALE=<startup scale>` fixes GDK's window scale (GDK then ignores XSettings changes),
   which is exactly SWELL's pin; REAPER and the editors then stay consistent at the startup scale, like the 2 → 1
   case. Restart remains the way to *adopt* a new scale; `GDK_SCALE` only prevents the broken state. Also strengthens
   the Cockos report ("pinning unconditionally" is demonstrated, not hypothesised).
4. **Low — "Docker reproduces the VM numbers exactly" (task Log, notes/41 VM note) is overstated.** At the change the VM
   container became 900×572 (FX window 900×628, clamped by the 863-px-high screen), Docker 900×610; after reopen both
   are 900×610. Say "the same calls and the same reopen sizes".
5. **Nit — `get_size 450×305` on reopen is inferred, not logged, for the iPlug runs.** The gdb script has no breakpoint
   on `guiGetSize`/`guiCanResize`; only the stub logs `get_size`. Either add the breakpoint or word it as "the editor
   reports 450×305".
6. **Nit — `[.swell] ui_scale` remark.** "`ui_scale=1` does not pin it" is true of the explicit value only; with
   `ui_scale_auto` (default) a REAPER started at desktop 2 pins anyway. Suggest: "`ui_scale=1` leaves it to
   `ui_scale_auto`".
7. **Nit — probe tooling.** `scale-change.sh`: desktop.txt says "through Mutter at mode xsettings" in Docker
   (`${MODE:+Mutter at mode }` also fires for `xsettings`); `xrandr` is not in the image (stderr noise, no screen line
   in desktop.txt); `gdk-scale.py` prints "GTK client n/a" in every Docker run (no `python3-gi` in the image), so the
   "new GDK client" column exists only for the VM; the gdb argument registers (`$d0`, `$s0`, `$w1`, `$x1`) are
   aarch64-only, so the probe will not work on the x86_64 laptop as is — say so in the header; the Mutter restore sets
   scale 1 rather than the saved original. `xsettings-mgr` replaces RESOURCE_MANAGER wholesale (harmless under Xvfb).
   `vm-effect-clap-1to2` has no merged `calls.txt` (the run wedged before the merge); notes/41 quotes its numbers from
   `calls-raw.txt` + `phases.txt`, which match. No functional bug in the stub; comments are WHY-only.

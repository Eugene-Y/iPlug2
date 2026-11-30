# T-044 — Desktop scale changed while REAPER runs

- **Status:** review-done (round 1 approve, 2026-11-30)
- **Owner:** T-044 worker (subagent), 2026-11-30
- **Branch/worktree:** `linux/T-044` from `hvoya-linux`, `/Volumes/Storage/code/IPlug2-T-044`
- **Depends on:** —
- **Scope:** find out whether REAPER tells a plug-in about a desktop scale change at run time; fix only what is ours,
  Linux-only code preferred (shared mac/win code: stop and report).

## Problem
Real-hardware test (laptop finding 8, `notes/25` §6 step 13, 2026-11-29: Ubuntu 24.04 GNOME, REAPER 7.86 x86_64;
Gneiss and Sand, CLAP and VST3). Restarting REAPER at 200 % desktop scale works: host and plug-ins scale correctly.
Changing the desktop scale while REAPER is running leaves the editors at the old scale inside a larger host frame,
with garbage around them. Low priority. First question: ours or REAPER's?

## Result: REAPER's (details, mechanism, evidence table: `notes/41-runtime-scale-change.md`)
REAPER never re-sends the scale. With REAPER started at 100 % (SWELL `ui_scale_auto`), SWELL does not pin GDK's
window scale, so GDK doubles REAPER's windows (the plug-in container too) when the desktop goes to 200 %, while
SWELL's scale, the one passed to plug-ins, stays 1: no `set_scale`/`setContentScaleFactor`, only a ConfigureNotify of
the parent. Reopening the FX window passes `set_scale 1` again and sizes the container in GDK's doubled units. A
framework-free X11 CLAP stub gets the same. Started at 200 %, SWELL pins GDK and REAPER (and the editors) stay at 200 %
after a change to 100 %. Nothing of ours to fix: we never draw outside our window (the garbage is REAPER's
unpainted container), we follow every scale REAPER passes, and following the desktop on our own would fight REAPER's
explicit scale 1. Workaround: restart REAPER after changing the desktop scale (or start it with `GDK_SCALE` set to
its startup scale, so it ignores desktop changes consistently).

## Acceptance
- [x] Evidence whether REAPER passes a new scale at run time (CLAP `set_scale`, VST3 `setContentScaleFactor`, a
      parent resize), and what our side does with each: no scale call, only a parent resize (ignored: host resize is
      off in IPlugEffect, Gneiss, Sand), VM + Docker, CLAP + VST3.
- [x] Close + reopen of the FX window after the change checked: does not help (`set_scale 1`, container doubled).
- [x] REAPER's own UI (GDK-scaled), ReaEQ (scales with REAPER) and a non-iPlug X11 CLAP stub (same as ours) compared.
- [x] Documented with evidence that it is REAPER's (what the user sees, the workaround); no code change.
- [x] Independent review (notes/42, approve); evidence in `evidence/t044/`, probes in `scripts/probe/t044/`.

## Log
- 2026-11-30: claimed (lock `T-044`), worktree created, SDKs installed (`install-sdks.sh`). VM lock taken.
- Probe `scripts/probe/t044/scale-change.sh` (gdb on the iPlug entry points + parent/editor ConfigureNotify, phases,
  screenshots, `xwininfo` trees); `gdk-scale.py` (what a fresh GTK client sees); `xsettings-mgr.c` (XSettings stand-in
  for Docker, so GDK follows a scale change there as under GNOME); `x11-stub-clap.c` (framework-free X11 CLAP).
- VM: gsettings `scaling-factor 2` is a no-op on the VM's 1368×863 mode (Mutter offers only scale 1 there;
  `vm-reaeq-gsettings-noop`). A Mutter mode change to 1920x1080 left the screen at 1920x863 (UTM) and the shell hung
  once (D-Bus timeouts) but recovered; then Mutter scale 1 → 2 on mode 1920x863 reproduced the laptop report
  (`vm-effect-clap-1to2`, phases a–d). **The final reopen at scale 1 wedged the VM's GPU**: Xorg in D state in
  `virtio_gpu_queue_ctrl_sgs` (`virtio_gpu_resource_create_ioctl`, hung-task warnings in dmesg), the X display
  unresponsive since ~02:38; xrandr and killing REAPER did not recover it. **The VM needs a restart in UTM before the
  next VM task.** VM lock released. Screen left at 1920x863, Mutter scale 1, gsettings scaling-factor 0.
- Docker (container `t044`, `xsettings` mode) reproduces the VM numbers exactly; runs: IPlugEffect CLAP 1→2 and 2→1,
  VST3 1→2, Gneiss and Sand CLAP + VST3 1→2, ReaEQ, the stub. Builds (Debug, from this worktree; Gneiss-linux 6246fb7,
  Sand-linux 95be3b0): `build/t044-{ex,Gneiss,Sand,stub}`.
- Not committed: `Dependencies/IPlug/VST3_SDK/README.md` (overwritten by `install-sdks.sh`).
- 2026-11-30 review round 1 (`notes/42-review-T-044.md`): **approve**, no Major/Medium; 4 Low (container moved vs grown
  at the change and the VM's second editor image; host-resize-on case, `review-responsive-clap-1to2`; `GDK_SCALE=1`
  proves the mechanism, `review-effect-clap-1to2-gdkscale1`; "VM numbers exactly" overstated) + 3 Nit (doc/probe).
- Review findings addressed (no re-review needed: all Low/Nit, verdict already approve): notes/41 now says the
  container either doubles or keeps its size and moves at the change (doubles on reopen), corrects the VM's second
  editor image, adds the host-resize-on row and the `GDK_SCALE=1` proof + workaround, the VM 900×572 vs 900×610
  difference, that the reopen size is inferred (no `get_size` breakpoint), and when `ui_scale=1` pins nothing. Probe:
  aarch64-only noted, `desktop.txt` label per mode, `xrandr` optional, Mutter restore to the saved scale,
  `gdk-scale.py` needs python3-gi (VM only). Probe re-run in Docker after the edits (stub 1→2): same result.
- **Hand-over.** Commits `hvoya-linux..linux/T-044`. No code change, nothing for mac/win. Open: the VM's GPU is
  wedged (restart it in UTM); possible report to Cockos (notes/41); optional README-Linux line on the workaround
  (shipped doc, the coordinator's/user's call). Docker container `t044` removed, task lock released, worktree left.
- **Laptop re-check (x86_64, REAPER 7.86):** (1) start REAPER at 100 %, open a Gneiss and a Sand editor (CLAP and
  VST3), set Settings > Displays > Scale 200 %: expect REAPER's UI doubled, editors at the old size with stale pixels
  around (REAPER's); close/reopen the FX window: unchanged; restart REAPER: all correct at 200 %. (2) Quit, run
  `GDK_SCALE=1 ~/reaper_linux_x86_64/REAPER/reaper` at 100 %, change to 200 %: REAPER and the editors stay at 100 %,
  clean. (3) Start at 200 %, change to 100 %: REAPER and editors stay at 200 % until a restart.

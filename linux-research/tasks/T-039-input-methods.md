# T-039 — Typing through a system input method (IBus, Fcitx) on Linux

- **Status:** ready (filed 2026-11-17 from the T-016 audit's last open IGraphics gap, `notes/22`)
- **Owner:** —
- **Branch/worktree:** `linux/T-039` from `hvoya-linux` (on GitHub as `linux-tasks/T-039`: the fork's `linux` branch blocks `linux/…`).
- **Depends on:** —
- **Conflicts:** `IGraphics/Platforms/IGraphicsLinux*` (not in parallel with another IGraphicsLinux task).

## Problem
mac and Windows text entry take input from the system input method: Chinese, Japanese, Korean, the emoji picker.
On Linux the text entry handles compose and dead keys only. `IGraphicsLinux.cpp` opens Xlib's built-in input method
(`XOpenIM` in the window setup, style `XIMPreeditNothing | XIMStatusNothing`) and never calls
`XSetLocaleModifiers`, so `XMODIFIERS=@im=ibus` / `@im=fcitx` is ignored. That was deliberate: the locale modifiers
are process-wide and belong to the host.

## What is known
- Text entry is iPlug2's own `ITextEntryControl` (P3b stand-in); during an edit the plug-in's window holds X focus
  (T-008), so an input context on that window would get the keys. REAPER otherwise keeps focus on GDK's proxy and
  forwards keys with `XSendEvent` (notes/13).
- IBus and Fcitx 5 both serve XIM and a D-Bus API. The XIM route needs the process's locale modifiers; the D-Bus
  route needs none.
- Web-view UIs (T-017) run in a GTK helper process, which may already get the system input method through GTK's
  own modules: not checked yet.

## Options (the worker probes, then proposes one to the user before implementing)
1. **Document it as a deviation** (`Documentation/linux-development.md` §9): CJK text through paste only.
2. **XIM from the input-method server.** `XSetLocaleModifiers("")` once, `XOpenIM` with the server, an
   over-the-spot style so the server draws preedit and candidates near the field (`XNSpotLocation` from the text
   entry's caret). Small. Risk: process-wide state in the host's process; probe what GTK2/GTK3/Qt hosts and REAPER
   do with it, and an X server without an input-method server.
3. **D-Bus clients for IBus and Fcitx 5** (libdbus `dlopen`ed, as libXi and fontconfig): no process-wide state;
   preedit drawn inside `ITextEntryControl`. Larger: two
   protocols, preedit rendering in a shared control (behind `OS_LINUX`, or a new hook mac/win ignore).

## Steps
1. Probe on the VM (GNOME ships IBus) and in Docker with `ibus-daemon` / `fcitx5`: what option 2 changes in
   REAPER, Ardour, Carla, the APP; whether the web-view helper already gets the input method.
2. Proposal for the user: option, cost, risks. Implement only after the user picks.
3. Implement; Linux-only code (minimal footprint, AGENTS §2).

## Acceptance
- [ ] With IBus (pinyin, anthy or mozc) and with Fcitx 5: IGraphics text entry in REAPER CLAP + VST3 and the APP
      commits CJK text; candidates appear near the field; Escape and Return behave as now.
- [ ] Without an input-method server, or with `XMODIFIERS` unset: behaviour unchanged (compose, dead keys, P3b PASS).
- [ ] Host shortcuts outside an edit unchanged; no new threads; plug-in NEEDED unchanged (libraries `dlopen`ed).
- [ ] Web-view UIs: state whether they get the input method, and fix or document.
- [ ] mac/win untouched; `notes/22` row updated; independent review (AGENTS §4); evidence in `evidence/t039/`.

## Log

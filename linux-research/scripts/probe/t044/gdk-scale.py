#!/usr/bin/env python3
"""T-044: the window scale and Xft.dpi a GTK3 process starting now gets from the desktop (XSettings
Gdk/WindowScalingFactor and Xft/DPI, which GDK reads at startup and follows at run time).
Needs python3-gi with GTK 3: the VM has it, the Docker image does not."""
import gi
gi.require_version("Gdk", "3.0")
gi.require_version("Gtk", "3.0")
from gi.repository import Gdk, Gtk  # noqa: E402

display = Gdk.Display.get_default()
monitor = display.get_primary_monitor() or display.get_monitor(0)
settings = Gtk.Settings.get_default()
print(f"gdk monitor scale {monitor.get_scale_factor()}, geometry {monitor.get_geometry().width}x{monitor.get_geometry().height}, "
      f"gtk-xft-dpi {settings.get_property('gtk-xft-dpi') / 1024:g}")

// T-044: a minimal XSETTINGS manager for the Docker harness (Xvfb has no gsd-xsettings), so GTK/GDK clients such as
// REAPER's SWELL see a desktop scale and follow its changes at run time, as under GNOME.
// Publishes Gdk/WindowScalingFactor, Gdk/UnscaledDPI and Xft/DPI on _XSETTINGS_S0 and also writes Xft.dpi into
// RESOURCE_MANAGER, as gsd-xsettings does. Re-reads <file> ("<scale>", e.g. "2") whenever it changes.
// Build: gcc -O1 -o xsettings-mgr xsettings-mgr.c -lX11      Run: xsettings-mgr <file> &
#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static unsigned char buf[512];
static size_t len;

static void put8(unsigned v) { buf[len++] = (unsigned char)v; }
static void put16(unsigned v) { put8(v & 0xff); put8(v >> 8); }
static void put32(unsigned v) { put16(v & 0xffff); put16(v >> 16); }

static void putInt(const char* name, int value, unsigned serial)
{
  const size_t n = strlen(name);
  put8(0); put8(0); put16((unsigned)n);
  memcpy(buf + len, name, n); len += n;
  while (len % 4) put8(0);
  put32(serial);
  put32((unsigned)value);
}

static int readScale(const char* path)
{
  FILE* f = fopen(path, "r");
  int scale = 1;
  if (f) { if (fscanf(f, "%d", &scale) != 1) scale = 1; fclose(f); }
  return scale < 1 ? 1 : scale;
}

static void publish(Display* d, Window w, Atom settings, int scale, unsigned serial)
{
  len = 0;
  put8(LSBFirst); put8(0); put8(0); put8(0);
  put32(serial);
  put32(3);
  putInt("Gdk/WindowScalingFactor", scale, serial);
  putInt("Gdk/UnscaledDPI", 96 * 1024, serial);
  putInt("Xft/DPI", 96 * 1024 * scale, serial);
  XChangeProperty(d, w, settings, settings, 8, PropModeReplace, buf, (int)len);

  char resources[64];
  snprintf(resources, sizeof resources, "Xft.dpi:\t%d\n", 96 * scale);
  XChangeProperty(d, DefaultRootWindow(d), XA_RESOURCE_MANAGER, XA_STRING, 8, PropModeReplace,
                  (unsigned char*)resources, (int)strlen(resources));
  XFlush(d);
  printf("xsettings serial %u: scale %d\n", serial, scale);
  fflush(stdout);
}

int main(int argc, char** argv)
{
  if (argc < 2) { fprintf(stderr, "usage: %s <scale file>\n", argv[0]); return 2; }
  Display* d = XOpenDisplay(NULL);
  if (!d) return 1;
  Window root = DefaultRootWindow(d);
  Window w = XCreateSimpleWindow(d, root, -1, -1, 1, 1, 0, 0, 0);
  Atom selection = XInternAtom(d, "_XSETTINGS_S0", False);
  Atom settings = XInternAtom(d, "_XSETTINGS_SETTINGS", False);
  XSetSelectionOwner(d, selection, w, CurrentTime);
  if (XGetSelectionOwner(d, selection) != w) { fprintf(stderr, "selection taken\n"); return 1; }
  XClientMessageEvent m = {0};
  m.type = ClientMessage;
  m.window = root;
  m.message_type = XInternAtom(d, "MANAGER", False);
  m.format = 32;
  m.data.l[0] = CurrentTime;
  m.data.l[1] = (long)selection;
  m.data.l[2] = (long)w;
  XSendEvent(d, root, False, StructureNotifyMask, (XEvent*)&m);

  unsigned serial = 0;
  int scale = readScale(argv[1]);
  publish(d, w, settings, scale, serial);
  for (;;)
  {
    usleep(200 * 1000);
    while (XPending(d)) { XEvent e; XNextEvent(d, &e); }
    const int now = readScale(argv[1]);
    if (now != scale) { scale = now; publish(d, w, settings, scale, ++serial); }
  }
}

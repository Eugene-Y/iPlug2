// T-044: a minimal CLAP effect with a plain X11 editor and no framework, to see what a host tells *any* embedded X11
// editor when the desktop scale changes. It logs every GUI call (set_scale, get_size, set_size, ...) and every
// ConfigureNotify of its parent to $T044_STUB_LOG (default /tmp/t044-stub.log), and fills its window with one colour.
// Build: gcc -shared -fPIC -O1 -I<CLAP_SDK>/include -o t044-stub.clap x11-stub-clap.c -lX11
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <clap/clap.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

enum { kWidth = 300, kHeight = 200, kTimerMs = 30 };

typedef struct
{
  clap_plugin_t plugin;
  const clap_host_t* host;
  const clap_host_timer_support_t* timers;
  clap_id timer;
  Display* display;
  Window parent;
  Window window;
  int parentW, parentH;
  double scale;
} Stub;

static void say(const char* fmt, ...) __attribute__((format(printf, 1, 2)));
static void say(const char* fmt, ...)
{
  const char* path = getenv("T044_STUB_LOG");
  FILE* f = fopen(path ? path : "/tmp/t044-stub.log", "a");
  if (!f) return;
  struct timespec ts;
  clock_gettime(CLOCK_REALTIME, &ts);
  fprintf(f, "%lld.%03ld stub ", (long long)ts.tv_sec, ts.tv_nsec / 1000000);
  va_list args;
  va_start(args, fmt);
  vfprintf(f, fmt, args);
  va_end(args);
  fputc('\n', f);
  fclose(f);
}

static void fill(Stub* s)
{
  if (!s->window) return;
  XWindowAttributes a;
  XGetWindowAttributes(s->display, s->window, &a);
  GC gc = XCreateGC(s->display, s->window, 0, NULL);
  XSetForeground(s->display, gc, 0x2060c0);
  XFillRectangle(s->display, s->window, gc, 0, 0, (unsigned)a.width, (unsigned)a.height);
  XSetForeground(s->display, gc, 0xffffff);
  XDrawRectangle(s->display, s->window, gc, 0, 0, (unsigned)a.width - 1, (unsigned)a.height - 1);
  XFreeGC(s->display, gc);
  XFlush(s->display);
}

static void pump(Stub* s)
{
  while (s->display && XPending(s->display))
  {
    XEvent e;
    XNextEvent(s->display, &e);
    if (e.type == Expose && e.xexpose.count == 0) fill(s);
    if (e.type == ConfigureNotify && e.xconfigure.window == s->parent &&
        (e.xconfigure.width != s->parentW || e.xconfigure.height != s->parentH))
    {
      s->parentW = e.xconfigure.width;
      s->parentH = e.xconfigure.height;
      say("parent ConfigureNotify %d x %d", s->parentW, s->parentH);
    }
  }
}

static bool guiIsApiSupported(const clap_plugin_t* p, const char* api, bool floating) { return !floating && !strcmp(api, CLAP_WINDOW_API_X11); }
static bool guiGetPreferredApi(const clap_plugin_t* p, const char** api, bool* floating) { *api = CLAP_WINDOW_API_X11; *floating = false; return true; }
static bool guiCreate(const clap_plugin_t* p, const char* api, bool floating) { say("gui.create"); return true; }
static void guiDestroy(const clap_plugin_t* p)
{
  Stub* s = p->plugin_data;
  say("gui.destroy");
  if (s->timers && s->timer != CLAP_INVALID_ID) s->timers->unregister_timer(s->host, s->timer);
  s->timer = CLAP_INVALID_ID;
  if (s->display) { XDestroyWindow(s->display, s->window); XCloseDisplay(s->display); }
  s->display = NULL;
  s->window = 0;
}
static bool guiSetScale(const clap_plugin_t* p, double scale) { ((Stub*)p->plugin_data)->scale = scale; say("gui.set_scale %g", scale); return true; }
static bool guiGetSize(const clap_plugin_t* p, uint32_t* w, uint32_t* h)
{
  Stub* s = p->plugin_data;
  *w = (uint32_t)(kWidth * s->scale);
  *h = (uint32_t)(kHeight * s->scale);
  say("gui.get_size -> %u x %u", *w, *h);
  return true;
}
static bool guiCanResize(const clap_plugin_t* p) { return false; }
static bool guiGetResizeHints(const clap_plugin_t* p, clap_gui_resize_hints_t* h) { return false; }
static bool guiAdjustSize(const clap_plugin_t* p, uint32_t* w, uint32_t* h) { return false; }
static bool guiSetSize(const clap_plugin_t* p, uint32_t w, uint32_t h) { say("gui.set_size %u x %u", w, h); return false; }
static bool guiSetParent(const clap_plugin_t* p, const clap_window_t* window)
{
  Stub* s = p->plugin_data;
  s->display = XOpenDisplay(NULL);
  if (!s->display) return false;
  s->parent = (Window)window->x11;
  const unsigned w = (unsigned)(kWidth * s->scale), h = (unsigned)(kHeight * s->scale);
  s->window = XCreateSimpleWindow(s->display, s->parent, 0, 0, w, h, 0, 0, 0x2060c0);
  XSelectInput(s->display, s->window, ExposureMask);
  XSelectInput(s->display, s->parent, StructureNotifyMask);
  XMapWindow(s->display, s->window);
  XFlush(s->display);
  if (s->timers) s->timers->register_timer(s->host, kTimerMs, &s->timer);
  say("gui.set_parent 0x%lx, window %u x %u", (unsigned long)s->parent, w, h);
  return true;
}
static bool guiSetTransient(const clap_plugin_t* p, const clap_window_t* w) { return false; }
static void guiSuggestTitle(const clap_plugin_t* p, const char* t) {}
static bool guiShow(const clap_plugin_t* p) { say("gui.show"); return true; }
static bool guiHide(const clap_plugin_t* p) { say("gui.hide"); return true; }

static const clap_plugin_gui_t kGui = {guiIsApiSupported, guiGetPreferredApi, guiCreate, guiDestroy, guiSetScale,
                                       guiGetSize, guiCanResize, guiGetResizeHints, guiAdjustSize, guiSetSize,
                                       guiSetParent, guiSetTransient, guiSuggestTitle, guiShow, guiHide};

static void onTimer(const clap_plugin_t* p, clap_id id) { pump(p->plugin_data); }
static const clap_plugin_timer_support_t kTimer = {onTimer};

static uint32_t portsCount(const clap_plugin_t* p, bool input) { return 1; }
static bool portsGet(const clap_plugin_t* p, uint32_t i, bool input, clap_audio_port_info_t* info)
{
  memset(info, 0, sizeof *info);
  info->id = 0;
  strcpy(info->name, "main");
  info->channel_count = 2;
  info->flags = CLAP_AUDIO_PORT_IS_MAIN;
  info->port_type = CLAP_PORT_STEREO;
  info->in_place_pair = CLAP_INVALID_ID;
  return true;
}
static const clap_plugin_audio_ports_t kPorts = {portsCount, portsGet};

static bool init(const clap_plugin_t* p)
{
  Stub* s = p->plugin_data;
  s->timers = s->host->get_extension(s->host, CLAP_EXT_TIMER_SUPPORT);
  return true;
}
static void destroy(const clap_plugin_t* p) { free(p->plugin_data); }
static bool activate(const clap_plugin_t* p, double sr, uint32_t minf, uint32_t maxf) { return true; }
static void deactivate(const clap_plugin_t* p) {}
static bool startProcessing(const clap_plugin_t* p) { return true; }
static void stopProcessing(const clap_plugin_t* p) {}
static void reset(const clap_plugin_t* p) {}
static clap_process_status process(const clap_plugin_t* p, const clap_process_t* pr)
{
  for (uint32_t c = 0; c < 2; ++c)
    if (pr->audio_outputs[0].data32[c] != pr->audio_inputs[0].data32[c])
      memcpy(pr->audio_outputs[0].data32[c], pr->audio_inputs[0].data32[c], pr->frames_count * sizeof(float));
  return CLAP_PROCESS_CONTINUE;
}
static const void* getExtension(const clap_plugin_t* p, const char* id)
{
  if (!strcmp(id, CLAP_EXT_GUI)) return &kGui;
  if (!strcmp(id, CLAP_EXT_TIMER_SUPPORT)) return &kTimer;
  if (!strcmp(id, CLAP_EXT_AUDIO_PORTS)) return &kPorts;
  return NULL;
}
static void onMainThread(const clap_plugin_t* p) {}

static const char* const kFeatures[] = {CLAP_PLUGIN_FEATURE_AUDIO_EFFECT, NULL};
static const clap_plugin_descriptor_t kDesc = {CLAP_VERSION_INIT, "probe.t044.x11-stub", "T044 X11 stub", "probe", "", "", "",
                                               "1.0", "", kFeatures};

static const clap_plugin_t* create(const clap_plugin_factory_t* f, const clap_host_t* host, const char* id)
{
  if (strcmp(id, kDesc.id)) return NULL;
  Stub* s = calloc(1, sizeof *s);
  s->host = host;
  s->timer = CLAP_INVALID_ID;
  s->scale = 1.0;
  s->plugin = (clap_plugin_t){&kDesc, s, init, destroy, activate, deactivate, startProcessing, stopProcessing, reset,
                              process, getExtension, onMainThread};
  return &s->plugin;
}
static uint32_t count(const clap_plugin_factory_t* f) { return 1; }
static const clap_plugin_descriptor_t* descriptor(const clap_plugin_factory_t* f, uint32_t i) { return &kDesc; }
static const clap_plugin_factory_t kFactory = {count, descriptor, create};

static bool entryInit(const char* path) { return true; }
static void entryDeinit(void) {}
static const void* getFactory(const char* id) { return strcmp(id, CLAP_PLUGIN_FACTORY_ID) ? NULL : &kFactory; }

CLAP_EXPORT const clap_plugin_entry_t clap_entry = {CLAP_VERSION_INIT, entryInit, entryDeinit, getFactory};

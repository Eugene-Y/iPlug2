// Asks a top-level window to close the way a window manager's close button or Alt+F4 does: a WM_DELETE_WINDOW
// client message. xdotool can only destroy or kill a window, which skips the application's own close path.
#include <X11/Xlib.h>
#include <stdio.h>
#include <stdlib.h>

int main(int argc, char** argv)
{
  if (argc != 2)
  {
    fprintf(stderr, "usage: wm-delete <window id>\n");
    return 2;
  }
  Display* pDisplay = XOpenDisplay(nullptr);
  if (!pDisplay)
    return 1;
  XEvent event {};
  event.xclient.type = ClientMessage;
  event.xclient.window = static_cast<Window>(strtoul(argv[1], nullptr, 0));
  event.xclient.message_type = XInternAtom(pDisplay, "WM_PROTOCOLS", False);
  event.xclient.format = 32;
  event.xclient.data.l[0] = static_cast<long>(XInternAtom(pDisplay, "WM_DELETE_WINDOW", False));
  event.xclient.data.l[1] = CurrentTime;
  XSendEvent(pDisplay, event.xclient.window, False, NoEventMask, &event);
  XCloseDisplay(pDisplay);
  return 0;
}

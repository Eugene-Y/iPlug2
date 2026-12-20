// Grabs a root-window rectangle as fast as it can for a while and prints, per grab, the time and the share of pixels
// that are black (every channel <= 8). Frames of an editor caught between a server-side clear and its next swap
// show up as grabs with a large black share.
// Build: gcc -O2 -o blackframes blackframes.c -lX11 -lXext
// Usage: blackframes <x> <y> <w> <h> <seconds>      (DISPLAY from the environment)
// Env DARKEST=<file.ppm>: the grab with the largest black share is written there.
// Env DISTINCT=<dir>: every grab that differs from the last one written (in more than 0.5 % of its pixels) is
// written there as <ms since start>.ppm, at most 80; every state the area passes through, for a look.
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/extensions/XShm.h>
#include <sys/ipc.h>
#include <sys/shm.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static void WritePPM(const char* path, const unsigned* pixels, int w, int h)
{
  FILE* f = fopen(path, "wb");
  if (!f)
    return;
  fprintf(f, "P6\n%d %d\n255\n", w, h);
  for (size_t i = 0; i < (size_t) w * h; i++)
  {
    const unsigned char rgb[3] = { (unsigned char) (pixels[i] >> 16), (unsigned char) (pixels[i] >> 8), (unsigned char) pixels[i] };
    fwrite(rgb, 1, 3, f);
  }
  fclose(f);
}

static double Now()
{
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return ts.tv_sec + ts.tv_nsec * 1e-9;
}

int main(int argc, char** argv)
{
  if (argc != 6)
  {
    fprintf(stderr, "usage: %s x y w h seconds\n", argv[0]);
    return 2;
  }
  const int x = atoi(argv[1]), y = atoi(argv[2]), w = atoi(argv[3]), h = atoi(argv[4]);
  const double seconds = atof(argv[5]);
  Display* d = XOpenDisplay(NULL);
  if (!d)
    return 1;
  const int screen = DefaultScreen(d);
  Window root = RootWindow(d, screen);
  XShmSegmentInfo shm;
  XImage* img = XShmCreateImage(d, DefaultVisual(d, screen), DefaultDepth(d, screen), ZPixmap, NULL, &shm, w, h);
  shm.shmid = shmget(IPC_PRIVATE, img->bytes_per_line * img->height, IPC_CREAT | 0600);
  shm.shmaddr = img->data = shmat(shm.shmid, NULL, 0);
  shm.readOnly = False;
  XShmAttach(d, &shm);
  XSync(d, False);
  if (img->bits_per_pixel != 32)
    return 1;
  shmctl(shm.shmid, IPC_RMID, NULL);

  const double t0 = Now();
  int frames = 0, black50 = 0, black90 = 0;
  const char* darkestPath = getenv("DARKEST");
  unsigned* darkest = darkestPath ? malloc((size_t) w * h * 4) : NULL;
  double darkestShare = -1.;
  const char* distinctDir = getenv("DISTINCT");
  unsigned* frame = malloc((size_t) w * h * 4);
  unsigned* lastWritten = calloc((size_t) w * h, 4);
  int written = 0;
  const int kMaxWritten = 80;
  while (Now() - t0 < seconds)
  {
    XShmGetImage(d, root, img, x, y, AllPlanes);
    for (int row = 0; row < h; row++)
      memcpy(frame + (size_t) row * w, img->data + row * img->bytes_per_line, (size_t) w * 4);
    if (distinctDir && written < kMaxWritten)
    {
      long changed = 0;
      for (size_t i = 0; i < (size_t) w * h; i++)
        changed += ((frame[i] ^ lastWritten[i]) & 0xffffff) != 0;
      if (changed * 200 > (long) w * h)
      {
        char path[4096];
        snprintf(path, sizeof path, "%s/%06d.ppm", distinctDir, (int) ((Now() - t0) * 1000));
        WritePPM(path, frame, w, h);
        memcpy(lastWritten, frame, (size_t) w * h * 4);
        written++;
      }
    }
    long black = 0;
    for (int row = 0; row < h; row++)
      for (int col = 0; col < w; col++)
      {
        const unsigned p = frame[(size_t) row * w + col];
        if (((p >> 16) & 0xff) <= 8 && ((p >> 8) & 0xff) <= 8 && (p & 0xff) <= 8)
          black++;
      }
    const double share = (double) black / ((double) w * h);
    frames++;
    if (darkest && share > darkestShare)
    {
      darkestShare = share;
      memcpy(darkest, frame, (size_t) w * h * 4);
    }
    if (share > 0.5)
      black50++;
    if (share > 0.9)
      black90++;
    printf("%.4f %.3f\n", Now() - t0, share);
  }
  fprintf(stderr, "frames %d black>50%% %d black>90%% %d\n", frames, black50, black90);
  if (darkest)
    WritePPM(darkestPath, darkest, w, h);
  XShmDetach(d, &shm);
  return 0;
}

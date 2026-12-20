// Sharpness of text in a screenshot region with a flat background: bg = the most common gray level, fg = the level
// farthest from it (99.5th percentile, so a stray pixel does not count); coverage = |L - bg| / |fg - bg|.
// Prints the share of touched pixels (coverage > 5 %) that are partial (< 95 %, lower is crisper) and solid
// (>= 90 %, higher is crisper). Input: binary PGM (magick in.png -crop WxH+X+Y -colorspace gray pgm:-).
// cc -O2 shotmetric.c -o shotmetric; magick ... | shotmetric <label>
#include <stdio.h>
#include <stdlib.h>
#include <math.h>

int main(int argc, char** argv)
{
  int w, h, maxv;
  if (scanf("P5 %d %d %d", &w, &h, &maxv) != 3) return 1;
  getchar();
  unsigned char* px = malloc((size_t)w * h);
  if (fread(px, 1, (size_t)w * h, stdin) != (size_t)w * h) return 1;
  long hist[256] = { 0 };
  for (long i = 0; i < (long)w * h; ++i) ++hist[px[i]];
  int bg = 0;
  for (int v = 1; v < 256; ++v) if (hist[v] > hist[bg]) bg = v;
  long distHist[256] = { 0 };
  for (long i = 0; i < (long)w * h; ++i) ++distHist[abs(px[i] - bg)];
  long nonBg = (long)w * h - distHist[0], acc = 0;
  int far = 1;
  for (int d = 255; d > 0; --d) { acc += distHist[d]; if (acc >= nonBg / 200 + 1) { far = d; break; } }
  long touched = 0, partial = 0, solid = 0;
  for (long i = 0; i < (long)w * h; ++i) {
    float a = fminf(1.f, abs(px[i] - bg) / (float)far);
    if (a > 0.05f) { ++touched; if (a < 0.95f) ++partial; if (a >= 0.9f) ++solid; }
  }
  printf("%s: %dx%d bg %d contrast %d, text pixels %ld, partial %.1f %%, solid %.1f %%\n", argc > 1 ? argv[1] : "",
         w, h, bg, far, touched, 100.0 * partial / (touched ? touched : 1), 100.0 * solid / (touched ? touched : 1));
  return 0;
}

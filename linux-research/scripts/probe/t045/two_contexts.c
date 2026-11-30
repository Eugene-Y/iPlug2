// Two fontstash contexts with the FreeType backend (two editors): delete the first, then rasterize new glyphs
// in the second. Build with -fsanitize=address against a NanoVG source dir:
//   cc -g -fsanitize=address -DFONS_USE_FREETYPE $(pkg-config --cflags freetype2) -I<nanovg/src> two_contexts.c \
//      $(pkg-config --libs freetype2) -lm -o two_contexts && ./two_contexts font.ttf
#include <stdio.h>
#include <string.h>
#define FONTSTASH_IMPLEMENTATION
#include "fontstash.h"

static FONScontext* create(const char* path, int* font)
{
  FONSparams p;
  memset(&p, 0, sizeof p);
  p.width = 512; p.height = 512; p.flags = FONS_ZERO_TOPLEFT;
  FONScontext* fs = fonsCreateInternal(&p);
  *font = fonsAddFont(fs, "f", path, 0);
  return fs;
}

static float width(FONScontext* fs, int font, float size, const char* text)
{
  fonsSetFont(fs, font);
  fonsSetSize(fs, size);
  FONStextIter it; FONSquad q;
  fonsTextIterInit(fs, &it, 0, 0, text, NULL, FONS_GLYPH_BITMAP_REQUIRED);
  while (fonsTextIterNext(fs, &it, &q)) {}
  return it.nextx;
}

int main(int argc, char** argv)
{
  int f1, f2;
  FONScontext* a = create(argv[1], &f1);
  FONScontext* b = create(argv[1], &f2);
  printf("a: %.1f, b: %.1f\n", width(a, f1, 14.f, "first editor"), width(b, f2, 14.f, "second editor"));
  fonsDeleteInternal(a);
  printf("after deleting a, b at a new size: %.1f\n", width(b, f2, 17.f, "second editor, new glyphs"));
  fonsDeleteInternal(b);
  puts("done");
  return 0;
}

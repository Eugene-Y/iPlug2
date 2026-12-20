// Renders a plug-in-like text sheet through the real nanovg.c + fontstash.h with a CPU back-end that does
// what nanovg_gl does for text: triangles at vertex * devicePxRatio, the alpha atlas sampled bilinearly
// (GL_LINEAR, clamp to edge) at pixel centres. Writes the image (PPM), every text vertex (binary floats, for
// a bit-exact old/new comparison), nvgTextBounds per label and a sharpness metric.
//
// Build against a NanoVG source dir (old or new), stb or FreeType:
//   cc -O1 -I<nanovg/src> textprobe.c -lm -o textprobe-stb
//   cc -O1 -DFONS_USE_FREETYPE $(pkg-config --cflags freetype2) -I<nanovg/src> textprobe.c \
//      $(pkg-config --libs freetype2) -lm -o textprobe-ft
// Run: textprobe <font.ttf> <out-prefix> <drawScale> <devicePxRatio> [rotate-radians]
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "nanovg.c"

enum { kMaxTextures = 8, kLogicalW = 420, kLogicalH = 300 };

typedef struct { int w, h; unsigned char* data; } Texture;

static Texture gTextures[kMaxTextures + 1];
static int gNumTextures;
static float gDpr = 1.f;
static int gW, gH;
static float* gImage;  // gray, 0..1
static FILE* gVerts;
static FILE* gBounds;  // nvgTextBounds per label: what IGraphics measures to place and fit text
static const float kBg = 0.16f;

static int create(void* u) { (void)u; return 1; }
static int createTexture(void* u, int type, int w, int h, int flags, const unsigned char* data)
{
  (void)u; (void)type; (void)flags; (void)data;
  if (gNumTextures >= kMaxTextures) return 0;
  Texture* t = &gTextures[++gNumTextures];
  t->w = w; t->h = h; t->data = calloc((size_t)w * h, 1);
  return gNumTextures;
}
static int deleteTexture(void* u, int image) { (void)u; free(gTextures[image].data); gTextures[image].data = NULL; return 1; }
static int updateTexture(void* u, int image, int x, int y, int w, int h, const unsigned char* data)
{
  (void)u; (void)x; (void)w;
  Texture* t = &gTextures[image];
  for (int row = y; row < y + h; ++row) memcpy(t->data + (size_t)row * t->w, data + (size_t)row * t->w, t->w);
  return 1;
}
static int textureSize(void* u, int image, int* w, int* h) { (void)u; *w = gTextures[image].w; *h = gTextures[image].h; return 1; }
static void viewport(void* u, float w, float h, float dpr) { (void)u; (void)w; (void)h; gDpr = dpr; }
static void cancel(void* u) { (void)u; }
static void flush(void* u) { (void)u; }
static void fill(void* u, NVGpaint* p, NVGcompositeOperationState c, NVGscissor* s, float f, const float* b, const NVGpath* paths, int n)
{ (void)u; (void)p; (void)c; (void)s; (void)f; (void)b; (void)paths; (void)n; }
static void stroke(void* u, NVGpaint* p, NVGcompositeOperationState c, NVGscissor* s, float f, float w, const NVGpath* paths, int n)
{ (void)u; (void)p; (void)c; (void)s; (void)f; (void)w; (void)paths; (void)n; }
static void destroy(void* u) { (void)u; }

static float texel(const Texture* t, int x, int y)
{
  x = x < 0 ? 0 : x >= t->w ? t->w - 1 : x;
  y = y < 0 ? 0 : y >= t->h ? t->h - 1 : y;
  return t->data[(size_t)y * t->w + x] / 255.f;
}

static float sample(const Texture* t, float u, float v)
{
  float x = u * t->w - 0.5f, y = v * t->h - 0.5f;
  int x0 = (int)floorf(x), y0 = (int)floorf(y);
  float fx = x - x0, fy = y - y0;
  float a = texel(t, x0, y0), b = texel(t, x0 + 1, y0), c = texel(t, x0, y0 + 1), d = texel(t, x0 + 1, y0 + 1);
  return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy;
}

static float edge(float ax, float ay, float bx, float by, float px, float py) { return (bx - ax) * (py - ay) - (by - ay) * (px - ax); }
static int topLeft(float ax, float ay, float bx, float by) { return (ay == by && bx < ax) || by < ay; }

static void triangle(const Texture* t, float fg, const NVGvertex* v0, const NVGvertex* v1, const NVGvertex* v2)
{
  float x0 = v0->x * gDpr, y0 = v0->y * gDpr, x1 = v1->x * gDpr, y1 = v1->y * gDpr, x2 = v2->x * gDpr, y2 = v2->y * gDpr;
  float area = edge(x0, y0, x1, y1, x2, y2);
  if (area == 0.f) return;
  if (area < 0.f) { const NVGvertex* tmp = v1; v1 = v2; v2 = tmp; float tx = x1, ty = y1; x1 = x2; y1 = y2; x2 = tx; y2 = ty; area = -area; }
  int minX = (int)floorf(fminf(x0, fminf(x1, x2))), maxX = (int)ceilf(fmaxf(x0, fmaxf(x1, x2)));
  int minY = (int)floorf(fminf(y0, fminf(y1, y2))), maxY = (int)ceilf(fmaxf(y0, fmaxf(y1, y2)));
  for (int py = minY < 0 ? 0 : minY; py <= maxY && py < gH; ++py)
    for (int px = minX < 0 ? 0 : minX; px <= maxX && px < gW; ++px) {
      float cx = px + 0.5f, cy = py + 0.5f;
      float w0 = edge(x1, y1, x2, y2, cx, cy), w1 = edge(x2, y2, x0, y0, cx, cy), w2 = edge(x0, y0, x1, y1, cx, cy);
      if (w0 < 0 || w1 < 0 || w2 < 0) continue;
      if ((w0 == 0 && !topLeft(x1, y1, x2, y2)) || (w1 == 0 && !topLeft(x2, y2, x0, y0)) || (w2 == 0 && !topLeft(x0, y0, x1, y1))) continue;
      w0 /= area; w1 /= area; w2 /= area;
      float u = w0 * v0->u + w1 * v1->u + w2 * v2->u, v = w0 * v0->v + w1 * v1->v + w2 * v2->v;
      float a = sample(t, u, v);
      float* dst = &gImage[(size_t)py * gW + px];
      *dst = *dst * (1 - a) + fg * a;
    }
}

static void triangles(void* u, NVGpaint* paint, NVGcompositeOperationState c, NVGscissor* s, const NVGvertex* verts, int n, float f)
{
  (void)u; (void)c; (void)s; (void)f;
  fwrite(verts, sizeof(NVGvertex), (size_t)n, gVerts);
  for (int i = 0; i + 2 < n; i += 3) triangle(&gTextures[paint->image], paint->innerColor.r, &verts[i], &verts[i + 1], &verts[i + 2]);
}

typedef struct { const char* text; float size; float x, y; int align; } Label;

// Centred labels in odd-width cells (IGraphics draws at the cell's MW()/MH()), left/right-aligned values,
// and a paragraph: the mix a plug-in editor draws.
static const Label kLabels[] = {
  { "CUTOFF", 11.f, 40.5f, 14.5f, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE },
  { "RESONANCE", 11.f, 121.5f, 14.5f, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE },
  { "DRIVE", 12.f, 202.25f, 14.5f, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE },
  { "1.06 kHz", 13.f, 40.5f, 36.f, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE },
  { "42.0 %", 13.f, 121.5f, 36.f, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE },
  { "-3.25 dB", 14.f, 202.25f, 36.f, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE },
  { "Morph A <> B", 14.f, 10.f, 62.f, NVG_ALIGN_LEFT | NVG_ALIGN_TOP },
  { "PT DEPTH 0.731", 14.f, 410.f, 62.f, NVG_ALIGN_RIGHT | NVG_ALIGN_TOP },
  { "The quick brown fox jumps over 0123456789", 12.f, 10.f, 92.f, NVG_ALIGN_LEFT | NVG_ALIGN_BASELINE },
  { "The quick brown fox jumps over 0123456789", 13.f, 10.f, 112.f, NVG_ALIGN_LEFT | NVG_ALIGN_BASELINE },
  { "The quick brown fox jumps over 0123456789", 14.f, 10.f, 133.f, NVG_ALIGN_LEFT | NVG_ALIGN_BASELINE },
  { "The quick brown fox jumps over 0123", 16.f, 10.f, 156.f, NVG_ALIGN_LEFT | NVG_ALIGN_BASELINE },
  { "The quick brown fox jumps 0123", 18.f, 10.f, 182.f, NVG_ALIGN_LEFT | NVG_ALIGN_BASELINE },
  { "Quick brown fox 0123", 20.f, 10.f, 210.f, NVG_ALIGN_LEFT | NVG_ALIGN_BASELINE },
  { "Quick brown fox 0123", 24.f, 10.f, 242.f, NVG_ALIGN_LEFT | NVG_ALIGN_BASELINE },
  { "Wide AVATAR kerning To Ty", 15.f, 210.f, 275.f, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE },
};

int main(int argc, char** argv)
{
  if (argc < 5) { fprintf(stderr, "textprobe <font.ttf> <out-prefix> <drawScale> <dpr> [rotate]\n"); return 2; }
  const float drawScale = (float)atof(argv[3]), dpr = (float)atof(argv[4]), rotate = argc > 5 ? (float)atof(argv[5]) : 0.f;
  char path[1024];
  NVGparams p = { 0 };
  p.renderCreate = create; p.renderCreateTexture = createTexture; p.renderDeleteTexture = deleteTexture;
  p.renderUpdateTexture = updateTexture; p.renderGetTextureSize = textureSize; p.renderViewport = viewport;
  p.renderCancel = cancel; p.renderFlush = flush; p.renderFill = fill; p.renderStroke = stroke;
  p.renderTriangles = triangles; p.renderDelete = destroy; p.edgeAntiAlias = 1;
  NVGcontext* vg = nvgCreateInternal(&p);
  if (!vg || nvgCreateFont(vg, "f", argv[1]) < 0) { fprintf(stderr, "font %s\n", argv[1]); return 1; }

  gW = (int)ceilf(kLogicalW * drawScale * dpr); gH = (int)ceilf(kLogicalH * drawScale * dpr);
  gImage = malloc(sizeof(float) * (size_t)gW * gH);
  for (int i = 0; i < gW * gH; ++i) gImage[i] = kBg;
  snprintf(path, sizeof path, "%s.verts", argv[2]);
  gVerts = fopen(path, "wb");
  snprintf(path, sizeof path, "%s.bounds", argv[2]);
  gBounds = fopen(path, "w");

  nvgBeginFrame(vg, kLogicalW * drawScale, kLogicalH * drawScale, dpr);
  nvgFontFace(vg, "f");
  nvgFillColor(vg, nvgRGBf(0.9f, 0.9f, 0.9f));
  for (size_t i = 0; i < sizeof kLabels / sizeof kLabels[0]; ++i) {
    const Label* l = &kLabels[i];
    nvgSave(vg);
    nvgResetTransform(vg);
    nvgScale(vg, drawScale, drawScale);  // IGraphicsNanoVG::PathTransformSetMatrix
    if (rotate != 0.f) { nvgTranslate(vg, l->x, l->y); nvgRotate(vg, rotate); nvgTranslate(vg, -l->x, -l->y); }
    nvgFontSize(vg, l->size);
    nvgTextAlign(vg, l->align);
    float b[4];
    float advance = nvgTextBounds(vg, l->x, l->y, l->text, NULL, b);
    fprintf(gBounds, "%5.1f advance %8.3f bounds %8.3f %8.3f %8.3f %8.3f width %7.3f  %s\n",
            l->size, advance, b[0], b[1], b[2], b[3], b[2] - b[0], l->text);
    nvgText(vg, l->x, l->y, l->text, NULL);
    nvgRestore(vg);
  }
  nvgEndFrame(vg);
  fclose(gVerts);
  fclose(gBounds);

  // Sharpness: of the pixels the text touches (coverage > 2 %), the share that is neither ~empty nor ~full
  // (partial, lower is crisper) and the share at least 90 % covered (solid, higher is crisper).
  long touched = 0, partial = 0, solid = 0;
  snprintf(path, sizeof path, "%s.ppm", argv[2]);
  FILE* f = fopen(path, "wb");
  fprintf(f, "P6\n%d %d\n255\n", gW, gH);
  for (int i = 0; i < gW * gH; ++i) {
    float a = (gImage[i] - kBg) / (0.9f - kBg);
    if (a > 0.02f) { ++touched; if (a < 0.98f) ++partial; if (a >= 0.9f) ++solid; }
    unsigned char g = (unsigned char)lrintf(255.f * gImage[i]);
    unsigned char rgb[3] = { g, g, g };
    fwrite(rgb, 1, 3, f);
  }
  fclose(f);
  printf("%s scale %.4f dpr %.2f rotate %.2f: %dx%d, text pixels %ld, partial %.1f %%, solid %.1f %%\n",
         argv[2], drawScale, dpr, rotate, gW, gH, touched, 100.0 * partial / (touched ? touched : 1),
         100.0 * solid / (touched ? touched : 1));
  nvgDeleteInternal(vg);
  return 0;
}

// Does FreeType honour a fractional ppem set by FT_Set_Char_Size with the load flags fontstash uses?
// Prints, per size, the exact ppem, the scale FreeType stores, and the hinted 'H' bitmap height for
// FT_Set_Pixel_Sizes (truncated ppem, today) vs FT_Set_Char_Size (26.6).
// cc ft_size.c $(pkg-config --cflags --libs freetype2) -o ft_size; ./ft_size font.ttf
#include <stdio.h>
#include <math.h>
#include <ft2build.h>
#include FT_FREETYPE_H

static const FT_Int32 kLoad = FT_LOAD_RENDER | FT_LOAD_FORCE_AUTOHINT | FT_LOAD_TARGET_LIGHT;

static void glyph(FT_Face f, unsigned cp, int* w, int* h, int* left)
{
  FT_Load_Glyph(f, FT_Get_Char_Index(f, cp), kLoad);
  *w = f->glyph->bitmap.width; *h = f->glyph->bitmap.rows; *left = f->glyph->bitmap_left;
}

int main(int argc, char** argv)
{
  FT_Library lib; FT_Face f;
  FT_Int major, minor, patch;
  if (argc < 2 || FT_Init_FreeType(&lib) || FT_New_Face(lib, argv[1], 0, &f)) return 1;
  FT_Library_Version(lib, &major, &minor, &patch);
  printf("FreeType %d.%d.%d, upem %d, asc %d, desc %d, head.Flags&8 (integer ppem) unknown via API\n",
         major, minor, patch, f->units_per_EM, f->ascender, f->descender);
  for (float size = 12.f; size <= 24.f; size += 1.f) {
    float ppem = size * f->units_per_EM / (float)(f->ascender - f->descender);
    int w0, h0, l0, w1, h1, l1;
    FT_Set_Pixel_Sizes(f, 0, (FT_UInt)ppem);
    double s0 = f->size->metrics.y_scale / 65536.0 * f->units_per_EM / 64.0;
    glyph(f, 'H', &w0, &h0, &l0);
    FT_Set_Char_Size(f, 0, (FT_F26Dot6)lroundf(ppem * 64.f), 72, 72);
    double s1 = f->size->metrics.y_scale / 65536.0 * f->units_per_EM / 64.0;
    glyph(f, 'H', &w1, &h1, &l1);
    printf("size %4.1f exact ppem %6.3f | pixel_sizes: scale-ppem %6.3f H %dx%d | char_size: scale-ppem %6.3f H %dx%d y_ppem %d\n",
           size, ppem, s0, w0, h0, s1, w1, h1, f->size->metrics.y_ppem);
  }
  return 0;
}

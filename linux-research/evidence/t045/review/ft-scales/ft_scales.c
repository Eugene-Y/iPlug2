// Reviewer check of the committed size path: FT_Request_Size with FT_SIZE_REQUEST_TYPE_SCALES (16.16 scale
// = size / (ascender - descender), as fontstash's FreeType backend sets it) and the backend's load flags.
// Per 0.1 px step: the scale FreeType keeps, y_ppem, and 'H'/'o' bitmap rows and 'm' width, to see whether
// the glyphs follow a fractional size or snap to whole ppems (the font's head.flags bit 3 asks for that).
// cc ft_scales.c $(pkg-config --cflags --libs freetype2) -o ft_scales; ./ft_scales font.ttf
#include <stdio.h>
#include <ft2build.h>
#include FT_FREETYPE_H

static const FT_Int32 kLoad = FT_LOAD_RENDER | FT_LOAD_NO_BITMAP | FT_LOAD_FORCE_AUTOHINT | FT_LOAD_TARGET_LIGHT;

static void glyph(FT_Face f, unsigned cp, int* w, int* h)
{
  FT_Load_Glyph(f, FT_Get_Char_Index(f, cp), kLoad);
  *w = (int)f->glyph->bitmap.width; *h = (int)f->glyph->bitmap.rows;
}

int main(int argc, char** argv)
{
  FT_Library lib; FT_Face f; FT_Int major, minor, patch;
  if (argc < 2 || FT_Init_FreeType(&lib) || FT_New_Face(lib, argv[1], 0, &f)) return 1;
  FT_Library_Version(lib, &major, &minor, &patch);
  printf("FreeType %d.%d.%d, %s\n", major, minor, patch, argv[1]);
  for (int i = 140; i <= 170; i += 2) {
    float size = i / 10.f;
    float scale = size / (float)(f->ascender - f->descender);
    FT_Size_RequestRec r = { FT_SIZE_REQUEST_TYPE_SCALES, (FT_Long)(scale * 64.0f * 65536.0f + 0.5f), 0, 0, 0 };
    r.height = r.width;
    if (FT_Request_Size(f, &r)) { printf("size %.1f: request failed\n", size); continue; }
    int hw, hh, ow, oh, mw, mh;
    glyph(f, 'H', &hw, &hh); glyph(f, 'o', &ow, &oh); glyph(f, 'm', &mw, &mh);
    printf("size %4.1f exact ppem %6.3f kept ppem %6.3f y_ppem %2d | H rows %2d  o rows %2d  m width %2d\n", size,
           scale * f->units_per_EM, f->size->metrics.y_scale / 65536.0 * f->units_per_EM / 64.0,
           f->size->metrics.y_ppem, hh, oh, mw);
  }
  return 0;
}

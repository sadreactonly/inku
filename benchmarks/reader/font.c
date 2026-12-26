// Use the same Roboto outlines for host pagination and on-device Ink UI.
#define ink_font_open system_font_open
#include "../../packages/ink_ui/native/typeface.c"
#undef ink_font_open

int ink_font_open(void) {
    return font_bytes != NULL || load_face("assets/Roboto-Regular.ttf");
}

#ifdef PAGINATE
int main(void) {
    if (!ink_font_open()) return 1;
    int ascent, descent, gap;
    stbtt_GetFontVMetrics(&font, &ascent, &descent, &gap);
    float scale = stbtt_ScaleForMappingEmToPixels(&font, 1);
    printf("%f\n", (ascent-descent)*scale);
    for (int c=32; c<256; c++) {
        int width, bearing;
        stbtt_GetCodepointHMetrics(&font,c,&width,&bearing);
        printf("%f\n",width*scale);
    }
}
#endif

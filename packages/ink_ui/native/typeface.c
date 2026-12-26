#define _FILE_OFFSET_BITS 64
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <strings.h>
#include <dirent.h>
#include <unistd.h>

#define STBTT_STATIC
#define STB_TRUETYPE_IMPLEMENTATION
#include "stb/stb_truetype.h"

static unsigned char *font_bytes;
static stbtt_fontinfo font;

static int load_face(const char *path) {
    FILE *file = fopen(path, "rb");
    if (!file) return 0;
    if (fseek(file, 0, SEEK_END) != 0) {
        fclose(file);
        return 0;
    }
    long length = ftell(file);
    if (length < 12 || length > 64L * 1024 * 1024 ||
        fseek(file, 0, SEEK_SET) != 0) {
        fclose(file);
        return 0;
    }
    unsigned char *bytes = malloc((size_t)length);
    int complete = bytes && fread(bytes, 1, (size_t)length, file) == (size_t)length;
    fclose(file);
    if (complete && stbtt_GetNumberOfFonts(bytes) > 0 &&
        stbtt_InitFont(&font, bytes, stbtt_GetFontOffsetForIndex(bytes, 0))) {
        font_bytes = bytes;
        fprintf(stderr, "Ink typeface: %s\n", path);
        return 1;
    }
    free(bytes);
    return 0;
}

int ink_font_open(void) {
    if (font_bytes) return 1;
    const char *dirs[] = {"/usr/java/lib/fonts", "/usr/share/fonts", "/usr/share/fonts/amazon"};
    const char *faces[] = {
        "Amazon-Ember-Regular.ttf", "AmazonEmber-Regular.ttf",
        "Amazon-Ember-Regular.otf", "AmazonEmber-Regular.otf",
        "Bookerly-Regular.ttf", "Bookerly.ttf", "Bookerly-Regular.otf",
    };
    for (size_t face = 0; face < sizeof(faces) / sizeof(faces[0]); face++) {
        for (size_t dir = 0; dir < sizeof(dirs) / sizeof(dirs[0]); dir++) {
            char path[512];
            snprintf(path, sizeof(path), "%s/%s", dirs[dir], faces[face]);
            if (load_face(path)) return 1;
            DIR *listing = opendir(dirs[dir]);
            if (!listing) continue;
            struct dirent *entry;
            int loaded = 0;
            while ((entry = readdir(listing)) != NULL) {
                if (strcmp(entry->d_name, faces[face]) == 0 ||
                    strcasecmp(entry->d_name, faces[face]) != 0) continue;
                snprintf(path, sizeof(path), "%s/%s", dirs[dir], entry->d_name);
                loaded = load_face(path);
                if (loaded) break;
            }
            closedir(listing);
            if (loaded) return 1;
        }
    }
    fprintf(stderr, "Ink typeface: bitmap fallback\n");
    return 0;
}

void ink_font_close(void) {
    free(font_bytes);
    font_bytes = NULL;
}

typedef struct { int left, top, right, bottom; } Bounds;

// Measure ink and advance bounds, then rasterize into a tightly sized alpha mask.
static Bounds line(const uint32_t *text, size_t count, float scale,
                   unsigned char *mask, Bounds target, unsigned char *scratch) {
    int ascent, descent, gap;
    stbtt_GetFontVMetrics(&font, &ascent, &descent, &gap);
    Bounds bounds = {0, (int)floorf(-ascent * scale), 0, (int)ceilf(-descent * scale)};
    float pen = 0;
    int last = 0;
    for (size_t i = 0; i < count; i++) {
        int glyph = stbtt_FindGlyphIndex(&font, (int)text[i]);
        pen += stbtt_GetGlyphKernAdvance(&font, last, glyph) * scale;
        int advance, bearing, x0, y0, x1, y1;
        stbtt_GetGlyphHMetrics(&font, glyph, &advance, &bearing);
        stbtt_GetGlyphBitmapBox(&font, glyph, scale, scale, &x0, &y0, &x1, &y1);
        int origin = (int)floorf(pen);
        if (origin + x0 < bounds.left) bounds.left = origin + x0;
        if (origin + x1 > bounds.right) bounds.right = origin + x1;
        if (y0 < bounds.top) bounds.top = y0;
        if (y1 > bounds.bottom) bounds.bottom = y1;
        if (mask && x1 > x0 && y1 > y0) {
            int w = x1 - x0, h = y1 - y0;
            int stride = target.right - target.left;
            stbtt_MakeGlyphBitmap(&font, scratch, w, h, w, scale, scale, glyph);
            for (int y = 0; y < h; y++) {
                unsigned char *dst = mask + (y0 - target.top + y) * stride
                    + origin + x0 - target.left;
                for (int x = 0; x < w; x++) {
                    unsigned char alpha = scratch[y * w + x];
                    if (alpha > dst[x]) dst[x] = alpha;
                }
            }
        }
        pen += advance * scale;
        last = glyph;
    }
    if (ceilf(pen) > bounds.right) bounds.right = (int)ceilf(pen);
    return bounds;
}

unsigned char *ink_font_line(const uint32_t *text, size_t count, int size,
                             int max_w, int max_h, int32_t *dimensions) {
    if (!font_bytes || !count || max_w < 1 || max_h < 1 || size < 1) return NULL;
    for (size_t i = 0; i < count; i++) {
        if (!stbtt_FindGlyphIndex(&font, (int)text[i])) return NULL;
    }
    size = size < max_h ? size : max_h;
    while (size > 0) {
        float scale = stbtt_ScaleForPixelHeight(&font, (float)size);
        Bounds box = line(text, count, scale, NULL, (Bounds){0}, NULL);
        int width = box.right - box.left, height = box.bottom - box.top;
        if (width > 0 && height > 0 && width <= max_w && height <= max_h) {
            size_t area = (size_t)width * height;
            unsigned char *pixels = calloc(area, 1);
            unsigned char *scratch = malloc(area);
            if (!pixels || !scratch) {
                free(pixels);
                free(scratch);
                return NULL;
            }
            line(text, count, scale, pixels, box, scratch);
            free(scratch);
            dimensions[0] = width;
            dimensions[1] = height;
            return pixels;
        }
        float ratio = fminf((float)max_w / (width > 0 ? width : 1),
                            (float)max_h / (height > 0 ? height : 1));
        int next = (int)(size * ratio);
        size = next < size ? next : size - 1;
    }
    return NULL;
}

void ink_font_free(unsigned char *mask) {
    free(mask);
}

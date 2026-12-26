// Single-face native backend for the Ink UI line-mask ABI.
#include <ft2build.h>
#include FT_FREETYPE_H
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef __ARM_NEON
#include <arm_neon.h>
#endif

enum { SETS = 128, WAYS = 4, LIMIT = 2 * 1024 * 1024 };
typedef struct {
    uint32_t code, used;
    int em, left, top, w, h, advance;
    unsigned char *alpha;
} Glyph;
static Glyph cache[SETS][WAYS];
static unsigned char *scratch;
static size_t scratch_capacity;
static FT_Library library;
static FT_Face face;
static unsigned hits, misses, bytes, evictions, current_em;

int ink_font_open(void) {
    if (face) return 1;
    if (FT_Init_FreeType(&library)) return 0;
    const char *path = "assets/Roboto-Regular.ttf";
#ifdef INK_SIMULATOR
    if (getenv("INK_FONT")) path = getenv("INK_FONT");
#endif
    if (FT_New_Face(library, path, 0, &face)) {
        FT_Done_FreeType(library);
        library = NULL;
        return 0;
    }
    return 1;
}

static void discard(Glyph *g) {
    bytes -= g->w * g->h;
    free(g->alpha);
    *g = (Glyph){0};
}

void ink_font_close(void) {
    if (!face) return;
    fprintf(stderr, "glyph_cache hits=%u misses=%u evictions=%u bytes=%u\n",
            hits, misses, evictions, bytes);
    for (int i=0; i<SETS; i++)
        for (int j=0; j<WAYS; j++) discard(&cache[i][j]);
    free(scratch);
    scratch = NULL;
    scratch_capacity = 0;
    FT_Done_Face(face);
    FT_Done_FreeType(library);
    face = NULL;
    library = NULL;
    current_em = hits = misses = evictions = 0;
}

static Glyph *lookup(uint32_t code, int em) {
    Glyph *set = cache[(code + em * 31) % SETS], *g = set;
    for (int i=0; i<WAYS; i++) {
        if (set[i].em == em && set[i].code == code) {
            hits++;
            set[i].used = hits + misses;
            return &set[i];
        }
        if (set[i].used < g->used) g = &set[i];
    }
    misses++;
    if (current_em != (unsigned)em) {
        if (FT_Set_Pixel_Sizes(face, 0, em)) return NULL;
        current_em = em;
    }
    FT_UInt index = FT_Get_Char_Index(face, code);
    if (!index || FT_Load_Glyph(face, index, FT_LOAD_RENDER | FT_LOAD_NO_HINTING))
        return NULL;
    FT_GlyphSlot slot = face->glyph;
    FT_Bitmap *b = &slot->bitmap;
    if (b->pixel_mode != FT_PIXEL_MODE_GRAY || b->width > 1272 || b->rows > 1696)
        return NULL;
    unsigned area = b->width * b->rows;
    if (area > LIMIT) return NULL;
    if (g->em) { discard(g); evictions++; }
    while (bytes + area > LIMIT) {
        Glyph *old = NULL;
        for (int i=0; i<SETS; i++) for (int j=0; j<WAYS; j++) {
            Glyph *p = &cache[i][j];
            if (p->alpha && (!old || p->used < old->used)) old = p;
        }
        if (!old) return NULL;
        discard(old);
        evictions++;
    }
    unsigned char *data = area ? malloc(area) : NULL;
    if (area && !data) return NULL;
    if (area) for (int y=0; y<(int)b->rows; y++)
        memcpy(data + y*b->width, b->buffer + y*b->pitch, b->width);
    bytes += area;
    *g = (Glyph){code, hits+misses, em, slot->bitmap_left, -slot->bitmap_top,
                 b->width, b->rows, slot->advance.x, data};
    return g;
}

// A line owns its code points, never pointers into the evictable glyph cache.
typedef struct {
    int w, h, em, left, top;
    size_t count;
    uint32_t text[];
} Line;

static int layout(const uint32_t *text, size_t count, int size,
                  int max_w, int max_h, Line *line) {
    if (!face || !count || count > 65536 || max_w < 1 || max_h < 1) return 0;
    int span = face->ascender - face->descender;
    if (span <= 0) return 0;
    if (size > max_h) size = max_h;
    if (size > 1696) size = 1696;
    for (; size > 0; size--) {
        int em = (size * face->units_per_EM + span/2) / span;
        if (!em) break;
        int left=0, right=0, top=-(size*face->ascender/span), bottom=top+size;
        int64_t pen=0;
        for (size_t i=0; i<count; i++) {
            Glyph *g = lookup(text[i], em);
            if (!g) return 0;
            int x = (pen >> 6) + g->left;
            if (x < left) left=x;
            if (x+g->w > right) right=x+g->w;
            if (g->top < top) top=g->top;
            if (g->top+g->h > bottom) bottom=g->top+g->h;
            pen += g->advance;
        }
        if ((pen+63)/64 > right) right=(pen+63)/64;
        int w=right-left, h=bottom-top;
        if (w<1 || w>max_w || h>max_h || w>1272 || h>1696) continue;
        *line = (Line){w,h,em,left,top,count};
        return 1;
    }
    return 0;
}

static int raster(const Line *line, const uint32_t *text, unsigned char *mask) {
    int w=line->w, em=line->em, left=line->left, top=line->top;
    size_t count=line->count;
    int64_t pen=0;
    // Reacquire entries because long lines may have evicted earlier glyphs.
    for (size_t i=0; i<count; i++) {
        Glyph *g = lookup(text[i], em);
        if (!g) return 0;
        int x=(pen>>6)+g->left-left;
        if (g->w) for (int y=0; y<g->h; y++) {
            unsigned char *dst=mask+(g->top-top+y)*w+x;
            const unsigned char *src = g->alpha + y*g->w;
            int k = 0;
#ifdef __ARM_NEON
            for (; k + 16 <= g->w; k += 16)
                vst1q_u8(dst+k, vmaxq_u8(vld1q_u8(src+k), vld1q_u8(dst+k)));
            if (k + 8 <= g->w) {
                vst1_u8(dst+k, vmax_u8(vld1_u8(src+k), vld1_u8(dst+k)));
                k += 8;
            }
#endif
            for (; k < g->w; k++)
                if (src[k] > dst[k]) dst[k] = src[k];
        }
        pen+=g->advance;
    }
    return 1;
}

// Keep the mask ABI for older clients.
unsigned char *ink_font_line(const uint32_t *text, size_t count, int size,
                             int max_w, int max_h, int32_t *dimensions) {
    Line line;
    if (!layout(text,count,size,max_w,max_h,&line)) return NULL;
    unsigned char *mask = calloc(line.w, line.h);
    if (!mask) return NULL;
    if (!raster(&line, text, mask)) { free(mask); return NULL; }
    dimensions[0]=line.w;
    dimensions[1]=line.h;
    return mask;
}

#ifdef INK_LINE_PLAN
void ink_blit(uint8_t *, const uint8_t *, int, int, int, int, int);

void *ink_font_plan_with_baseline(const uint32_t *text, size_t count, int size,
                    int max_w, int max_h, int32_t *dimensions) {
    Line metrics;
    if (!layout(text,count,size,max_w,max_h,&metrics)) return NULL;
    dimensions[3] = -metrics.top;
    // Short, frequently repainted labels benefit from the original bitmap cache.
    if (count <= 8 && metrics.w * metrics.h <= 32768) {
        unsigned char *mask = calloc(metrics.w, metrics.h);
        if (!mask) return NULL;
        if (!raster(&metrics, text, mask)) { free(mask); return NULL; }
        dimensions[0]=metrics.w;
        dimensions[1]=metrics.h;
        dimensions[2]=0;
        return mask;
    }
    size_t bytes = sizeof(Line) + count * sizeof(uint32_t);
    Line *line = malloc(bytes);
    if (!line) return NULL;
    *line = metrics;
    memcpy(line->text, text, count * sizeof(uint32_t));
    dimensions[0]=line->w;
    dimensions[1]=line->h;
    dimensions[2]=(int32_t)bytes;
    return line;
}

// Existing clients allocate only three result slots.
void *ink_font_plan(const uint32_t *text, size_t count, int size,
                    int max_w, int max_h, int32_t *dimensions) {
    int32_t metrics[4];
    void *result = ink_font_plan_with_baseline(text, count, size, max_w, max_h, metrics);
    if (result) memcpy(dimensions, metrics, 3 * sizeof(int32_t));
    return result;
}

// Rendering is synchronous and single-threaded. Reuse one alpha plane for
// all lines, including clipped text in a scrolling viewport.
int ink_blit_plan(uint8_t *dst, const Line *line, int stride, int source,
                  int width, int height, int ink) {
    size_t area = (size_t)line->w * line->h;
    if (source < 0 || width <= 0 || height <= 0 ||
        source % line->w + width > line->w || source / line->w + height > line->h)
        return 0;
    if (area > scratch_capacity) {
        unsigned char *larger = realloc(scratch, area);
        if (!larger) return 0;
        scratch = larger;
        scratch_capacity = area;
    }
    memset(scratch, 0, area);
    if (!raster(line, line->text, scratch)) return 0;
    ink_blit(dst, scratch + source, stride, line->w, width, height, ink);
    return 1;
}
#endif

void ink_font_free(unsigned char *mask) { free(mask); }

// Measure advances without allocating a bitmap for each candidate line.
int ink_font_width(const uint32_t *text, size_t count, int size) {
    if (!face || !count || count > 65536 || size <= 0 || size > 1696) return -1;
    int span = face->ascender - face->descender;
    if (span <= 0) return -1;
    int em = (size * face->units_per_EM + span/2) / span;
    if (!em) return -1;
    int left = 0, right = 0;
    int64_t pen = 0;
    for (size_t i = 0; i < count; i++) {
        Glyph *g = lookup(text[i], em);
        if (!g) return -1;
        int x = (pen >> 6) + g->left;
        if (x < left) left = x;
        if (x + g->w > right) right = x + g->w;
        pen += g->advance;
    }
    if ((pen+63)/64 > right) right = (pen+63)/64;
    return right - left;
}

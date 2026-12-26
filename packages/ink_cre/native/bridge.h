#pragma once
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif
enum {
    CRE_OK,
    CRE_IO,
    CRE_FORMAT,
    CRE_INVALID,
    CRE_BUSY,
    CRE_LAYOUT,
    CRE_RENDER,
    CRE_LOCATION,
    CRE_INTERNAL,
    CRE_FONT,
    CRE_LOCKED
};
// Release the session with cre_close and every cre_query buffer with cre_free.
// UTF-8 input strings are NUL terminated. Text output includes a trailing NUL.
typedef struct CreBook CreBook;
uint32_t cre_version(void);
int32_t cre_open(const char *path, const char *font, CreBook **out);
int32_t cre_open_config(const char *path, const char *font, const char *face, const char *fallback,
                        const char *fallbackFace, int32_t spacing, CreBook **out);
enum {
    CRE_DETAILS = 1,
    CRE_COVER,
    CRE_OUTLINE,
    CRE_LINKS,
    CRE_PAGE_TEXT,
    CRE_CLUSTERS,
    CRE_BOUNDARY,
    CRE_POSITION
};
// UTF-8 JSON except for covers (little-endian width, height, then packed Gray8).
int32_t cre_query(CreBook *, int32_t op, int32_t page, int32_t arg, int32_t flag, const char *token,
                  uint32_t tokenLen, uint8_t **out, uint32_t *len);
void cre_free(void *);
int32_t cre_close(CreBook *book);
int32_t cre_layout(CreBook *book, int32_t width, int32_t height, int32_t font, int32_t *count);
int32_t cre_render(CreBook *book, int32_t page, double left, double top, double right,
                   double bottom, int32_t width, int32_t height, uint8_t *pixels,
                   uint32_t capacity);
enum { CRE_TITLE, CRE_AUTHORS, CRE_ANCHOR, CRE_TEST_TEXT };
int32_t cre_text(CreBook *book, int32_t field, int32_t page, char *out, uint32_t capacity);
int32_t cre_locate(CreBook *book, const char *anchor, int32_t *page);
#ifdef __cplusplus
}
#endif

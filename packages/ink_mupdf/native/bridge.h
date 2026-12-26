#ifndef INK_MUPDF_H
#define INK_MUPDF_H
#include <stdint.h>

typedef struct ink_pdf ink_pdf;
enum {
    INK_OK,
    INK_UNREADABLE,
    INK_UNSUPPORTED,
    INK_MALFORMED,
    INK_LOCKED,
    INK_INVALID,
    INK_RENDER_FAILED
};

uint32_t ink_pdf_abi(void);
// On success the caller owns *out until ink_pdf_close. Calls on one
// document must be serialized. No input buffer is retained.
int32_t ink_pdf_open(const char *path, ink_pdf **out, int32_t *count);
void ink_pdf_close(ink_pdf *pdf);
int32_t ink_pdf_size(ink_pdf *pdf, int32_t index, double size[2]);
// Source is left, top, right, bottom in visible page points. The caller
// supplies width * height bytes of writable, tightly packed Gray8 storage.
int32_t ink_pdf_render(ink_pdf *pdf, int32_t index, const double source[4], int32_t width,
                       int32_t height, uint8_t *pixels, uint32_t capacity);
enum { INK_METADATA = 1, INK_THUMB, INK_OUTLINE, INK_LINKS, INK_TEXT, INK_CLUSTERS };
// Index/arg are width/height for thumbnails, offset/limit for outline,
// and page/zero for page queries. Output is UTF-8 JSON or a thumbnail
// (little endian uint32 width and height, then packed Gray8). Missing
// artwork returns NULL/0. Release every non-null result with ink_pdf_free.
int32_t ink_pdf_query(ink_pdf *pdf, int32_t op, int32_t index, int32_t arg, uint8_t **out,
                      uint32_t *len);
void ink_pdf_free(void *result);
#ifdef INK_MUPDF_TEST
void ink_pdf_test_pause(int32_t op);
void ink_pdf_test_resume(void);
int32_t ink_pdf_test_waiting(void);
int32_t ink_pdf_test_count(int32_t op);
#endif
#endif

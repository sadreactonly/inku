#include "bridge.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static void check_page(ink_pdf *doc, int index, int w, int h)
{
    double size[2];
    assert(ink_pdf_size(doc, index, size) == INK_OK);
    assert(size[0] == w && size[1] == h);
    double full[] = {0, 0, w, h};
    unsigned char *data = malloc(w * h);
    assert(data);
    assert(ink_pdf_render(doc, index, full, w, h, data, w * h) == INK_OK);
    assert(data[20 * w + 20] == 0);
    assert(abs(data[20 * w + w - 20] - 128) <= 1);
    assert(abs(data[(h - 20) * w + 20] - 191) <= 1);
    assert(abs(data[(h - 20) * w + w - 20] - 64) <= 1);
    assert(data[50 * w + 50] == 255);
    int ink = 0;
    for (int y = 45; y < h - 45; y++)
        for (int x = 0; x < w; x++)
            ink += data[y * w + x] < 128;
    assert(ink > 100);
    double clip[] = {w - 45.5, 0, w, 10};
    assert(ink_pdf_render(doc, index, clip, 91, 20, data, 1820) == INK_OK);
    assert(data[0] == 255 && abs(data[90] - 128) <= 1);
    assert(ink_pdf_render(doc, index, clip, 91, 20, data, 1819) == INK_INVALID);
    assert(ink_pdf_render(doc, index, clip, INT32_MAX, 3, data, 0) == INK_INVALID);
    clip[0] = NAN;
    assert(ink_pdf_render(doc, index, clip, 91, 20, data, 1820) == INK_INVALID);
    free(data);
}

int main(void)
{
    assert(ink_pdf_abi() == 2);
    int32_t count;
    ink_pdf *doc;
    assert(ink_pdf_open("missing.pdf", &doc, &count) == INK_UNREADABLE && !doc);
    assert(ink_pdf_open("other.txt", &doc, &count) == INK_UNSUPPORTED && !doc);
    assert(ink_pdf_open("invalid.pdf", &doc, &count) == INK_MALFORMED && !doc);
    assert(ink_pdf_open("locked.pdf", &doc, &count) == INK_LOCKED && !doc);
    assert(ink_pdf_open("damaged.pdf", &doc, &count) == INK_OK);
    double source[] = {0, 0, 200, 300};
    unsigned char sample[100];
    assert(ink_pdf_render(doc, 0, source, 10, 10, sample, 100) == INK_RENDER_FAILED);
    ink_pdf_close(doc);
    assert(ink_pdf_open("Ink sample.pdf", &doc, &count) == INK_OK);
    assert(count == 2);
    check_page(doc, 0, 200, 300);
    check_page(doc, 1, 320, 160);
    ink_pdf_close(doc);
    assert(ink_pdf_open("features.pdf", &doc, &count) == INK_OK && count == 6);
    uint8_t *out;
    uint32_t length;
    for (int op = INK_METADATA; op <= INK_CLUSTERS; op++) {
        int index = op == INK_THUMB ? 8 : (op >= INK_TEXT ? 2 : 0);
        assert(ink_pdf_query(doc, op, index, 4, &out, &length) == INK_OK);
        assert(out && length > 2);
        ink_pdf_free(out);
    }
    assert(ink_pdf_query(doc, INK_THUMB, 8, 4, &out, &length) == INK_OK);
    ink_pdf_close(doc);
    assert(length == 40 && out[8] == 0 && out[12] == 96 && out[39] == 255);
    ink_pdf_free(out);
    assert(ink_pdf_open("optional-damaged.pdf", &doc, &count) == INK_OK);
    for (int i = 0; i < 2; i++) {
        assert(ink_pdf_query(doc, INK_THUMB, 8, 4, &out, &length) == INK_MALFORMED);
        assert(!out && !length);
    }
    ink_pdf_close(doc);
    assert(ink_pdf_test_count(-1) == 0);
    puts("PDF probe passed: reading, features, thumbnail retries and resource release");
}

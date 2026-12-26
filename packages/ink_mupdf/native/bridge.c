#include "bridge.h"
#include <math.h>
#include <stddef.h>
#include <mupdf/ucdn.h>
#include <stdlib.h>
#include <string.h>
#include <mupdf/fitz.h>
#include <mupdf/pdf.h>

#define STORE_LIMIT (16u * 1024 * 1024)
// MuPDF matrices use floats. Stay within their exact integer range.
#define MATRIX_LIMIT 16777216.0
#define PIXEL_LIMIT (8u * 1024 * 1024)

#define MIB (1024u * 1024u)
#include "resources.h"

struct ink_pdf {
    allocation_budget budget;
    // Each entry owns the next bookmark at that depth.
    pdf_obj *outline[33];
    int depth, offset;
    fz_hash_table *visited;
    fz_context *ctx;
    fz_document *doc;
    int count, decode_warning, bad_thumb;
};

static void discard_message(void *user, const char *message)
{
    if (user)
        ((ink_pdf *)user)->decode_warning = 1;
    (void)message;
}

uint32_t ink_pdf_abi(void) { return 2; }

void ink_pdf_close(ink_pdf *pdf)
{
    if (!pdf)
        return;
    for (int i = 0; i < 33; i++)
        pdf_drop_obj(pdf->ctx, pdf->outline[i]);
    fz_drop_hash_table(pdf->ctx, pdf->visited);
    fz_drop_document(pdf->ctx, pdf->doc);
    fz_drop_context(pdf->ctx);
    TRACK(-1);
    free(pdf);
}

int32_t ink_pdf_open(const char *path, ink_pdf **out, int32_t *count)
{
    if (!path || !out || !count)
        return INK_INVALID;
    *out = NULL;
    *count = 0;
    ink_pdf *pdf = calloc(1, sizeof(*pdf));
    if (!pdf)
        return INK_RENDER_FAILED;
    fz_alloc_context allocator = {&pdf->budget, budget_malloc, budget_realloc, budget_free};
    fz_context *ctx = pdf->ctx = fz_new_context(&allocator, NULL, STORE_LIMIT);
    if (!ctx) {
        free(pdf);
        return INK_RENDER_FAILED;
    }
    TRACK(1);
    fz_set_error_callback(ctx, discard_message, pdf);
    fz_set_warning_callback(ctx, discard_message, pdf);
    fz_stream *file = NULL;
    int status = INK_UNREADABLE;
    fz_var(file);
    fz_var(status);
    fz_try(ctx)
    {
        file = fz_open_file(ctx, path);
        unsigned char header[1024];
        size_t n = fz_read(ctx, file, header, sizeof(header));
        size_t i = 0;
        while (i + 5 <= n && memcmp(header + i, "%PDF-", 5))
            i++;
        if (i + 5 > n) {
            status = INK_UNSUPPORTED;
        } else {
            fz_seek(ctx, file, 0, SEEK_SET);
            status = INK_MALFORMED;
            pdf->doc = &pdf_open_document_with_stream(ctx, file)->super;
            if (fz_needs_password(ctx, pdf->doc))
                status = INK_LOCKED;
            else if ((pdf->count = fz_count_pages(ctx, pdf->doc)) > 0)
                status = INK_OK;
        }
    }
    fz_always(ctx) { fz_drop_stream(ctx, file); }
    fz_catch(ctx)
    {
        fz_report_error(ctx);
        if (status == INK_OK)
            status = INK_MALFORMED;
    }
    if (status != INK_OK) {
        ink_pdf_close(pdf);
        return status;
    }
    *out = pdf;
    *count = pdf->count;
    return INK_OK;
}

static int valid_bounds(fz_rect r)
{
    return isfinite(r.x0) && isfinite(r.y0) && isfinite(r.x1) && isfinite(r.y1) && r.x1 > r.x0 &&
           r.y1 > r.y0;
}

int32_t ink_pdf_size(ink_pdf *pdf, int32_t index, double size[2])
{
    if (!pdf || !size || index < 0 || index >= pdf->count)
        return INK_INVALID;
    fz_context *ctx = pdf->ctx;
    fz_page *page = NULL;
    fz_var(page);
    fz_try(ctx)
    {
        page = fz_load_page(ctx, pdf->doc, index);
        fz_rect r = fz_bound_page(ctx, page);
        if (!valid_bounds(r))
            fz_throw(ctx, FZ_ERROR_FORMAT, "Invalid page");
        size[0] = (double)r.x1 - r.x0;
        size[1] = (double)r.y1 - r.y0;
    }
    fz_always(ctx) { fz_drop_page(ctx, page); }
    fz_catch(ctx)
    {
        fz_report_error(ctx);
        return INK_RENDER_FAILED;
    }
    return INK_OK;
}

int32_t ink_pdf_render(ink_pdf *pdf, int32_t index, const double s[4], int32_t w, int32_t h,
                       uint8_t *pixels, uint32_t capacity)
{
    if (!pdf || !pixels || !s || index < 0 || index >= pdf->count || w <= 0 || h <= 0 ||
        (uint32_t)w > PIXEL_LIMIT / h || capacity < (uint32_t)w * h ||
        !(s[0] >= 0 && s[1] >= 0 && s[2] > s[0] && s[3] > s[1]) || !isfinite(s[2]) ||
        !isfinite(s[3]))
        return INK_INVALID;

    fz_context *ctx = pdf->ctx;
    fz_page *page = NULL;
    observe(0);
    fz_pixmap *pix = NULL;
    fz_device *device = NULL;
    int status = INK_INVALID;
    fz_var(page);
    fz_var(pix);
    fz_var(device);
    fz_var(status);
    fz_try(ctx)
    {
        page = fz_load_page(ctx, pdf->doc, index);
        fz_rect r = fz_bound_page(ctx, page);
        // MuPDF has already applied the PDF crop and intrinsic rotation.
        double sx = w / (s[2] - s[0]), sy = h / (s[3] - s[1]);
        if (valid_bounds(r) && s[2] <= (double)r.x1 - r.x0 && s[3] <= (double)r.y1 - r.y0 &&
            sx * (fabs(r.x0) + s[2]) < MATRIX_LIMIT && sy * (fabs(r.y0) + s[3]) < MATRIX_LIMIT &&
            sx < MATRIX_LIMIT && sy < MATRIX_LIMIT) {
            fz_matrix matrix =
                fz_make_matrix(sx, 0, 0, sy, -(r.x0 + s[0]) * sx, -(r.y0 + s[1]) * sy);
            pix = fz_new_pixmap_with_data(ctx, fz_device_gray(ctx), w, h, NULL, 0, w, pixels);
            fz_clear_pixmap_with_value(ctx, pix, 255);
            device = fz_new_draw_device(ctx, fz_identity, pix);
            fz_cookie cookie = {0};
            fz_run_page(ctx, page, device, matrix, &cookie);
            fz_close_device(ctx, device);
            status = cookie.errors || cookie.incomplete ? INK_RENDER_FAILED : INK_OK;
        }
    }
    fz_always(ctx)
    {
        fz_drop_device(ctx, device);
        fz_drop_pixmap(ctx, pix);
        fz_drop_page(ctx, page);
    }
    fz_catch(ctx)
    {
        fz_report_error(ctx);
        return INK_RENDER_FAILED;
    }
    return status;
}

static void invalid(fz_context *ctx) { fz_throw(ctx, FZ_ERROR_FORMAT, "Invalid PDF feature"); }

static void rune(fz_context *ctx, fz_buffer *buf, int c)
{
    if (c < 0 || c > 0x10ffff || (c >= 0xd800 && c <= 0xdfff))
        invalid(ctx);
    if (c < 32)
        fz_append_printf(ctx, buf, "\\u%04x", c);
    else {
        if (c == '"' || c == '\\')
            fz_append_byte(ctx, buf, '\\');
        fz_append_rune(ctx, buf, c);
    }
}

static void label(fz_context *ctx, fz_buffer *buf, const char *s)
{
    if (!s || !*s) {
        fz_append_string(ctx, buf, "null");
        return;
    }
    fz_append_byte(ctx, buf, '"');
    int units = 0;
    while (*s) {
        int c;
        s += fz_chartorune(&c, s);
        units += c > 65535 ? 2 : 1;
        if (units > 1024)
            invalid(ctx);
        rune(ctx, buf, c);
    }
    fz_append_byte(ctx, buf, '"');
}

static pdf_obj *catalog(fz_context *ctx, pdf_document *doc)
{
    return pdf_dict_get(ctx, pdf_trailer(ctx, doc), PDF_NAME(Root));
}

#include "information.h"
#include "navigation.h"
#include "text.h"

void ink_pdf_free(void *result)
{
    if (result) {
        free((allocation_header *)result - 1);
        TRACK(-1);
    }
}

int32_t ink_pdf_query(ink_pdf *pdf, int32_t op, int32_t index, int32_t arg, uint8_t **out,
                      uint32_t *len)
{
    static const size_t limits[] = {0, MIB, PIXEL_LIMIT + 8, MIB, 256 * 1024, 512 * 1024, 8 * MIB};
    if (!out || !len)
        return INK_INVALID;
    *out = NULL;
    *len = 0;
    if (!pdf || op < 1 || op > 6 || index < 0 || (op >= INK_LINKS && index >= pdf->count))
        return INK_INVALID;
    observe(op);
    fz_context *ctx = pdf->ctx;
    fz_buffer *buf = NULL;
    fz_var(buf);
    int status = INK_OK;
    fz_var(status);
    if (pdf->budget.live > SIZE_MAX - 48 * MIB)
        return INK_MALFORMED;
    pdf->budget.ceiling = pdf->budget.live + 48 * MIB;
    fz_try(ctx)
    {
        buf = fz_new_buffer(ctx, 256);
        switch (op) {
        case INK_METADATA:
            if (arg == 1)
                fz_append_string(ctx, buf,
                                 fz_has_permission(ctx, pdf->doc, FZ_PERMISSION_COPY)
                                     ? "[null,null,null,null,[],[],true]"
                                     : "[null,null,null,null,[],[],false]");
            else
                information(pdf, buf);
            break;
        case INK_THUMB:
            thumbnail(pdf, buf, index, arg);
            break;
        case INK_OUTLINE:
            outline(pdf, buf, index, arg);
            break;
        case INK_LINKS:
            links(pdf, buf, index);
            break;
        case INK_TEXT:
        case INK_CLUSTERS:
            if (!fz_has_permission(ctx, pdf->doc, FZ_PERMISSION_COPY))
                status = INK_UNSUPPORTED;
            else
                page_text(pdf, buf, index, op == INK_CLUSTERS);
            break;
        }
        size_t size = fz_buffer_storage(ctx, buf, NULL);
        if (size > limits[op])
            invalid(ctx);
        if (size) {
            // Detach the context allocation so it can outlive the document.
            *len = (uint32_t)fz_buffer_extract(ctx, buf, out);
            pdf->budget.live -= ((allocation_header *)*out - 1)->bytes;
            TRACK(1);
        }
    }
    fz_always(ctx)
    {
        fz_drop_buffer(ctx, buf);
        pdf->budget.ceiling = 0;
    }
    fz_catch(ctx)
    {
        fz_report_error(ctx);
        if (op == INK_OUTLINE)
            reset_outline(pdf);
        if (op == INK_THUMB && pdf->decode_warning)
            pdf->bad_thumb = 1;
        status = INK_MALFORMED;
    }
    return status;
}

// Walk the same Fitz lines for both queries. A text-only search never builds
// a Dart geometry payload. A cluster runs through all zero-advance glyph tails.
static int joins(fz_stext_char *c, int previous)
{
    fz_quad q = c->quad;
    int category = ucdn_get_general_category(c->c);
    return (q.ul.x == q.ur.x && q.ul.y == q.ur.y) || (q.ul.x == q.ll.x && q.ul.y == q.ll.y) ||
           category == UCDN_GENERAL_CATEGORY_MN || category == UCDN_GENERAL_CATEGORY_MC ||
           category == UCDN_GENERAL_CATEGORY_ME || c->c == 0x200d || previous == 0x200d ||
           (c->c >= 0x1f3fb && c->c <= 0x1f3ff);
}

static void page_text(ink_pdf *pdf, fz_buffer *buf, int index, int geometry)
{
    fz_context *ctx = pdf->ctx;
    fz_page *page = NULL;
    fz_stext_page *text = NULL;
    fz_var(page);
    fz_var(text);
    fz_try(ctx)
    {
        page = fz_load_page(ctx, pdf->doc, index);
        fz_rect bounds = fz_bound_page(ctx, page);
        if (!valid_bounds(bounds))
            invalid(ctx);
        fz_cookie cookie = {0};
        fz_stext_options options = {0};
        options.flags = FZ_STEXT_CLIP | FZ_STEXT_PRESERVE_WHITESPACE;
        text = fz_new_stext_page_from_page_with_cookie(ctx, page, &options, &cookie);
        if (!text || cookie.errors || cookie.incomplete)
            invalid(ctx);
        int units = 0, clusters = 0, boxes = 0;
        fz_append_string(ctx, buf, geometry ? "[" : "[\"");
        for (fz_stext_block *block = text->first_block; block; block = block->next) {
            if (block->type != FZ_STEXT_BLOCK_TEXT)
                continue;
            for (fz_stext_line *line = block->u.t.first_line; line; line = line->next) {
                fz_stext_char *c = line->first_char;
                if (!c)
                    continue;
                if (units) {
                    if (geometry) {
                        if (++clusters > 16384)
                            invalid(ctx);
                        fz_append_printf(ctx, buf, ",[%d,%d,[]]", units, units + 1);
                    } else
                        rune(ctx, buf, 10);
                    units++;
                }
                while (c) {
                    int start = units;
                    fz_stext_char *first = c;
                    int previous;
                    do {
                        previous = c->c;
                        if (previous < 0 || previous > 0x10ffff ||
                            (previous >= 0xd800 && previous <= 0xdfff))
                            invalid(ctx);
                        units += previous > 65535 ? 2 : 1;
                        if (units > 65536)
                            invalid(ctx);
                        if (!geometry)
                            rune(ctx, buf, previous);
                        c = c->next;
                    } while (c && geometry && joins(c, previous));
                    if (!geometry)
                        continue;
                    if (++clusters > 16384)
                        invalid(ctx);
                    if (start)
                        fz_append_byte(ctx, buf, ',');
                    fz_append_printf(ctx, buf, "[%d,%d,[", start, units);
                    int emitted = 0;
                    for (fz_stext_char *part = first; part != c; part = part->next) {
                        if (part->c <= 32 || part->c == 0xa0 || part->c == 0x200d ||
                            ucdn_get_general_category(part->c) == UCDN_GENERAL_CATEGORY_ZS)
                            continue;
                        fz_rect r = fz_rect_from_quad(part->quad);
                        if (!isfinite(r.x0) || !isfinite(r.x1) || !isfinite(r.y0) ||
                            !isfinite(r.y1))
                            invalid(ctx);
                        r = fz_intersect_rect(r, bounds);
                        if (!valid_bounds(r))
                            continue;
                        if (++boxes > 32768)
                            invalid(ctx);
                        if (emitted++)
                            fz_append_byte(ctx, buf, ',');
                        write_box(ctx, buf, r, bounds);
                    }
                    fz_append_string(ctx, buf, "]]");
                }
            }
        }
        if (geometry)
            fz_append_byte(ctx, buf, ']');
        else
            fz_append_string(ctx, buf,
                             units && index + 1 < pdf->count ? "\",\"\\n\"]" : "\",\"\"]");
    }
    fz_always(ctx)
    {
        fz_drop_stext_page(ctx, text);
        fz_drop_page(ctx, page);
    }
    fz_catch(ctx) { fz_rethrow(ctx); }
}
